package com.amerikano.kut.online

import com.amerikano.core.Action
import com.amerikano.core.GameJson
import com.amerikano.core.GameState
import com.amerikano.core.LobbyPolicy
import com.amerikano.core.RuleConfig
import com.amerikano.kut.session.Clock
import com.google.firebase.Timestamp
import com.google.firebase.firestore.DocumentChange
import com.google.firebase.firestore.DocumentSnapshot
import com.google.firebase.firestore.FieldValue
import com.google.firebase.firestore.FirebaseFirestore
import com.google.firebase.firestore.ListenerRegistration
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch
import kotlinx.coroutines.tasks.await
import kotlinx.serialization.builtins.ListSerializer
import java.util.Date

/**
 * Online tables in Firestore. The documents are the same as the iPhone app's (App/Services/RoomService.swift), so
 * iPhones and Android phones sit at the same tables. Who may read and write what is decided by firestore.rules.
 *
 *     rooms/{code}               the table: seats, rules, status
 *     rooms/{code}/views/{uid}   the game as this one person may see it
 *     rooms/{code}/actions/{id}  moves on their way to the host
 */
class RoomService : TableService {
    private val db: FirebaseFirestore get() = FirebaseFirestore.getInstance()
    private val rooms get() = db.collection("rooms")
    private val listeners = ArrayList<ListenerRegistration>()
    override val memory get() = TableMemory.phone

    // MARK: The way to a table

    override suspend fun createRoom(host: AppUser, config: RuleConfig, maxPlayers: Int, isPublic: Boolean, quick: Boolean): Room {
        repeat(8) {
            val code = makeCode()
            val ref = rooms.document(code)
            if (ref.get().await().exists()) return@repeat
            val now = Clock.now()
            val room = Room(code, host.uid, "lobby", isPublic, quick, maxPlayers, listOf(Seat(host.uid, host.name, false)), config,
                createdAt = now, startsAt = if (quick) now + LobbyPolicy.quickWait else null, hostSeenAt = now)
            ref.set(encode(room)).await()
            return room
        }
        throw RoomError.notFound
    }

    override suspend fun joinRoom(code: String, user: AppUser, requireAlive: Boolean): Room {
        val ref = rooms.document(code.trim().uppercase())
        return transaction { tx ->
            val room = decode(tx.get(ref)) ?: throw RoomError.notFound
            if (room.seats.any { it.uid == user.uid }) return@transaction room
            if (room.status != "lobby") throw RoomError.started
            if (requireAlive && !room.isAlive(Clock.now())) throw RoomError.notFound
            if (room.people.size >= room.maxPlayers) throw RoomError.full
            val joined = room.copy(seats = room.seats + Seat(user.uid, user.name, false))
            tx.update(ref, seatFields(joined.seats))
            joined
        }
    }

    override suspend fun quickMatch(user: AppUser, excluding: Set<String>): Room {
        val found = rooms.whereEqualTo("status", "lobby").whereEqualTo("isPublic", true).whereEqualTo("quick", true).limit(25).get().await()
        val now = Clock.now()
        // Housekeeping: lobbies whose host has been gone for minutes only crowd this list. The rules let anybody signed in
        // remove them (judged by server time, so a wrong phone clock cannot delete a live table).
        for (doc in found.documents.take(5)) {
            val seen = decode(doc)?.let { it.hostSeenAt ?: it.createdAt } ?: continue
            if (now - seen > 300) runCatching { doc.reference.delete().await() }
        }
        val open = found.documents.mapNotNull { decode(it) }.filter { it.isOpenFor(user, excluding, now) }
            .sortedWith(compareBy({ -it.people.size }, { it.code }))
        for (room in open) runCatching { joinRoom(room.code, user, requireAlive = true) }.onSuccess { return it }
        return createRoom(user, LobbyPolicy.quickConfig, LobbyPolicy.quickTableSize, isPublic = true, quick = true)
    }

    /**
     * Leaves a table that has not started. When the host leaves and somebody else is still there, that person becomes the
     * host; the room is deleted when nobody is left. One transaction, so a person who joins right now is never left behind.
     */
    override suspend fun leaveRoom(code: String, uid: String) {
        val ref = rooms.document(code)
        var hasBegun = false
        runCatching {
            transaction { tx ->
                val room = decode(tx.get(ref)) ?: return@transaction
                hasBegun = room.hostUid != uid && room.status == "playing" && room.isOpenWith(uid)
                if (room.status != "lobby") return@transaction
                val seats = room.seats.filter { it.uid != uid }
                val next = seats.firstOrNull { !it.isBot && it.uid != null }?.uid
                when {
                    room.hostUid != uid -> tx.update(ref, seatFields(seats))
                    next != null -> tx.update(ref, seatFields(seats) + mapOf("hostUid" to next, "hostSeenAt" to FieldValue.serverTimestamp()))
                    else -> tx.delete(ref)
                }
            }
        }
        if (hasBegun) send(code, uid, Action.LeaveTable)
    }

    override suspend fun setMaxPlayers(code: String, seats: Int) { runCatching { rooms.document(code).update("maxPlayers", seats).await() } }

    override suspend fun beginPlaying(code: String, hostUid: String): Room {
        val ref = rooms.document(code)
        return transaction { tx ->
            val room = decode(tx.get(ref))
            if (room == null || room.hostUid != hostUid) throw RoomError.notFound
            if (room.status != "lobby") throw RoomError.started
            val ready = room.copy(seats = room.withComputers(), status = "playing")
            tx.update(ref, seatFields(ready.seats) + mapOf("status" to "playing"))
            ready
        }
    }

    override suspend fun setStatus(code: String, status: String) { runCatching { rooms.document(code).update("status", status).await() } }

    override fun heartbeat(code: String) { rooms.document(code).update("hostSeenAt", FieldValue.serverTimestamp()) }

    override fun setStartsAt(code: String, time: Double) { rooms.document(code).update("startsAt", stamp(time)) }

    override fun listenRoom(code: String, handler: (Room?) -> Unit) {
        listeners += rooms.document(code).addSnapshotListener { snap, _ ->
            // An error, or a cache that does not have the room, says nothing about whether the table still exists.
            if (snap == null) return@addSnapshotListener
            if (!snap.exists()) { if (!snap.metadata.isFromCache) handler(null) } else decode(snap)?.let(handler)
        }
    }

    // MARK: The game

    override fun publish(code: String, state: GameState) {
        val batch = db.batch()
        for (p in state.players) {
            val uid = p.uid ?: continue
            if (p.isBot) continue
            batch.set(rooms.document(code).collection("views").document(uid), mapOf(
                "state" to GameJson.encodeToString(GameState.serializer(), state.redacted(p.id)), "seq" to state.eventSeq,
                "updatedAt" to FieldValue.serverTimestamp(), "expireAt" to expiry(),
            ))
        }
        batch.commit()
    }

    override fun listenView(code: String, uid: String, handler: (GameState) -> Unit) {
        listeners += rooms.document(code).collection("views").document(uid).addSnapshotListener { snap, _ ->
            val text = snap?.getString("state") ?: return@addSnapshotListener
            runCatching { GameJson.decodeFromString(GameState.serializer(), text) }.onSuccess(handler)
        }
    }

    override fun send(code: String, uid: String, action: Action) {
        rooms.document(code).collection("actions").add(mapOf(
            "uid" to uid, "action" to GameJson.encodeToString(Action.serializer(), action), "createdAt" to FieldValue.serverTimestamp(), "expireAt" to expiry(),
        ))
    }

    /**
     * The host: every move of the others, in the order in which the server got them. All of them belong to this game, and what has
     * been read is deleted. This phone's clock has no say in it: when it ran a little fast, a move looked too old.
     */
    override fun listenActions(code: String, handler: (uid: String, action: Action) -> Unit) {
        listeners += rooms.document(code).collection("actions").orderBy("createdAt").addSnapshotListener { snap, _ ->
            for (change in snap?.documentChanges ?: return@addSnapshotListener) {
                if (change.type != DocumentChange.Type.ADDED) continue
                val uid = change.document.getString("uid") ?: continue
                val action = change.document.getString("action")?.let { runCatching { GameJson.decodeFromString(Action.serializer(), it) }.getOrNull() } ?: continue
                handler(uid, action)
                change.document.reference.delete()
            }
        }
    }

    override fun stopListening() {
        for (l in listeners) l.remove()
        listeners.clear()
    }

    // MARK: Reports and account deletion

    override suspend fun report(code: String, reporterUid: String, reportedUid: String, reportedName: String) {
        runCatching {
            db.collection("reports").add(mapOf(
                "reporterUid" to reporterUid, "reportedUid" to reportedUid, "reportedName" to reportedName, "roomCode" to code,
                "createdAt" to FieldValue.serverTimestamp(), "expireAt" to expiry(REPORTS_KEPT),
            )).await()
        }
    }

    /**
     * While the account is being deleted: removes the tables this person hosts and takes them out of others that have not
     * started. Never blocks the deletion; what is left is removed by the expiry date of every document.
     */
    suspend fun deleteUserData(uid: String) {
        runCatching {
            for (doc in rooms.whereEqualTo("hostUid", uid).get().await().documents) {
                for (member in doc.get("memberUids") as? List<*> ?: emptyList<Any>()) runCatching { doc.reference.collection("views").document(member as String).delete().await() }
                runCatching { for (move in doc.reference.collection("actions").get().await().documents) move.reference.delete().await() }
                runCatching { doc.reference.delete().await() }
            }
        }
        runCatching {
            for (doc in rooms.whereArrayContains("memberUids", uid).get().await().documents) if (doc.getString("hostUid") != uid) leaveRoom(doc.id, uid)
        }
    }

    override fun inBackground(work: suspend TableService.() -> Unit) { background.launch { work() } }

    // MARK: Plumbing

    private suspend fun <T> transaction(body: (com.google.firebase.firestore.Transaction) -> T): T = try {
        db.runTransaction { tx -> body(tx) }.await()
    } catch (e: Exception) {
        // Our own reasons ("the room is full") may arrive wrapped.
        throw generateSequence<Throwable>(e) { it.cause }.firstOrNull { it is RoomError } ?: e
    }

    companion object {
        /** Rooms, views and moves delete themselves two days later (a TTL policy on `expireAt`, see docs/RELEASE.md), reports after half a year. */
        private const val KEPT = 48 * 3600.0
        private const val REPORTS_KEPT = 180 * 24 * 3600.0
        private val background = CoroutineScope(SupervisorJob() + Dispatchers.Main)
        private val seatList = ListSerializer(Seat.serializer())

        private fun stamp(time: Double) = Timestamp(Date(((time + Clock.from1970) * 1000).toLong()))
        private fun expiry(seconds: Double = KEPT) = stamp(Clock.now() + seconds)
        private fun DocumentSnapshot.time(key: String): Double? = getTimestamp(key)?.let { it.seconds + it.nanoseconds / 1e9 - Clock.from1970 }

        fun makeCode(): String = List(5) { "ABCDEFGHJKLMNPQRSTUVWXYZ23456789".random() }.joinToString("")

        private fun seatFields(seats: List<Seat>): Map<String, Any> = mapOf(
            "seats" to GameJson.encodeToString(seatList, seats), "memberUids" to seats.mapNotNull { it.uid }, "humanCount" to seats.count { !it.isBot },
        )

        private fun encode(r: Room): Map<String, Any> = seatFields(r.seats) + listOfNotNull(
            "hostUid" to r.hostUid, "status" to r.status, "isPublic" to r.isPublic, "quick" to r.quick, "maxPlayers" to r.maxPlayers,
            "config" to GameJson.encodeToString(RuleConfig.serializer(), r.config), "createdAt" to FieldValue.serverTimestamp(),
            "hostSeenAt" to FieldValue.serverTimestamp(), "expireAt" to expiry(), r.startsAt?.let { "startsAt" to stamp(it) },
        )

        private fun decode(doc: DocumentSnapshot): Room? = runCatching {
            Room(
                code = doc.id, hostUid = doc.getString("hostUid")!!, status = doc.getString("status")!!, isPublic = doc.getBoolean("isPublic") ?: false,
                quick = doc.getBoolean("quick") ?: false,
                // Whatever is in the database, a table has 3 to 5 seats (the rules enforce it too; this is the second lock).
                maxPlayers = (doc.getLong("maxPlayers")?.toInt() ?: LobbyPolicy.quickTableSize).coerceIn(LobbyPolicy.minPlayers, LobbyPolicy.maxPlayers),
                seats = GameJson.decodeFromString(seatList, doc.getString("seats")!!).take(LobbyPolicy.maxPlayers + 3),
                config = GameJson.decodeFromString(RuleConfig.serializer(), doc.getString("config")!!),
                createdAt = doc.time("createdAt"), startsAt = doc.time("startsAt"), hostSeenAt = doc.time("hostSeenAt"),
            )
        }.getOrNull()
    }
}

/** The people at the table, and computers in the seats nobody took. */
fun Room.withComputers(): List<Seat> =
    people + LobbyPolicy.botNames(LobbyPolicy.botsNeeded(people.size, maxPlayers), people.map { it.name }).map { Seat(null, it, true) }
