package com.amerikano.kut.online

import com.amerikano.core.Action
import com.amerikano.core.BotLevel
import com.amerikano.core.GameState
import com.amerikano.core.RuleConfig
import kotlinx.serialization.Serializable

/** A chair at an online table. Stored as JSON inside the room, exactly like the iPhone app does it. */
@Serializable
data class Seat(val uid: String? = null, val name: String, val isBot: Boolean, val botLevel: BotLevel = BotLevel.normal)

/** An online table. All times are in the seconds of `Clock`. */
data class Room(
    val code: String,
    val hostUid: String,
    /** lobby | playing | finished | abandoned (the host left when the game had begun) */
    val status: String,
    val isPublic: Boolean,
    /** A random table: opened by the quick match, found by strangers, starts by itself. */
    val quick: Boolean = false,
    /** Seats of the table (3 to 5). The lobby only lists people; computers sit down when the game starts. */
    val maxPlayers: Int,
    val seats: List<Seat>,
    val config: RuleConfig,
    val createdAt: Double? = null,
    /** Random tables: when the computers fill the empty seats and the game starts. */
    val startsAt: Double? = null,
    /** The host's heartbeat (every 10 s, server time): tells strangers whether anybody is still there. */
    val hostSeenAt: Double? = null,
) {
    val people: List<Seat> get() = seats.filter { !it.isBot }

    /** People wait or play here, and this person is one of them. */
    fun isOpenWith(uid: String): Boolean = (status == "lobby" || status == "playing") && seats.any { it.uid == uid }

    /** The table as this phone remembers it from the search, before the person sat down. What the server says comes right after it. */
    fun isFromBefore(uid: String): Boolean = status == "lobby" && !isOpenWith(uid)

    /** True when the host was heard from recently: the heartbeat comes every 10 s, the rest is room for slow networks and clocks. */
    fun isAlive(now: Double): Boolean = (hostSeenAt ?: createdAt)?.let { now - it < 90 } ?: false

    /** A random table this person can sit down at: never one where somebody sits whom they have blocked. */
    fun isOpenFor(user: AppUser, excluding: Set<String>, now: Double): Boolean = status == "lobby" && isPublic && quick && hostUid != user.uid &&
        seats.none { it.uid == user.uid || Blocked.has(it.uid) } && code !in excluding && people.size < maxPlayers && isAlive(now)
}

/** Why a table cannot be joined. The message is a key of `L10n`. */
class RoomError(val key: String) : Exception(key) {
    companion object {
        val notFound get() = RoomError("error.roomNotFound")
        val full get() = RoomError("error.roomFull")
        val started get() = RoomError("error.gameStarted")
    }
}

/** Everything the app asks of the network. `RoomService` does it with Firestore; the tests do it in memory. */
interface TableService {
    /** The table this phone sits at. */
    val memory: TableMemory

    // The way to a table
    suspend fun createRoom(host: AppUser, config: RuleConfig, maxPlayers: Int, isPublic: Boolean, quick: Boolean): Room
    suspend fun joinRoom(code: String, user: AppUser, requireAlive: Boolean = false): Room
    /** Sits the person at an open random table, or opens a new one. `excluding`: tables that were given up on. */
    suspend fun quickMatch(user: AppUser, excluding: Set<String> = emptySet()): Room
    /** Before the start the seat is free again. When the game has just begun, the computer takes it. */
    suspend fun leaveRoom(code: String, uid: String)
    suspend fun setMaxPlayers(code: String, seats: Int)
    /** Host: takes the people who sit there right now, fills the empty seats with computers and starts. */
    suspend fun beginPlaying(code: String, hostUid: String): Room
    suspend fun setStatus(code: String, status: String)
    suspend fun report(code: String, reporterUid: String, reportedUid: String, reportedName: String)
    fun heartbeat(code: String)
    fun setStartsAt(code: String, time: Double)

    // The game
    fun publish(code: String, state: GameState)
    fun send(code: String, uid: String, action: Action)
    /** `null` only when the room has really been deleted. */
    fun listenRoom(code: String, handler: (Room?) -> Unit)
    fun listenView(code: String, uid: String, handler: (GameState) -> Unit)
    fun listenActions(code: String, handler: (uid: String, action: Action) -> Unit)
    fun stopListening()

    /** Work that has to be finished although the screen that asked for it is already gone. */
    fun inBackground(work: suspend TableService.() -> Unit)
}
