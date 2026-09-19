import Foundation
import SwiftUI
import AmerikanoCore

/// Oyun ekranının konuştuğu ortak arayüz.
@MainActor
class GameSession: ObservableObject, Identifiable {
    let id = UUID()
    @Published var state: GameState?
    @Published var toast: String?
    var mySeat: Int = 0
    var isHost: Bool { true }
    var isOnline: Bool { false }
    var roomCode: String? { nil }

    func submit(_ action: Action) {}
    func close() {}

    func showToast(_ text: String) {
        toast = text
        let t = text
        Task { try? await Task.sleep(nanoseconds: 2_500_000_000); if toast == t { toast = nil } }
    }
}

/// Oyunun hakemi: kurallar burada işler. Çevrimdışı oyunda tek başına, online'da ev sahibi cihazda çalışır.
@MainActor
final class HostSession: GameSession {
    private let service: RoomService?
    private let code: String?
    private let hostUid: String?
    private var loop: Task<Void, Never>?
    private var claimDeadline: Date = .distantPast
    private let claimWindow: TimeInterval = 1.8
    private let turnLimit: TimeInterval = 75

    override var isOnline: Bool { service != nil }
    override var roomCode: String? { code }

    init(state: GameState, mySeat: Int, service: RoomService? = nil, code: String? = nil, hostUid: String? = nil) {
        self.service = service
        self.code = code
        self.hostUid = hostUid
        super.init()
        self.state = state
        self.mySeat = mySeat
        if let service, let code {
            service.listenActions(code: code) { [weak self] uid, action in
                Task { @MainActor in self?.receive(action, fromUID: uid) }
            }
        }
        publish()
        drive()
    }

    override func submit(_ action: Action) { handle(action, seat: mySeat) }

    private func receive(_ action: Action, fromUID uid: String) {
        guard let seat = state?.players.first(where: { $0.uid == uid })?.id else { return }
        handle(action, seat: seat)
    }

    private func handle(_ action: Action, seat: Int) {
        guard state != nil else { return }
        // Ortadan alma penceresi boyunca sıradaki oyuncunun çekişi bekler.
        if case .drawDeck = action, waitForClaimWindow(action, seat) { return }
        if case .drawDiscard = action, waitForClaimWindow(action, seat) { return }
        do {
            try state!.apply(action, by: seat)
            changed()
        } catch {
            if seat == mySeat { showToast(error.localizedDescription) }
        }
    }

    private func waitForClaimWindow(_ action: Action, _ seat: Int) -> Bool {
        let remaining = claimDeadline.timeIntervalSinceNow
        guard remaining > 0 else { return false }
        Task {
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000) + 50_000_000)
            handle(action, seat: seat)
        }
        return true
    }

    private func changed() {
        publish()
        drive()
    }

    private func publish() {
        guard let service, let code, let state else { return }
        service.publish(code: code, state: state)
        if state.phase == .gameOver { Task { await service.setStatus(code: code, "finished") } }
    }

    // MARK: Bot ve zamanlayıcı döngüsü

    private func drive() {
        loop?.cancel()
        loop = Task { await step() }
    }

    private func sleep(_ seconds: Double) async -> Bool {
        do { try await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)); return !Task.isCancelled }
        catch { return false }
    }

    private func step() async {
        guard let s = state else { return }
        switch s.phase {
        case .gameOver: return
        case .handOver:
            guard isOnline else { return }
            if await sleep(15) { handle(.nextHand, seat: mySeat) }
        case .draw, .play:
            if s.phase == .draw && s.discardFresh {
                let humansWhoCanClaim = s.claimEligibleSeats().filter { !s.players[$0].isBot }
                if !humansWhoCanClaim.isEmpty {
                    claimDeadline = Date().addingTimeInterval(claimWindow)
                    guard await sleep(claimWindow) else { return }
                }
                if let seat = botClaimant(state!) {
                    handle(.claim, seat: seat)
                    return
                }
            }
            let seat = state!.current
            if state!.players[seat].isBot {
                guard await sleep(Double.random(in: 0.7...1.3)) else { return }
                handle(Bot.nextAction(state: state!, seat: seat), seat: seat)
            } else if isOnline {
                guard await sleep(turnLimit) else { return }
                autoPlayTurn(seat)
            }
        }
    }

    private func botClaimant(_ s: GameState) -> Int? {
        guard let from = s.lastDiscardBy else { return nil }
        let n = s.players.count
        let eligible = Set(s.claimEligibleSeats())
        for k in 1..<n {
            let seat = (from + k) % n
            if eligible.contains(seat), s.players[seat].isBot, Bot.wantsClaim(state: s, seat: seat) { return seat }
        }
        return nil
    }

    /// Süresi dolan insan oyuncunun turunu bot oynar.
    private func autoPlayTurn(_ seat: Int) {
        guard var s = state, s.current == seat else { return }
        var guardCount = 0
        while s.current == seat, s.phase == .draw || s.phase == .play, guardCount < 30 {
            guardCount += 1
            var probe = s
            probe.players[seat].botLevel = .normal
            if (try? s.apply(Bot.nextAction(state: probe, seat: seat), by: seat)) == nil { break }
        }
        state = s
        showToast("Süre doldu, tur otomatik oynandı.")
        changed()
    }

    override func close() {
        loop?.cancel()
        service?.stopListening()
    }
}

/// Online oyunda ev sahibi olmayan oyuncu: sadece kendi görünümünü dinler, hamleleri gönderir.
@MainActor
final class ClientSession: GameSession {
    private let service: RoomService
    private let code: String
    private let uid: String

    override var isHost: Bool { false }
    override var isOnline: Bool { true }
    override var roomCode: String? { code }

    init(service: RoomService, code: String, uid: String) {
        self.service = service
        self.code = code
        self.uid = uid
        super.init()
        service.listenView(code: code, uid: uid) { [weak self] st in
            Task { @MainActor in
                guard let self else { return }
                self.state = st
                if let seat = st.players.first(where: { $0.uid == uid })?.id { self.mySeat = seat }
            }
        }
    }

    override func submit(_ action: Action) { service.send(code: code, uid: uid, action: action) }
    override func close() { service.stopListening() }
}
