import Foundation
import AmerikanoCore

/// The online table this person sits at. A phone closes apps in the background: for want of memory, or because somebody wiped it
/// away. That is not leaving the table, so the home screen shows the way back for as long as the table is open. The phone of the
/// host is the referee, so there the whole game is kept.
@MainActor
final class TableMemory: ObservableObject {
    /// The table this phone sits at.
    static let phone = TableMemory()
    /// Half an hour later the others have long gone.
    static let tooLate: TimeInterval = 30 * 60

    private struct Kept: Codable {
        var code: String
        var uid: String
        /// When something last happened at the table.
        var at = Date()
        /// Only on the phone of the host, once the game has begun.
        var state: GameState?
        var seat = 0
        var order: [Int] = []
    }

    /// The table she can go back to. The home screen looks for it.
    @Published var open: Room?

    private let file = SaveFile<Kept>("online-table.json")
    private var kept: Kept?
    private var looking: RoomService?

    private init() { kept = file.read() }

    func keep(code: String, uid: String, state: GameState? = nil, seat: Int = 0, order: [Int] = []) {
        let now = Kept(code: code, uid: uid, state: state, seat: seat, order: order)
        kept = now
        file.save(now)
    }

    /// One person has one seat: the one at another table is given up. The way back is no longer needed, and the home screen, which
    /// stays alive behind the lobby, must stop looking: it would take the game that starts here for one without a referee.
    func sitDown(at code: String, uid: String) {
        stopLooking()
        if let old = kept, old.code != code { giveUp(old) }
        keep(code: code, uid: uid)
    }

    private func giveUp(_ k: Kept) {
        forget()
        Task {
            let service = RoomService()
            if k.state != nil { await service.setStatus(code: k.code, "abandoned") } else { await service.leaveRoom(code: k.code, uid: k.uid) }
        }
    }

    /// She has left, or the table is closed.
    func forget() {
        stopLooking()
        kept = nil
        file.clear()
    }

    /// The home screen is there: is this person still sitting at a table?
    func look(for uid: String) {
        guard let k = kept, k.uid == uid else { return }
        stopLooking()
        if Date().timeIntervalSince(k.at) > Self.tooLate { return giveUp(k) }
        let service = RoomService()
        looking = service
        service.listenRoom(code: k.code) { [weak self] room in
            Task { @MainActor in
                guard let self, self.looking === service, room?.isFromBefore(uid) != true else { return }
                guard let room, room.isOpen(with: uid) else { self.forget(); return }
                if room.status == "playing", room.hostUid == uid, k.state == nil {
                    // The phone was gone before it had written down the game it referees: the others are told, so nobody waits for ever.
                    self.forget()
                    await service.setStatus(code: k.code, "abandoned")
                } else {
                    self.open = room
                }
            }
        }
    }

    func stopLooking() {
        looking?.stopListening()
        looking = nil
        if open != nil { open = nil }
    }

    /// Back to the running game, as the referee or as a guest.
    func goBack(to room: Room, uid: String) -> GameSession? {
        guard let k = kept else { return nil }
        stopLooking()
        guard room.hostUid == uid else { return ClientSession(service: RoomService(), code: room.code, uid: uid) }
        guard var state = k.state else { return nil }
        // Nobody could play while the referee was gone, so the person in turn gets the full time again.
        state.setAway(k.seat, false)
        state.turnDeadline = nil
        return HostSession(state: state, mySeat: k.seat, service: RoomService(), code: room.code, hostUid: uid, handOrder: k.order, quick: room.quick)
    }
}
