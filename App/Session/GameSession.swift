import Foundation
import SwiftUI
import AmerikanoCore

/// A persistent coach message (replaces the old fading toast). `key` is an `L10n` key.
struct BannerMessage: Equatable {
    enum Tone { case info, ready, warning }
    var key: String
    var args: [String] = []
    var tone: Tone = .info
}

/// Oyun ekranının konuştuğu ortak arayüz.
@MainActor
class GameSession: ObservableObject, Identifiable {
    /// Online turn clock: 180 s per turn, a warning at 30 s, "more time" adds 60 s (at most twice).
    static let onlineTurnLimit: TimeInterval = 180
    static let warningSeconds: TimeInterval = 30
    static let extensionSeconds: TimeInterval = 60
    static let maxExtensions = 2

    let id = UUID()
    @Published var state: GameState? { didSet { stateDidChange() } }
    @Published var banner: BannerMessage?
    @Published private(set) var canUndo = false
    /// The most recent move the engine refused. Prevention is the rule, so this is a UI bug indicator.
    @Published var lastError: GameError?
    /// The local player's card order, kept so an autosaved game restores her arrangement.
    @Published var handOrder: [Int] = []

    var mySeat: Int = 0
    var isHost: Bool { true }
    var isOnline: Bool { false }
    var roomCode: String? { nil }

    /// When the current online turn ends (nil offline: there is no timer).
    var turnDeadline: Date? { state?.turnDeadline }

    private var warningTask: Task<Void, Never>?

    func submit(_ action: Action) {}
    func undo() {}
    func close() {}
    /// Ends the "take it from the middle" wait early when the player has decided not to take it.
    func skipClaimWait() {}
    /// True while the out-of-turn wait is running, it is the local player's turn to draw, and skipping cannot
    /// take a claim away from anyone else.
    @Published var claimWaitActive = false
    var canSkipClaimWait: Bool { false }
    /// Online: asks for 60 more seconds.
    func requestMoreTime() {}
    /// The local player's card order changed (autosave hook).
    func updateHandOrder(_ ids: [Int]) { handOrder = ids }

    /// The coach's suggestion for the local player. Never commits anything.
    func hint() -> Hint? {
        guard let state else { return nil }
        return Advisor.hint(state: state, seat: mySeat)
    }

    func setCanUndo(_ value: Bool) { if canUndo != value { canUndo = value } }

    // MARK: Legacy shim for the old GameView (TABLE deletes both when the new table lands)

    @Published var toast: String?
    func showToast(_ text: String) {
        toast = text
        let t = text
        Task { try? await Task.sleep(nanoseconds: 2_500_000_000); if toast == t { toast = nil } }
    }

    // MARK: Turn warning

    private func stateDidChange() {
        warningTask?.cancel()
        warningTask = nil
        guard isOnline, let s = state, s.current == mySeat, s.phase == .draw || s.phase == .play,
              let deadline = s.turnDeadline else {
            if banner?.key == "online.timeLeft" { banner = nil }
            return
        }
        let fireIn = deadline.timeIntervalSinceNow - Self.warningSeconds
        warningTask = Task { [weak self] in
            if fireIn > 0 {
                do { try await Task.sleep(nanoseconds: UInt64(fireIn * 1_000_000_000)) } catch { return }
            }
            guard let self, !Task.isCancelled else { return }
            let left = max(0, Int(deadline.timeIntervalSinceNow.rounded()))
            self.banner = BannerMessage(key: "online.timeLeft", args: [String(left)], tone: .warning)
        }
    }
}

/// Oyunun hakemi: kurallar burada işler. Çevrimdışı oyunda tek başına, online'da ev sahibi cihazda çalışır.
@MainActor
final class HostSession: GameSession {
    struct Snapshot { var state: GameState; var seat: Int; var seq: Int }
    static let historyLimit = 40

    private let service: RoomService?
    private let code: String?
    private let hostUid: String?
    private var loop: Task<Void, Never>?
    private var claimDeadline: Date = .distantPast
    private var claimSkipped = false
    private var history: [Snapshot] = []
    private var turnKey: String?
    private var extensionsUsed = 0

    override var isOnline: Bool { service != nil }
    override var roomCode: String? { code }

    private var claimWindow: TimeInterval { AppSettings.shared.gameSpeed.claimWindow }

    init(state: GameState, mySeat: Int, service: RoomService? = nil, code: String? = nil, hostUid: String? = nil,
         handOrder: [Int] = []) {
        self.service = service
        self.code = code
        self.hostUid = hostUid
        super.init()
        self.state = state
        self.mySeat = mySeat
        self.handOrder = handOrder
        if let service, let code {
            service.listenActions(code: code) { [weak self] uid, action in
                Task { @MainActor in self?.receive(action, fromUID: uid) }
            }
        }
        refreshUndo()
        publish()
        drive()
    }

    override func submit(_ action: Action) { handle(action, seat: mySeat) }

    override func updateHandOrder(_ ids: [Int]) {
        handOrder = ids
        autosave()
    }

    private func receive(_ action: Action, fromUID uid: String) {
        guard let seat = state?.players.first(where: { $0.uid == uid })?.id else { return }
        handle(action, seat: seat)
    }

    private func handle(_ action: Action, seat: Int) {
        guard let before = state else { return }
        if case .moreTime = action { grantMoreTime(seat); return }
        // Ortadan alma penceresi boyunca sıradaki oyuncunun çekişi bekler.
        if case .drawDeck = action, waitForClaimWindow(action, seat) { return }
        if case .drawDiscard = action, waitForClaimWindow(action, seat) { return }
        do {
            try state!.apply(action, by: seat)
            pushHistory(before, seat: seat)
            lastError = nil
            changed()
        } catch let e as GameError {
            if seat == mySeat { lastError = e }
        } catch {}
    }

    private func waitForClaimWindow(_ action: Action, _ seat: Int) -> Bool {
        guard !claimSkipped else { return false }
        let remaining = claimDeadline.timeIntervalSinceNow
        guard remaining > 0 else { return false }
        Task {
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000) + 50_000_000)
            handle(action, seat: seat)
        }
        return true
    }

    /// Nobody but the local player's own turn may end the window early: online, another human who is still
    /// eligible to claim keeps the whole window.
    override var canSkipClaimWait: Bool {
        guard claimWaitActive, let s = state, s.current == mySeat, s.phase == .draw else { return false }
        return s.claimEligibleSeats().allSatisfy { s.players[$0].isBot || $0 == mySeat }
    }

    override func skipClaimWait() {
        guard canSkipClaimWait else { return }
        claimWaitActive = false
        claimSkipped = true
        claimDeadline = .distantPast
        drive()
    }

    // MARK: Undo

    private func pushHistory(_ before: GameState, seat: Int) {
        history.append(Snapshot(state: before, seat: seat, seq: before.eventSeq))
        if history.count > Self.historyLimit { history.removeFirst(history.count - Self.historyLimit) }
    }

    /// Index of the snapshot taken just before the local player drew this turn.
    private var turnStartIndex: Int? {
        guard !isOnline, let s = state, s.current == mySeat, s.phase == .play else { return nil }
        return history.lastIndex { $0.seat == mySeat && $0.state.current == mySeat && $0.state.phase == .draw }
    }

    private func refreshUndo() { setCanUndo(turnStartIndex != nil) }

    /// Takes the local player's current turn back to its start, then lets the bots carry on.
    override func undo() {
        guard let i = turnStartIndex else {
            banner = BannerMessage(key: isOnline ? "coach.noUndoOnline" : "coach.nothingToUndo", tone: .info)
            return
        }
        state = history[i].state
        history.removeSubrange(i...)
        banner = BannerMessage(key: "coach.undoneTurn", tone: .info)
        changed()
    }

    private func changed() {
        refreshUndo()
        publish()
        autosave()
        drive()
    }

    private func autosave() {
        guard !isOnline, let state else { return }
        if state.phase == .gameOver { GameStore.shared.clear() }
        else { GameStore.shared.save(state: state, mySeat: mySeat, order: handOrder) }
    }

    private func publish() {
        guard let service, let code, let state else { return }
        service.publish(code: code, state: state)
        if state.phase == .gameOver { Task { await service.setStatus(code: code, "finished") } }
    }

    // MARK: Online turn clock

    /// Sets (once per turn) the deadline everyone sees. Returns the deadline for the current human turn.
    private func ensureDeadline(for seat: Int) -> Date {
        guard let s = state else { return .distantFuture }
        let taken = s.players[seat].turnsTaken - (s.phase == .play ? 1 : 0)
        let key = "\(s.handIndex)-\(seat)-\(taken)"
        if turnKey != key || s.turnDeadline == nil {
            turnKey = key
            extensionsUsed = 0
            state!.turnDeadline = Date().addingTimeInterval(Self.onlineTurnLimit)
            publish()
        }
        return state!.turnDeadline ?? .distantFuture
    }

    private func grantMoreTime(_ seat: Int) {
        guard isOnline, let s = state, s.current == seat, extensionsUsed < Self.maxExtensions,
              let d = s.turnDeadline, d.timeIntervalSinceNow <= Self.warningSeconds + 1 else { return }
        extensionsUsed += 1
        state!.turnDeadline = d.addingTimeInterval(Self.extensionSeconds)
        banner = nil
        publish()
        drive()
    }

    override func requestMoreTime() { handle(.moreTime, seat: mySeat) }

    // MARK: Bot ve zamanlayıcı döngüsü

    private func drive() {
        loop?.cancel()
        claimWaitActive = false
        loop = Task { await step() }
    }

    private func sleep(_ seconds: Double) async -> Bool {
        do { try await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000)); return !Task.isCancelled }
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
                if !humansWhoCanClaim.isEmpty && !claimSkipped {
                    claimDeadline = Date().addingTimeInterval(claimWindow)
                    claimWaitActive = true
                    guard await sleep(claimWindow) else { return }
                    claimWaitActive = false
                }
                if let seat = botClaimant(state!) {
                    handle(.claim, seat: seat)
                    return
                }
            }
            let seat = state!.current
            if state!.players[seat].isBot {
                claimSkipped = false
                guard await sleep(Double.random(in: AppSettings.shared.gameSpeed.botDelay)) else { return }
                handle(Bot.nextAction(state: state!, seat: seat), seat: seat)
            } else if isOnline {
                let deadline = ensureDeadline(for: seat)
                guard await sleep(deadline.timeIntervalSinceNow) else { return }
                forcedDrawOnTimeout(seat)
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

    /// Online only. When time runs out the host applies ONLY the forced draw, never a discard or an opening.
    private func forcedDrawOnTimeout(_ seat: Int) {
        guard let s = state, s.current == seat, s.phase == .draw else { return }
        claimSkipped = true
        handle(.drawDeck, seat: seat)
        claimSkipped = false
    }

    override func close() {
        loop?.cancel()
        service?.stopListening()
        if !isOnline { GameStore.shared.flush() }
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
    override func requestMoreTime() { service.send(code: code, uid: uid, action: .moreTime) }
    override func undo() { banner = BannerMessage(key: "coach.noUndoOnline", tone: .info) }
    override func close() { service.stopListening() }
}
