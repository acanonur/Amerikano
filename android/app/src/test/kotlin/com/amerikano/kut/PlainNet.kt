package com.amerikano.kut

import com.amerikano.core.Action
import com.amerikano.core.GameJson
import com.amerikano.core.GameState
import com.amerikano.core.LobbyPolicy
import com.amerikano.core.NameRules
import com.amerikano.core.RuleConfig
import com.amerikano.kut.online.AppUser
import com.amerikano.kut.online.Room
import com.amerikano.kut.online.RoomError
import com.amerikano.kut.online.RoomService
import com.amerikano.kut.online.Seat
import com.amerikano.kut.online.TableMemory
import com.amerikano.kut.online.TableService
import com.amerikano.kut.online.withComputers
import com.amerikano.kut.session.Clock
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.channels.Channel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.builtins.ListSerializer
import kotlinx.serialization.json.Json
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import java.io.File
import java.io.IOException
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.time.Instant

/**
 * The network of a phone without the phone. What `RoomService` does with Google's library is done here with plain HTTP, so it
 * runs on any computer. It talks to Google's emulator of Firebase, which checks every request against our firestore.rules. That
 * these documents are the same as those of the apps is checked by Tools/online_watch.mjs.
 */
class PlainNet(private val who: SignedIn, table: File) : TableService {
    class SignedIn(val user: AppUser, val token: String)

    override val memory = TableMemory().apply { load(table) }
    private val scope = MainScope()
    private val listening = ArrayList<Job>()
    /** What nobody waits for goes out one after the other, as Google's library does it. */
    private val outbox = Channel<suspend () -> Unit>(Channel.UNLIMITED)

    init { scope.launch { for (letter in outbox) try { letter() } catch (e: IOException) { println("not sent: ${e.message}") } } }

    // MARK: The way to a table

    override suspend fun createRoom(host: AppUser, config: RuleConfig, maxPlayers: Int, isPublic: Boolean, quick: Boolean): Room {
        val now = Clock.now()
        val room = Room(RoomService.makeCode(), host.uid, "lobby", isPublic, quick, maxPlayers, listOf(Seat(host.uid, host.name, false)), config,
            createdAt = now, startsAt = if (quick) now + LobbyPolicy.quickWait else null, hostSeenAt = now)
        commit(write("rooms/${room.code}", seatFields(room.seats) + listOfNotNull(
            "hostUid" to room.hostUid, "status" to room.status, "isPublic" to isPublic, "quick" to quick, "maxPlayers" to maxPlayers,
            "config" to GameJson.encodeToString(RuleConfig.serializer(), config), "createdAt" to ServerTime, "hostSeenAt" to ServerTime,
            "expireAt" to expiry(), room.startsAt?.let { "startsAt" to moment(it) },
        )))
        return room
    }

    override suspend fun joinRoom(code: String, user: AppUser, requireAlive: Boolean): Room = change(code.trim().uppercase()) { doc ->
        val room = doc?.let(::decode) ?: throw RoomError.notFound
        if (room.seats.any { it.uid == user.uid }) return@change room to null
        if (room.status != "lobby") throw RoomError.started
        if (requireAlive && !room.isAlive(Clock.now())) throw RoomError.notFound
        if (room.people.size >= room.maxPlayers) throw RoomError.full
        room.copy(seats = room.seats + Seat(user.uid, user.name, false)).let { it to write("rooms/${it.code}", seatFields(it.seats), doc) }
    }

    override suspend fun quickMatch(user: AppUser, excluding: Set<String>): Room {
        val found = search(null, "rooms", where = mapOf("status" to "lobby", "isPublic" to true, "quick" to true), limit = 25).mapNotNull(::decode)
        for (room in found.filter { it.isOpenFor(user, excluding, Clock.now()) }.sortedWith(compareBy({ -it.people.size }, { it.code })))
            try { return joinRoom(room.code, user, requireAlive = true) } catch (_: RoomError) { }
        return createRoom(user, LobbyPolicy.quickConfig, LobbyPolicy.quickTableSize, isPublic = true, quick = true)
    }

    override suspend fun leaveRoom(code: String, uid: String) {
        val hasBegun = change(code) { doc ->
            val room = doc?.let(::decode)
            if (room?.status != "lobby") return@change (room?.status == "playing" && room.hostUid != uid && room.isOpenWith(uid)) to null
            val seats = room.seats.filter { it.uid != uid }
            val next = seats.firstOrNull { !it.isBot && it.uid != null }?.uid
            false to when {
                room.hostUid != uid -> write("rooms/$code", seatFields(seats), doc)
                next != null -> write("rooms/$code", seatFields(seats) + mapOf("hostUid" to next, "hostSeenAt" to ServerTime), doc)
                else -> remove("rooms/$code", doc)
            }
        }
        if (hasBegun) send(code, uid, Action.LeaveTable)
    }

    override suspend fun beginPlaying(code: String, hostUid: String): Room = change(code) { doc ->
        val room = doc?.let(::decode)?.takeIf { it.hostUid == hostUid } ?: throw RoomError.notFound
        if (room.status != "lobby") throw RoomError.started
        room.copy(seats = room.withComputers(), status = "playing").let { it to write("rooms/$code", seatFields(it.seats) + mapOf("status" to it.status), doc) }
    }

    override suspend fun setMaxPlayers(code: String, seats: Int) = commit(update("rooms/$code", mapOf("maxPlayers" to seats)))
    override suspend fun setStatus(code: String, status: String) = commit(update("rooms/$code", mapOf("status" to status)))
    override fun heartbeat(code: String) = later(update("rooms/$code", mapOf("hostSeenAt" to ServerTime)))
    override fun setStartsAt(code: String, time: Double) = later(update("rooms/$code", mapOf("startsAt" to moment(time))))

    override suspend fun report(code: String, reporterUid: String, reportedUid: String, reportedName: String) = commit(write("reports/${newId()}", mapOf(
        "reporterUid" to reporterUid, "reportedUid" to reportedUid, "reportedName" to reportedName, "roomCode" to code, "createdAt" to ServerTime, "expireAt" to expiry(),
    )))

    // MARK: The game

    override fun publish(code: String, state: GameState) = later(*state.players.filter { !it.isBot && it.uid != null }.map { p ->
        write("rooms/$code/views/${p.uid}", mapOf(
            "state" to GameJson.encodeToString(GameState.serializer(), state.redacted(p.id)), "seq" to state.eventSeq, "updatedAt" to ServerTime, "expireAt" to expiry(),
        ))
    }.toTypedArray())

    override fun send(code: String, uid: String, action: Action) = later(write("rooms/$code/actions/${newId()}", mapOf(
        "uid" to uid, "action" to GameJson.encodeToString(Action.serializer(), action), "createdAt" to ServerTime, "expireAt" to expiry(),
    )))

    override fun listenRoom(code: String, handler: (Room?) -> Unit) = follow("rooms/$code") { handler(it?.let(::decode)) }

    override fun listenView(code: String, uid: String, handler: (GameState) -> Unit) = follow("rooms/$code/views/$uid") { doc ->
        doc?.text("state")?.let { handler(GameJson.decodeFromString(GameState.serializer(), it)) }
    }

    override fun listenActions(code: String, handler: (uid: String, action: Action) -> Unit) {
        val known = HashSet<String>()
        again {
            for (doc in search("rooms/$code", "actions", orderBy = "createdAt")) if (known.add(doc.id)) {
                handler(doc.text("uid")!!, GameJson.decodeFromString(Action.serializer(), doc.text("action")!!))
                later(remove("rooms/$code/actions/${doc.id}"))
            }
        }
    }

    /** Asks again and again, because plain HTTP cannot be told about changes. The first answer is always passed on. */
    private fun follow(path: String, handler: (Doc?) -> Unit) {
        var last: String? = "nothing yet"
        again { read(path).let { doc -> if (doc?.changed != last) { last = doc?.changed; handler(doc) } } }
    }

    private fun again(look: suspend () -> Unit) {
        listening += scope.launch { while (isActive) { try { look() } catch (e: IOException) { println("not read: ${e.message}") }; delay(300) } }
    }

    override fun stopListening() { listening.toList().also { listening.clear() }.forEach { it.cancel() } }
    override fun inBackground(work: suspend TableService.() -> Unit) { scope.launch { work() } }

    // MARK: Firestore over HTTP (https://firebase.google.com/docs/firestore/reference/rest)

    /** Is replaced by the server's time. */
    private object ServerTime

    private class Doc(json: JsonObject) {
        val id = json.getValue("name").jsonPrimitive.content.substringAfterLast('/')
        val changed = json.getValue("updateTime").jsonPrimitive.content
        private val fields = json["fields"]?.jsonObject ?: JsonObject(emptyMap())
        private fun value(key: String, type: String) = fields[key]?.jsonObject?.get(type)?.jsonPrimitive?.content
        fun text(key: String) = value(key, "stringValue")
        fun yes(key: String) = value(key, "booleanValue") == "true"
        fun number(key: String) = value(key, "integerValue")?.toInt()
        fun time(key: String) = value(key, "timestampValue")?.let { t -> Instant.parse(t).let { it.epochSecond + it.nano / 1e9 - Clock.from1970 } }
    }

    private fun decode(d: Doc) = Room(
        code = d.id, hostUid = d.text("hostUid")!!, status = d.text("status")!!, isPublic = d.yes("isPublic"), quick = d.yes("quick"), maxPlayers = d.number("maxPlayers")!!,
        seats = GameJson.decodeFromString(seatList, d.text("seats")!!), config = GameJson.decodeFromString(RuleConfig.serializer(), d.text("config")!!),
        createdAt = d.time("createdAt"), startsAt = d.time("startsAt"), hostSeenAt = d.time("hostSeenAt"),
    )

    private suspend fun read(path: String): Doc? = ask("GET", "$FIRESTORE/$path", who.token).let { (status, answer) ->
        when (status) { 200 -> Doc(answer.jsonObject); 404 -> null; else -> throw IOException("$path: $status $answer") }
    }

    private suspend fun search(parent: String?, collection: String, where: Map<String, Any> = emptyMap(), orderBy: String? = null, limit: Int? = null): List<Doc> {
        val query = json(
            "from" to list(json("collectionId" to text(collection))),
            "where" to if (where.isEmpty()) null else json("compositeFilter" to json("op" to text("AND"), "filters" to JsonArray(where.map { (field, v) ->
                json("fieldFilter" to json("field" to json("fieldPath" to text(field)), "op" to text("EQUAL"), "value" to value(v)))
            }))),
            "orderBy" to orderBy?.let { list(json("field" to json("fieldPath" to text(it)), "direction" to text("ASCENDING"))) },
            "limit" to limit?.let { JsonPrimitive(it) },
        )
        val (status, answer) = ask("POST", FIRESTORE + (parent?.let { "/$it" } ?: "") + ":runQuery", who.token, json("structuredQuery" to query))
        if (status != 200) throw IOException("$collection: $status $answer")
        return answer.jsonArray.mapNotNull { it.jsonObject["document"]?.let { d -> Doc(d.jsonObject) } }
    }

    /** Reads the table and writes it only if nobody has changed it in between; otherwise once more from the start. */
    private suspend fun <T> change(code: String, think: (Doc?) -> Pair<T, JsonObject?>): T {
        repeat(8) {
            val (result, write) = think(read("rooms/$code"))
            try { if (write != null) commit(write); return result } catch (_: Conflict) { delay(100) }
        }
        throw IOException("the table $code never stands still")
    }

    private class Conflict : IOException("somebody else was faster")

    private fun later(vararg writes: JsonObject) { outbox.trySend { commit(*writes) } }

    private suspend fun commit(vararg writes: JsonObject) {
        val (status, answer) = ask("POST", "$FIRESTORE:commit", who.token, json("writes" to JsonArray(writes.toList())))
        if (status == 409 || "FAILED_PRECONDITION" in answer.toString()) throw Conflict()
        if (status != 200) throw IOException("$status $answer for ${writes.joinToString().take(300)}")
    }

    /** The whole document, or with `before` only these fields of one that has not changed since then. */
    private fun write(path: String, fields: Map<String, Any>, before: Doc? = null) = write(path, fields, before != null, before?.let { json("updateTime" to text(it.changed)) })
    private fun update(path: String, fields: Map<String, Any>) = write(path, fields, true, json("exists" to JsonPrimitive(true)))

    private fun write(path: String, fields: Map<String, Any>, onlyThese: Boolean, condition: JsonObject?): JsonObject {
        val (times, others) = fields.entries.partition { it.value === ServerTime }
        return json(
            "update" to json("name" to text("$DOCUMENTS/$path"), "fields" to JsonObject(others.associate { it.key to value(it.value) })),
            "updateMask" to if (onlyThese) json("fieldPaths" to JsonArray(others.map { text(it.key) })) else null,
            "updateTransforms" to if (times.isEmpty()) null else JsonArray(times.map { json("fieldPath" to text(it.key), "setToServerValue" to text("REQUEST_TIME")) }),
            "currentDocument" to condition,
        )
    }

    private fun remove(path: String, before: Doc? = null) =
        json("delete" to text("$DOCUMENTS/$path"), "currentDocument" to before?.let { json("updateTime" to text(it.changed)) })

    companion object {
        private const val DOCUMENTS = "projects/demo-amerikano/databases/(default)/documents"
        private const val FIRESTORE = "http://127.0.0.1:8080/v1/$DOCUMENTS"
        private const val ACCOUNTS = "http://127.0.0.1:9099/identitytoolkit.googleapis.com/v1/accounts:signInWithIdp?key=none"
        private val seatList = ListSerializer(Seat.serializer())

        /** The emulator takes the contents of a Google sign-in as they are. Strangers see the first name only, as in the app. */
        suspend fun signIn(name: String): SignedIn {
            val google = json("sub" to text(name), "email" to text("$name@example.com"), "email_verified" to JsonPrimitive(true), "name" to text("$name Familyname"))
            val (status, answer) = ask("POST", ACCOUNTS, null, json(
                "postBody" to text("id_token=${URLEncoder.encode(google.toString(), "UTF-8")}&providerId=google.com"),
                "requestUri" to text("http://localhost"), "returnSecureToken" to JsonPrimitive(true),
            ))
            if (status != 200) throw IOException("$name cannot sign in: $status $answer")
            fun answer(key: String) = answer.jsonObject.getValue(key).jsonPrimitive.content
            return SignedIn(AppUser(answer("localId"), NameRules.firstName(answer("displayName")), isGuest = false), answer("idToken"))
        }

        private suspend fun ask(method: String, url: String, token: String?, body: JsonObject? = null): Pair<Int, JsonElement> = withContext(Dispatchers.IO) {
            val call = URL(url).openConnection() as HttpURLConnection
            call.requestMethod = method
            call.connectTimeout = 20_000
            call.readTimeout = 20_000
            if (token != null) call.setRequestProperty("Authorization", "Bearer $token")
            if (body != null) {
                call.doOutput = true
                call.setRequestProperty("Content-Type", "application/json")
                call.outputStream.use { it.write(body.toString().encodeToByteArray()) }
            }
            val status = call.responseCode
            val answer = (if (status < 400) call.inputStream else call.errorStream)?.use { it.readBytes().decodeToString() }.orEmpty()
            status to if (answer.isBlank()) JsonNull else Json.parseToJsonElement(answer)
        }

        private fun newId() = List(20) { (('a'..'z') + ('A'..'Z') + ('0'..'9')).random() }.joinToString("")
        private fun moment(time: Double): Instant = Instant.ofEpochMilli(((time + Clock.from1970) * 1000).toLong())
        private fun expiry() = moment(Clock.now() + 48 * 3600)
        private fun seatFields(seats: List<Seat>): Map<String, Any> = mapOf(
            "seats" to GameJson.encodeToString(seatList, seats), "memberUids" to seats.mapNotNull { it.uid }, "humanCount" to seats.count { !it.isBot },
        )

        private fun text(s: String) = JsonPrimitive(s)
        private fun list(vararg all: JsonElement) = JsonArray(all.toList())
        private fun json(vararg fields: Pair<String, JsonElement?>) = buildJsonObject { for ((key, v) in fields) if (v != null) put(key, v) }
        private fun value(v: Any): JsonObject = when (v) {
            is String -> json("stringValue" to text(v))
            is Boolean -> json("booleanValue" to JsonPrimitive(v))
            is Int -> json("integerValue" to text("$v"))
            is Instant -> json("timestampValue" to text("$v"))
            is List<*> -> json("arrayValue" to json("values" to JsonArray(v.map { value(it!!) })))
            else -> error("no such field: $v")
        }
    }
}
