package com.amerikano.kut.online

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.amerikano.core.GameState
import com.amerikano.core.LobbyPolicy
import com.amerikano.core.PlayerState
import com.amerikano.kut.session.ClientSession
import com.amerikano.kut.session.Clock
import com.amerikano.kut.session.GameSession
import com.amerikano.kut.session.HostSession
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.math.ceil

/** The time between "I want to play" and the first card: who sits at the table, and when it starts. */
class Lobby(
    room: Room, val user: AppUser, private val service: TableService,
    /** False only for pictures of this screen: nothing is asked of the network. */
    private val live: Boolean = true,
    private val scope: CoroutineScope = MainScope(),
    private val gameScope: () -> CoroutineScope = { MainScope() },
) {
    var room by mutableStateOf(room)
        private set
    var started by mutableStateOf<GameSession?>(null)
        private set
    /** The table is gone; there is nothing to wait for. */
    var closed by mutableStateOf(false)
        private set
    var starting by mutableStateOf(false)
        private set
    /** Random tables: whole seconds until the computers fill the empty seats and the game starts. */
    var secondsLeft by mutableStateOf<Int?>(null)
        internal set
    var error by mutableStateOf<String?>(null)

    private var ticks = 0
    private var searching = false
    /** Random tables that were given up on (see `moveOn`): not worth trying again right away. */
    private val givenUp = HashSet<String>()
    private var retryAfter = Double.NEGATIVE_INFINITY
    private var failures = 0
    private var lastBeat = room.hostSeenAt
    private var lastBeatArrived = Clock.now()
    private var lastTick = Clock.now()

    val isHost get() = room.hostUid == user.uid
    val emptySeats get() = maxOf(0, room.maxPlayers - room.people.size)

    init {
        if (live) {
            listen()
            scope.launch { while (isActive) { tick(); delay(1_000) } }
        }
    }

    private fun listen() = service.listenRoom(room.code) { changed(it) }

    private fun changed(new: Room?) {
        if (started != null) return
        if (new == null) return tableGone()
        val somebodyJoined = new.people.size > room.people.size
        room = new
        if (new.hostSeenAt != lastBeat) { lastBeat = new.hostSeenAt; lastBeatArrived = Clock.now() }
        if (new.status == "playing" && !isHost) {
            // A table that started without me in it (my seat was lost): there is nothing to join.
            if (new.seats.none { it.uid == user.uid }) return tableGone()
            started = ClientSession(service, new.code, user.uid, gameScope())
            return
        }
        // Somebody she has blocked sat down at this random table: she waits at another one.
        if (new.quick && new.status == "lobby" && new.people.any { it.uid != user.uid && Blocked.has(it.uid) }) return moveOn()
        // Host of a random table: somebody sat down, so give them a moment before the computers fill the rest.
        val planned = new.startsAt
        if (somebodyJoined && isHost && new.quick && planned != null) {
            val next = LobbyPolicy.startAfterJoin(Clock.now(), planned)
            if (next > planned) { room = new.copy(startsAt = next); service.setStartsAt(new.code, next) }
        }
    }

    /** The table vanished. At a random table that just means: look for another one. */
    private fun tableGone() { if (room.quick) lookAgain() else closed = true }

    /** Not a good random table to wait at: leaves it and looks for another one. */
    private fun moveOn() {
        if (searching || started != null || starting) return
        val code = room.code
        givenUp.add(code)
        service.inBackground { leaveRoom(code, user.uid) }
        lookAgain()
    }

    private fun lookAgain() {
        if (searching || started != null) return
        searching = true
        service.stopListening()
        scope.launch {
            try {
                room = service.quickMatch(user, givenUp)
                lastBeat = room.hostSeenAt
                lastBeatArrived = Clock.now()
                listen()
            } catch (_: Exception) { closed = true } finally { searching = false }
        }
    }

    /** Once a second. */
    private fun tick() {
        // This phone was asleep itself: the host was not silent, nobody was listening.
        if (Clock.now() - lastTick > 5) lastBeatArrived = Clock.now()
        lastTick = Clock.now()
        if (started != null || closed) return
        ticks += 1
        val at = room.startsAt
        secondsLeft = if (room.quick && at != null) ceil(at - Clock.now()).toInt().coerceIn(0, 60) else null
        if (searching) return
        if (isHost) {
            if (ticks % 10 == 0) service.heartbeat(room.code)
            if (!room.quick) return
            if (at == null) {
                val start = Clock.now() + LobbyPolicy.quickWait
                room = room.copy(startsAt = start)
                service.setStartsAt(room.code, start)
            } else if (!starting && Clock.now() >= retryAfter && LobbyPolicy.shouldStart(Clock.now(), at, room.people.size, room.maxPlayers)) start(byHand = false)
        } else if (room.quick && room.status == "lobby" && Clock.now() - lastBeatArrived > ClientSession.HOST_SILENCE) {
            // The person who opened this random table has gone quiet (app closed, no network): sit down somewhere else.
            moveOn()
        }
    }

    /** Friends' table: how many computers sit with the people. */
    fun setComputers(count: Int) {
        if (!isHost || room.quick) return
        val seats = LobbyPolicy.tableSize(room.people.size, count)
        room = room.copy(maxPlayers = seats)
        val code = room.code
        service.inBackground { setMaxPlayers(code, seats) }
    }

    /** The name as this phone shows it (see `Blocked`). */
    fun name(seat: Seat): String = if (seat.uid != user.uid && Blocked.hides(seat.name, seat.uid)) Blocked.standIn(room.seats.indexOf(seat).coerceAtLeast(0)) else seat.name

    /** "Report and block". At a random table she moves to another one at once. */
    fun report(seat: Seat) {
        val reported = seat.uid?.takeIf { it != user.uid } ?: return
        val code = room.code
        Blocked.add(reported, name(seat))
        service.inBackground { report(code, user.uid, reported, seat.name) }
        if (room.quick) moveOn()
    }

    /** `byHand`: the host pressed the button. The automatic start of a random table retries quietly, but not for ever. */
    fun start(byHand: Boolean = true) {
        if (!isHost || started != null || starting || searching) return
        starting = true
        scope.launch {
            try {
                val table = service.beginPlaying(room.code, user.uid)
                val players = table.seats.mapIndexed { i, s -> PlayerState(id = i, name = s.name, uid = s.uid, isBot = s.isBot, botLevel = s.botLevel) }
                started = HostSession(GameState.new(players, table.config), table.seats.indexOfFirst { it.uid == user.uid }.coerceAtLeast(0),
                    service, table.code, user.uid, quick = table.quick, scope = gameScope())
            } catch (e: Exception) {
                starting = false
                failures += 1
                retryAfter = Clock.now() + 5
                if (byHand || failures >= 3) error = Backend.explain(e)
            }
        }
    }

    /** The screen is closed. When a game has started the table stays as it is. */
    fun leave() {
        scope.cancel()
        if (!live || started != null || starting) return
        service.stopListening()
        val code = room.code
        service.inBackground { leaveRoom(code, user.uid) }
    }
}
