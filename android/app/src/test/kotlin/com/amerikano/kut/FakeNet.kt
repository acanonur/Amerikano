package com.amerikano.kut

import com.amerikano.core.Action
import com.amerikano.core.GameJson
import com.amerikano.core.GameState
import com.amerikano.core.LobbyPolicy
import com.amerikano.core.RuleConfig
import com.amerikano.kut.online.AppUser
import com.amerikano.kut.online.Room
import com.amerikano.kut.online.RoomError
import com.amerikano.kut.online.Seat
import com.amerikano.kut.online.TableMemory
import com.amerikano.kut.online.TableService
import com.amerikano.kut.online.withComputers
import com.amerikano.kut.session.Clock
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** The online tables in memory. It keeps the promises of `RoomService`, with the delay of a real network, in virtual time. */
class FakeNet(private val scope: CoroutineScope, private val latency: Long = 90) {
    val rooms = LinkedHashMap<String, Room>()
    /** Everything that was ever sent to a phone, as text: what a curious person could read. */
    val sent = ArrayList<Pair<String, String>>()
    /** "who: whom (as they are called)" */
    val reports = ArrayList<String>()

    private class Listener<T>(val phone: Phone, val code: String, val uid: String, val handler: (T) -> Unit)
    private val roomListeners = ArrayList<Listener<Room?>>()
    private val viewListeners = ArrayList<Listener<GameState>>()
    private val actionListeners = ArrayList<Listener<Pair<String, Action>>>()
    private val views = HashMap<Pair<String, String>, String>()
    /** Moves that the host's phone has not read yet. */
    private val moves = HashMap<String, ArrayList<Pair<String, String>>>()
    private var codes = 0

    /** By name; when a name comes twice, the newer one. */
    val phones = HashMap<String, Phone>()

    fun phone(name: String) = Phone(AppUser(name, name, isGuest = false)).also { phones[name] = it }

    private fun change(code: String, room: Room?) {
        if (room == null) rooms.remove(code) else rooms[code] = room
        for (l in roomListeners.filter { it.code == code }) tell(l) { it.handler(rooms[code]) }
    }

    private fun <T> tell(l: Listener<T>, act: (Listener<T>) -> Unit) = scope.launch {
        delay(latency)
        if (l.phone.online && l.phone.listens(l)) act(l)
    }

    /** The host's phone reads all moves in their order. As long as nobody listens they wait. */
    private fun deliver(code: String) {
        val host = actionListeners.firstOrNull { it.code == code && it.phone.online && it.phone.listens(it) } ?: return
        scope.launch {
            delay(latency)
            if (host.phone.online && host.phone.listens(host)) moves.remove(code)?.forEach { (uid, text) -> host.handler(uid to GameJson.decodeFromString(Action.serializer(), text)) }
        }
    }

    inner class Phone(val user: AppUser) : TableService {
        override val memory = TableMemory()

        /** The phone closes the app: nothing is said to anybody, and only what is in the memory is left. */
        fun closeApp(running: CoroutineScope) {
            running.cancel()
            stopListening()
        }

        private val mine = ArrayList<Any>()
        private val waiting = ArrayList<() -> Unit>()
        /**
         * What the server last told this phone, also in a search. When it listens, Firestore first gives this and then what the
         * server says: the table as it was before she sat down at it, and then the table with her.
         */
        private val lastKnown = HashMap<String, Any>()
        /** Without a network nothing arrives; what the phone sends is delivered when it is back, as Firestore does it. */
        var online = true
            set(value) {
                field = value
                if (!value) return
                waiting.toList().also { waiting.clear() }.forEach { it() }
                for (l in actionListeners.filter { it.phone === this }) deliver(l.code)
                for (l in roomListeners.filter { it.phone === this }) tell(l) { it.handler(rooms[it.code]) }
                for (l in viewListeners.filter { it.phone === this }) tell(l) { v -> views[v.code to v.uid]?.let { v.handler(GameJson.decodeFromString(GameState.serializer(), it)) } }
            }

        internal fun listens(l: Any) = l in mine
        private fun send(act: () -> Unit) { if (online) scope.launch { delay(latency); act() } else waiting += act }
        private suspend fun <T> ask(act: () -> T): T { delay(latency * 2); if (!online) throw java.io.IOException("offline"); return act() }

        override suspend fun createRoom(host: AppUser, config: RuleConfig, maxPlayers: Int, isPublic: Boolean, quick: Boolean): Room = ask {
            Room("T%04d".format(++codes), host.uid, "lobby", isPublic, quick, maxPlayers, listOf(Seat(host.uid, host.name, false)), config, Clock.now(), null, Clock.now()).also { change(it.code, it) }
        }

        override suspend fun joinRoom(code: String, user: AppUser, requireAlive: Boolean): Room = ask { sit(code.trim().uppercase(), user, requireAlive) }

        private fun sit(code: String, user: AppUser, requireAlive: Boolean): Room {
            val room = rooms[code] ?: throw RoomError.notFound
            if (room.seats.any { it.uid == user.uid }) return room
            if (room.status != "lobby") throw RoomError.started
            if (requireAlive && !room.isAlive(Clock.now())) throw RoomError.notFound
            if (room.people.size >= room.maxPlayers) throw RoomError.full
            return room.copy(seats = room.seats + Seat(user.uid, user.name, false)).also { change(code, it) }
        }

        override suspend fun quickMatch(user: AppUser, excluding: Set<String>): Room {
            val open = ask { rooms.values.filter { it.isPublic && it.quick && it.status == "lobby" } }.onEach { lastKnown[it.code] = it }
                .filter { it.isOpenFor(user, excluding, Clock.now()) }
            for (room in open.sortedWith(compareBy({ -it.people.size }, { it.code }))) runCatching { ask { sit(room.code, user, true) } }.onSuccess { return it }
            return createRoom(user, LobbyPolicy.quickConfig, LobbyPolicy.quickTableSize, isPublic = true, quick = true)
        }

        override suspend fun leaveRoom(code: String, uid: String) = ask {
            val room = rooms[code]
            if (room?.status == "playing" && room.hostUid != uid && room.isOpenWith(uid)) send(code, uid, Action.LeaveTable)
            if (room?.status == "lobby") {
                val seats = room.seats.filter { it.uid != uid }
                val next = seats.firstOrNull { !it.isBot }?.uid
                change(code, if (room.hostUid != uid) room.copy(seats = seats) else next?.let { room.copy(seats = seats, hostUid = it, hostSeenAt = Clock.now()) })
            }
        }

        override suspend fun setMaxPlayers(code: String, seats: Int) = ask { rooms[code]?.let { change(code, it.copy(maxPlayers = seats)) } ?: Unit }

        override suspend fun beginPlaying(code: String, hostUid: String): Room = ask {
            val room = rooms[code]?.takeIf { it.hostUid == hostUid } ?: throw RoomError.notFound
            if (room.status != "lobby") throw RoomError.started
            room.copy(seats = room.withComputers(), status = "playing").also { change(code, it) }
        }

        override suspend fun setStatus(code: String, status: String) = ask { rooms[code]?.let { change(code, it.copy(status = status)) } ?: Unit }
        override suspend fun report(code: String, reporterUid: String, reportedUid: String, reportedName: String) { reports += "$reporterUid: $reportedUid ($reportedName)" }
        override fun heartbeat(code: String) = send { rooms[code]?.let { change(code, it.copy(hostSeenAt = Clock.now())) } }
        override fun setStartsAt(code: String, time: Double) = send { rooms[code]?.let { change(code, it.copy(startsAt = time)) } }

        override fun publish(code: String, state: GameState) {
            val texts = state.players.filter { !it.isBot && it.uid != null }.map { it.uid!! to GameJson.encodeToString(GameState.serializer(), state.redacted(it.id)) }
            send {
                for ((uid, text) in texts) {
                    views[code to uid] = text
                    sent += uid to text
                    for (l in viewListeners.filter { it.code == code && it.uid == uid }) tell(l) { it.handler(GameJson.decodeFromString(GameState.serializer(), text)) }
                }
            }
        }

        override fun send(code: String, uid: String, action: Action) {
            val text = GameJson.encodeToString(Action.serializer(), action)
            send { moves.getOrPut(code) { ArrayList() } += uid to text; deliver(code) }
        }

        override fun listenRoom(code: String, handler: (Room?) -> Unit) {
            val l = Listener<Room?>(this, code, user.uid) { room -> if (room == null) lastKnown.remove(code) else lastKnown[code] = room; handler(room) }
            roomListeners += l; mine += l
            fromCache(l, lastKnown[code] as Room?)
            tell(l) { it.handler(rooms[code]) }
        }
        override fun listenView(code: String, uid: String, handler: (GameState) -> Unit) {
            val l = Listener<GameState>(this, code, uid) { s -> lastKnown["$code/$uid"] = s; handler(s) }
            viewListeners += l; mine += l
            fromCache(l, lastKnown["$code/$uid"] as GameState?)
            tell(l) { views[code to uid]?.let { v -> it.handler(GameJson.decodeFromString(GameState.serializer(), v)) } }
        }
        private fun <T> fromCache(l: Listener<T>, known: T?) { if (known != null) scope.launch { if (listens(l)) l.handler(known) } }
        override fun listenActions(code: String, handler: (uid: String, action: Action) -> Unit) {
            Listener<Pair<String, Action>>(this, code, user.uid) { handler(it.first, it.second) }.also { actionListeners += it; mine += it }
            deliver(code)
        }
        override fun stopListening() = mine.clear()
        override fun inBackground(work: suspend TableService.() -> Unit) { scope.launch { runCatching { work() } } }
    }
}
