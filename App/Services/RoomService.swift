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
    var status: String          // lobby | playing | finished
    var isPublic: Bool
    var maxPlayers: Int
    var seats: [Seat]
    var config: RuleConfig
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

    func createRoom(host: AppUser, config: RuleConfig, maxPlayers: Int, isPublic: Bool) async throws -> Room {
        guard Backend.isConfigured else { throw RoomError.notConfigured }
        for _ in 0..<8 {
            let code = Self.makeCode()
            let ref = rooms().document(code)
            if try await ref.getDocument().exists { continue }
            let room = Room(code: code, hostUid: host.uid, status: "lobby", isPublic: isPublic, maxPlayers: maxPlayers,
                            seats: [Seat(uid: host.uid, name: host.name, isBot: false)], config: config)
            try await ref.setData(Self.encode(room, create: true))
            return room
        }
        throw RoomError.notFound
    }

    func joinRoom(code: String, user: AppUser) async throws -> Room {
        guard Backend.isConfigured else { throw RoomError.notConfigured }
        let ref = rooms().document(code.uppercased())
        let result = try await db.runTransaction { tx, errorPointer -> Any? in
            let snap: DocumentSnapshot
            do { snap = try tx.getDocument(ref) } catch let e as NSError { errorPointer?.pointee = e; return nil }
            guard var room = Self.decode(snap) else { errorPointer?.pointee = RoomError.notFound as NSError; return nil }
            if room.seats.contains(where: { $0.uid == user.uid }) { return Self.encode(room) }
            guard room.status == "lobby" else { errorPointer?.pointee = RoomError.started as NSError; return nil }
            // Bot koltuğu varsa insan ona oturur.
            if room.seats.count >= room.maxPlayers {
                if let botIdx = room.seats.firstIndex(where: { $0.isBot }) { room.seats.remove(at: botIdx) }
                else { errorPointer?.pointee = RoomError.full as NSError; return nil }
            }
            room.seats.append(Seat(uid: user.uid, name: user.name, isBot: false))
            tx.updateData(Self.seatFields(room), forDocument: ref)
            return Self.encode(room)
        }
        guard let dict = result as? [String: Any], let room = Self.decode(dict, code: ref.documentID) else { throw RoomError.notFound }
        return room
    }

    /// Herkese açık ve yer olan bir oda bul; yoksa yeni aç.
    func quickMatch(user: AppUser, config: RuleConfig) async throws -> Room {
        guard Backend.isConfigured else { throw RoomError.notConfigured }
        let snap = try await rooms().whereField("status", isEqualTo: "lobby").whereField("isPublic", isEqualTo: true).limit(to: 10).getDocuments()
        for doc in snap.documents {
            if let room = Self.decode(doc), room.seats.filter({ !$0.isBot }).count < room.maxPlayers,
               let joined = try? await joinRoom(code: room.code, user: user) { return joined }
        }
        return try await createRoom(host: user, config: config, maxPlayers: 4, isPublic: true)
    }

    func leaveRoom(code: String, uid: String, isHost: Bool) async {
        let ref = rooms().document(code)
        if isHost { try? await ref.delete(); return }
        guard let snap = try? await ref.getDocument(), var room = Self.decode(snap) else { return }
        room.seats.removeAll { $0.uid == uid }
        try? await ref.updateData(Self.seatFields(room))
    }

    func updateSeats(_ room: Room) async {
        try? await rooms().document(room.code).updateData(Self.seatFields(room).merging(["maxPlayers": room.maxPlayers,
            "config": Self.json(room.config), "isPublic": room.isPublic]) { $1 })
    }

    func setStatus(code: String, _ status: String) async {
        try? await rooms().document(code).updateData(["status": status])
    }

    func listenRoom(code: String, _ handler: @escaping (Room?) -> Void) {
        listeners.append(rooms().document(code).addSnapshotListener { snap, _ in
            handler(snap.flatMap { Self.decode($0) })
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

    func listenActions(code: String, _ handler: @escaping (String, Action) -> Void) {
        listeners.append(rooms().document(code).collection("actions")
            .whereField("createdAt", isGreaterThan: Timestamp(date: Date().addingTimeInterval(-5)))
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
                await leaveRoom(code: doc.documentID, uid: uid, isHost: false)
            }
        }
    }

    /// "Bu oyuncuyu bildir": stores a report that only the app's owner can read (see firestore.rules).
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
        let chars = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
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
        d["hostUid"] = r.hostUid; d["status"] = r.status; d["isPublic"] = r.isPublic
        d["maxPlayers"] = r.maxPlayers; d["config"] = json(r.config)
        if create { d["createdAt"] = FieldValue.serverTimestamp(); d["expireAt"] = expiry() }
        return d
    }

    static func decode(_ snap: DocumentSnapshot) -> Room? { snap.data().flatMap { decode($0, code: snap.documentID) } }
    static func decode(_ d: [String: Any], code: String? = nil) -> Room? {
        guard let host = d["hostUid"] as? String, let status = d["status"] as? String,
              let seatsStr = d["seats"] as? String, let seats = try? JSONDecoder().decode([Seat].self, from: Data(seatsStr.utf8)),
              let cfgStr = d["config"] as? String, let cfg = try? JSONDecoder().decode(RuleConfig.self, from: Data(cfgStr.utf8))
        else { return nil }
        return Room(code: code ?? (d["code"] as? String ?? ""), hostUid: host, status: status,
                    isPublic: d["isPublic"] as? Bool ?? false, maxPlayers: d["maxPlayers"] as? Int ?? 4, seats: seats, config: cfg)
    }
}
