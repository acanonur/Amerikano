import Foundation
import FirebaseFirestore
import AmerikanoCore

struct Seat: Codable, Equatable, Identifiable {
    var uid: String?
    var name: String
    var isBot: Bool
    var botLevel: BotLevel = .normal
    var id: String { uid ?? "bot-\(name)" }
}

struct Room: Equatable {
    var code: String
    var hostUid: String
    var status: String          // lobby | playing | finished | abandoned (the host left when the game had begun)
    var isPublic: Bool
    /// A random table ("Rastgele masa"): opened by the quick match, found by strangers, starts by itself.
    var quick = false
    /// Seats of the table (3 to 5). The lobby only lists people; computers sit down when the game starts.
    var maxPlayers: Int
    var seats: [Seat]
    var config: RuleConfig
    var createdAt: Date? = nil
    /// Random tables: when the computers fill the empty seats and the game starts.
    var startsAt: Date? = nil
    /// The host's heartbeat (every 10 s, server time): tells strangers whether anybody is still there to start the game.
    var hostSeenAt: Date? = nil

    var humans: [Seat] { seats.filter { !$0.isBot } }

    /// People wait or play here, and this person is one of them.
    func isOpen(with uid: String) -> Bool { (status == "lobby" || status == "playing") && seats.contains { $0.uid == uid } }

    /// The table as this phone remembers it from the search, before the person sat down. What the server says comes right after it.
    func isFromBefore(_ uid: String) -> Bool { status == "lobby" && !isOpen(with: uid) }
}

enum RoomError: LocalizedError {
    case notFound, full, started, notConfigured
    var errorDescription: String? {
        switch self {
        case .notFound: return L("error.roomNotFound")
        case .full: return L("error.roomFull")
        case .started: return L("error.gameStarted")
        case .notConfigured: return L("error.notConfigured")
        }
    }
}

/// Firestore üzerinden oda / oyun senkronizasyonu.
///
/// rooms/{code}                  -> oda bilgisi (koltuklar, ayarlar, durum)
/// rooms/{code}/views/{uid}      -> o oyuncuya özel (başkalarının eli gizli) oyun durumu
/// rooms/{code}/actions/{id}     -> oyuncu hamleleri (ev sahibi işler)
final class RoomService {
    /// Rooms, game views and moves carry an `expireAt` time. A Firestore TTL policy on that field deletes them
    /// automatically (see docs/RELEASE.md, "Firebase"), so nothing about a finished game is kept for long.
    static let retention: TimeInterval = 48 * 3600
    /// Player reports are kept a little longer so they can be looked at (about six months).
    static let reportRetention: TimeInterval = 180 * 24 * 3600

    private var db: Firestore { Firestore.firestore() }
    private var listeners: [ListenerRegistration] = []

    private func rooms() -> CollectionReference { db.collection("rooms") }

    static func expiry(after seconds: TimeInterval = retention) -> Timestamp {
        Timestamp(date: Date().addingTimeInterval(seconds))
    }

    // MARK: Oda

    /// How long a lobby's host may stay silent before strangers stop being sent to it. The host's heartbeat comes
    /// every 10 s; the rest is room for a slow network and for phone clocks that are a little off.
    static let lobbyAliveWindow: TimeInterval = 90

    /// True when the room's host was heard from recently (a room whose host's app was closed stays in the database
    /// until the TTL policy removes it, and nobody should be sent there).
    static func isAlive(_ room: Room, now: Date = Date()) -> Bool {
        guard let seen = room.hostSeenAt ?? room.createdAt else { return false }
        return now.timeIntervalSince(seen) < lobbyAliveWindow
    }

    func createRoom(host: AppUser, config: RuleConfig, maxPlayers: Int, isPublic: Bool, quick: Bool = false) async throws -> Room {
        guard Backend.isConfigured else { throw RoomError.notConfigured }
        for _ in 0..<8 {
            let code = Self.makeCode()
            let ref = rooms().document(code)
            if try await ref.getDocument().exists { continue }
            let opened = Date()
            var room = Room(code: code, hostUid: host.uid, status: "lobby", isPublic: isPublic, quick: quick,
                            maxPlayers: maxPlayers, seats: [Seat(uid: host.uid, name: host.name, isBot: false)], config: config)
            room.createdAt = opened
            room.hostSeenAt = opened
            if quick { room.startsAt = LobbyPolicy.quickStartDate(opened: opened) }
            try await ref.setData(Self.encode(room, create: true))
            return room
        }
        throw RoomError.notFound
    }

    /// Sits the person down at a table in the lobby. `requireAlive` (random tables) refuses a table whose host has
    /// gone quiet.
    func joinRoom(code: String, user: AppUser, requireAlive: Bool = false) async throws -> Room {
        guard Backend.isConfigured else { throw RoomError.notConfigured }
        let ref = rooms().document(LobbyPolicy.tableCode(from: code))
        let result = try await db.runTransaction { tx, errorPointer -> Any? in
            let snap: DocumentSnapshot
            do { snap = try tx.getDocument(ref) } catch let e as NSError { errorPointer?.pointee = e; return nil }
            guard var room = Self.decode(snap) else { errorPointer?.pointee = RoomError.notFound as NSError; return nil }
            if room.seats.contains(where: { $0.uid == user.uid }) { return Self.encode(room) }
            guard room.status == "lobby" else { errorPointer?.pointee = RoomError.started as NSError; return nil }
            if requireAlive && !Self.isAlive(room) { errorPointer?.pointee = RoomError.notFound as NSError; return nil }
            guard room.humans.count < room.maxPlayers else { errorPointer?.pointee = RoomError.full as NSError; return nil }
            room.seats.append(Seat(uid: user.uid, name: user.name, isBot: false))
            tx.updateData(Self.seatFields(room), forDocument: ref)
            return Self.encode(room)
        }
        // The lobby listener delivers the table's times (start, heartbeat) a moment later.
        guard let dict = result as? [String: Any], let room = Self.decode(dict, code: ref.documentID) else { throw RoomError.notFound }
        return room
    }

    /// "Rastgele masa": sits the person at an open random table (the one with the most people first), or opens a
    /// new one when there is none. Nobody has to know anybody: the table starts by itself and computers fill the
    /// seats that stay empty.
    /// `excluding`: tables to skip (one whose host went quiet a moment ago still looks alive for a while).
    func quickMatch(user: AppUser, excluding: Set<String> = []) async throws -> Room {
        guard Backend.isConfigured else { throw RoomError.notConfigured }
        let snap = try await rooms().whereField("status", isEqualTo: "lobby").whereField("isPublic", isEqualTo: true)
            .whereField("quick", isEqualTo: true).limit(to: 25).getDocuments()
        let now = Date()
        // Housekeeping: lobbies whose host has been gone for minutes only crowd this list. The rules let anybody
        // signed in remove them (judged by server time, so a wrong phone clock cannot delete a live table).
        for doc in snap.documents.prefix(5) {
            guard let room = Self.decode(doc), let seen = room.hostSeenAt ?? room.createdAt,
                  now.timeIntervalSince(seen) > 300 else { continue }
            try? await doc.reference.delete()
        }
        let open = snap.documents.compactMap { Self.decode($0) }
            .filter { room in
                // Never at a table where somebody sits whom she has blocked.
                room.hostUid != user.uid && !room.seats.contains { $0.uid == user.uid || Blocked.has($0.uid) }
                    && !excluding.contains(room.code) && room.humans.count < room.maxPlayers && Self.isAlive(room, now: now)
            }
            .sorted { ($0.humans.count, $1.code) > ($1.humans.count, $0.code) }
        for room in open {
            if let joined = try? await joinRoom(code: room.code, user: user, requireAlive: true) { return joined }
        }
        return try await createRoom(host: user, config: LobbyPolicy.quickConfig, maxPlayers: LobbyPolicy.quickTableSize,
                                    isPublic: true, quick: true)
    }

    /// Leaves a table that has not started. When the host leaves and somebody else is still there, that person
    /// becomes the host (a lobby has no game state, so the table simply carries on); the room is deleted when
    /// nobody is left. Done in one transaction so a person joining at the same moment is never left behind. When the
    /// game has just begun, the computer takes the seat.
    func leaveRoom(code: String, uid: String) async {
        let ref = rooms().document(code)
        let hasBegun = try? await db.runTransaction { tx, errorPointer -> Any? in
            let snap: DocumentSnapshot
            do { snap = try tx.getDocument(ref) } catch let e as NSError { errorPointer?.pointee = e; return nil }
            guard var room = Self.decode(snap) else { return nil }
            guard room.status == "lobby" else { return room.status == "playing" && room.hostUid != uid && room.isOpen(with: uid) }
            room.seats.removeAll { $0.uid == uid }
            if room.hostUid == uid {
                if let next = room.humans.first(where: { $0.uid != nil }), let nextUid = next.uid {
                    var fields = Self.seatFields(room)
                    fields["hostUid"] = nextUid
                    fields["hostSeenAt"] = FieldValue.serverTimestamp()
                    tx.updateData(fields, forDocument: ref)
                } else {
                    tx.deleteDocument(ref)
                }
            } else {
                tx.updateData(Self.seatFields(room), forDocument: ref)
            }
            return nil
        }
        if hasBegun as? Bool == true { send(code: code, uid: uid, action: .leaveTable) }
    }

    /// Host: changes the size of the table (a table of friends: how many computers sit with them). Only this one
    /// field is written, so a person who sits down at the same moment is never overwritten.
    func setMaxPlayers(code: String, _ seats: Int) async {
        try? await rooms().document(code).updateData(["maxPlayers": seats])
    }

    /// Host: starts the game. One transaction takes the people who are sitting there right now, fills the empty
    /// seats with computers and turns the room to "playing", so nobody can slip in between "who plays" and
    /// "the game started". Returns the final room.
    func beginPlaying(code: String, hostUid: String) async throws -> Room {
        guard Backend.isConfigured else { throw RoomError.notConfigured }
        let ref = rooms().document(code)
        let result = try await db.runTransaction { tx, errorPointer -> Any? in
            let snap: DocumentSnapshot
            do { snap = try tx.getDocument(ref) } catch let e as NSError { errorPointer?.pointee = e; return nil }
            guard var room = Self.decode(snap), room.hostUid == hostUid else { errorPointer?.pointee = RoomError.notFound as NSError; return nil }
            guard room.status == "lobby" else { errorPointer?.pointee = RoomError.started as NSError; return nil }
            let people = room.humans
            let names = LobbyPolicy.botNames(count: LobbyPolicy.botsNeeded(humans: people.count, tableSize: room.maxPlayers),
                                             avoiding: people.map { $0.name })
            room.seats = people + names.map { Seat(uid: nil, name: $0, isBot: true, botLevel: .normal) }
            room.status = "playing"
            var fields = Self.seatFields(room)
            fields["status"] = "playing"
            tx.updateData(fields, forDocument: ref)
            return Self.encode(room)
        }
        guard let dict = result as? [String: Any], let room = Self.decode(dict, code: code) else { throw RoomError.notFound }
        return room
    }

    func setStatus(code: String, _ status: String) async {
        try? await rooms().document(code).updateData(["status": status])
    }

    /// Host: "I am still here" (lobby and game). Others read the change, not the clock, so a phone clock that is off
    /// cannot make a healthy table look dead.
    func heartbeat(code: String) {
        rooms().document(code).updateData(["hostSeenAt": FieldValue.serverTimestamp()])
    }

    /// Random tables: the start time everybody sees in the countdown.
    func setStartsAt(code: String, _ date: Date) {
        rooms().document(code).updateData(["startsAt": Timestamp(date: date)])
    }

    /// Calls `handler` with the room whenever it changes, and with `nil` only when the room has really been deleted
    /// on the server. A listener error, a snapshot from the offline cache that does not have the room, or a
    /// document that cannot be read say nothing about whether the table still exists, so they are ignored.
    func listenRoom(code: String, _ handler: @escaping (Room?) -> Void) {
        listeners.append(rooms().document(code).addSnapshotListener { snap, _ in
            guard let snap else { return }
            if !snap.exists {
                if !snap.metadata.isFromCache { handler(nil) }
                return
            }
            if let room = Self.decode(snap) { handler(room) }
        })
    }

    // MARK: Oyun

    /// Ev sahibi: her oyuncuya kendi (gizlenmiş) görünümünü yazar.
    func publish(code: String, state: GameState) {
        let batch = db.batch()
        for p in state.players where !p.isBot {
            guard let uid = p.uid else { continue }
            let ref = rooms().document(code).collection("views").document(uid)
            batch.setData(["state": Self.json(state.redacted(for: p.id)), "seq": state.eventSeq,
                           "updatedAt": FieldValue.serverTimestamp(), "expireAt": Self.expiry()], forDocument: ref)
        }
        batch.commit()
    }

    func listenView(code: String, uid: String, _ handler: @escaping (GameState) -> Void) {
        listeners.append(rooms().document(code).collection("views").document(uid).addSnapshotListener { snap, _ in
            guard let s = snap?.data()?["state"] as? String, let d = s.data(using: .utf8),
                  let st = try? JSONDecoder().decode(GameState.self, from: d) else { return }
            handler(st)
        })
    }

    func send(code: String, uid: String, action: Action) {
        rooms().document(code).collection("actions").addDocument(data: [
            "uid": uid, "action": Self.json(action), "createdAt": FieldValue.serverTimestamp(),
            "expireAt": Self.expiry(),
        ])
    }

    /// The host: every move of the others, in the order in which the server got them. All of them belong to this game, and what
    /// has been read is deleted. This phone's clock has no say in it: when it ran a little fast, a move looked too old.
    func listenActions(code: String, _ handler: @escaping (String, Action) -> Void) {
        listeners.append(rooms().document(code).collection("actions").order(by: "createdAt")
            .addSnapshotListener { snap, _ in
                for change in snap?.documentChanges ?? [] where change.type == .added {
                    let d = change.document.data()
                    guard let uid = d["uid"] as? String, let s = d["action"] as? String, let data = s.data(using: .utf8),
                          let a = try? JSONDecoder().decode(Action.self, from: data) else { continue }
                    handler(uid, a)
                    change.document.reference.delete()
                }
            })
    }

    func stopListening() {
        listeners.forEach { $0.remove() }
        listeners = []
    }

    // MARK: Hesap silme ve bildirim

    /// Called while the account is being deleted (before the sign-in itself is removed, because the security
    /// rules need it). Deletes the rooms this person hosts, with their game views and queued moves, and takes
    /// the person out of other rooms that are still in the lobby. Best effort: a failure here never blocks
    /// the account deletion, and the TTL policy removes anything that is left.
    func deleteUserData(uid: String) async {
        guard Backend.isConfigured else { return }
        if let hosted = try? await rooms().whereField("hostUid", isEqualTo: uid).getDocuments() {
            for doc in hosted.documents {
                let members = (doc.data()["memberUids"] as? [String]) ?? []
                for member in members {
                    try? await doc.reference.collection("views").document(member).delete()
                }
                if let moves = try? await doc.reference.collection("actions").getDocuments() {
                    for move in moves.documents { try? await move.reference.delete() }
                }
                try? await doc.reference.delete()
            }
        }
        if let joined = try? await rooms().whereField("memberUids", arrayContains: uid).getDocuments() {
            for doc in joined.documents where (doc.data()["hostUid"] as? String) != uid {
                await leaveRoom(code: doc.documentID, uid: uid)
            }
        }
    }

    /// "Bildir ve engelle": stores a report that only the app's owner can read (see firestore.rules).
    func report(code: String, reporterUid: String, reportedUid: String, reportedName: String) async {
        guard Backend.isConfigured else { return }
        _ = try? await db.collection("reports").addDocument(data: [
            "reporterUid": reporterUid, "reportedUid": reportedUid, "reportedName": reportedName,
            "roomCode": code, "createdAt": FieldValue.serverTimestamp(),
            "expireAt": Self.expiry(after: Self.reportRetention),
        ])
    }

    // MARK: Kodlama

    static func makeCode() -> String {
        let chars = Array(LobbyPolicy.codeLetters)
        return String((0..<5).map { _ in chars.randomElement()! })
    }

    static func json<T: Encodable>(_ v: T) -> String {
        String(data: (try? JSONEncoder().encode(v)) ?? Data(), encoding: .utf8) ?? ""
    }

    static func seatFields(_ r: Room) -> [String: Any] {
        ["seats": json(r.seats), "memberUids": r.seats.compactMap { $0.uid },
         "humanCount": r.seats.filter { !$0.isBot }.count]
    }

    static func encode(_ r: Room, create: Bool = false) -> [String: Any] {
        var d = seatFields(r)
        d["hostUid"] = r.hostUid; d["status"] = r.status; d["isPublic"] = r.isPublic; d["quick"] = r.quick
        d["maxPlayers"] = r.maxPlayers; d["config"] = json(r.config)
        if create {
            d["createdAt"] = FieldValue.serverTimestamp(); d["expireAt"] = expiry()
            d["hostSeenAt"] = FieldValue.serverTimestamp()
            if let start = r.startsAt { d["startsAt"] = Timestamp(date: start) }
        }
        return d
    }

    static func decode(_ snap: DocumentSnapshot) -> Room? { snap.data().flatMap { decode($0, code: snap.documentID) } }
    static func decode(_ d: [String: Any], code: String? = nil) -> Room? {
        guard let host = d["hostUid"] as? String, let status = d["status"] as? String,
              let seatsStr = d["seats"] as? String, let seats = try? JSONDecoder().decode([Seat].self, from: Data(seatsStr.utf8)),
              let cfgStr = d["config"] as? String, let cfg = try? JSONDecoder().decode(RuleConfig.self, from: Data(cfgStr.utf8))
        else { return nil }
        // Whatever is in the database, a table has 3 to 5 seats (the rules enforce it too; this is the second lock).
        let size = min(LobbyPolicy.maxPlayers, max(LobbyPolicy.minPlayers, d["maxPlayers"] as? Int ?? LobbyPolicy.quickTableSize))
        return Room(code: code ?? (d["code"] as? String ?? ""), hostUid: host, status: status,
                    isPublic: d["isPublic"] as? Bool ?? false, quick: d["quick"] as? Bool ?? false,
                    maxPlayers: size, seats: Array(seats.prefix(LobbyPolicy.maxPlayers + 3)), config: cfg,
                    createdAt: (d["createdAt"] as? Timestamp)?.dateValue(),
                    startsAt: (d["startsAt"] as? Timestamp)?.dateValue(),
                    hostSeenAt: (d["hostSeenAt"] as? Timestamp)?.dateValue())
    }
}
