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

private extension Array {
    /// The element at `index`, or nil when there is none.
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// Something is wrong with an online table that the player should be told about.
enum TableProblem: Equatable {
    /// The table's host has not been heard from for a while (phone locked, app closed, no network).
    case hostSilent
    /// The host ended the game or left it; there is nothing to wait for.
    case hostLeft
}

/// Oyun ekranının konuştuğu ortak arayüz.
@MainActor
class GameSession: ObservableObject, Identifiable {
    /// Online turn clock: the limit per turn comes from `LobbyPolicy.turnLimit`, a warning at 30 s,
    /// "more time" adds 60 s (at most twice).
    static let warningSeconds: TimeInterval = 30
    static let extensionSeconds: TimeInterval = 60
    static let maxExtensions = 2

    let id = UUID()
    @Published var state: GameState? { didSet { stateDidChange() } }
    @Published var banner: BannerMessage?
    /// Online: set when the table cannot go on normally (see `TableProblem`). Always nil offline.
    @Published var tableProblem: TableProblem?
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
    /// Online: the local player can report the people at the table (App Store guideline 1.2).
    var canReport: Bool { false }
    /// Online: reports the person in this seat. The report goes to the app's owner (see `RoomService.report`).
    func report(seat: Int) {}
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
    /// A random table ("quick"): shorter turns, because strangers are waiting.
    private let quick: Bool
    /// Who ran out of time how often in a row (online). Never sent to anybody.
    private var away = AwayTracker()
    private var heartbeat: Task<Void, Never>?

    override var isOnline: Bool { service != nil }
    override var roomCode: String? { code }
    override var canReport: Bool { service != nil && hostUid != nil }

    override func report(seat: Int) {
        guard let service, let code, let me = hostUid, let p = state?.players[safe: seat], let reported = p.uid, reported != me else { return }
        let name = p.name
        Task { await service.report(code: code, reporterUid: me, reportedUid: reported, reportedName: name) }
    }

    private var claimWindow: TimeInterval { AppSettings.shared.gameSpeed.claimWindow }

    init(state: GameState, mySeat: Int, service: RoomService? = nil, code: String? = nil, hostUid: String? = nil,
         handOrder: [Int] = [], quick: Bool = false) {
        self.service = service
        self.code = code
        self.hostUid = hostUid
        self.quick = quick
        super.init()
        self.state = state
        self.mySeat = mySeat
        self.handOrder = handOrder
        if let service, let code {
            service.listenActions(code: code) { [weak self] uid, action in
                Task { @MainActor in self?.receive(action, fromUID: uid) }
            }
            // "I am still here": the other players watch this to know whether the table is alive.
            heartbeat = Task {
                while !Task.isCancelled {
                    service.heartbeat(code: code)
                    try? await Task.sleep(nanoseconds: 10_000_000_000)
                }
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

    /// `auto` = the move comes from the computer (a bot, or a person's seat on autopilot), not from the person.
    private func handle(_ action: Action, seat: Int, auto: Bool = false) {
        guard let before = state else { return }
        // Table management: never an engine move.
        switch action {
        case .moreTime: grantMoreTime(seat); return
        case .leaveTable: seatLeft(seat); return
        case .imBack: cameBack(seat); return
        default: break
        }
        // Ortadan alma penceresi boyunca sıradaki oyuncunun çekişi bekler.
        if case .drawDeck = action, waitForClaimWindow(action, seat, auto) { return }
        if case .drawDiscard = action, waitForClaimWindow(action, seat, auto) { return }
        do {
            try state!.apply(action, by: seat)
            pushHistory(before, seat: seat)
            lastError = nil
            if !auto { personActed(seat) }
            changed()
        } catch let e as GameError {
            if seat == mySeat { lastError = e }
        } catch {}
    }

    private func waitForClaimWindow(_ action: Action, _ seat: Int, _ auto: Bool) -> Bool {
        guard !claimSkipped else { return false }
        let remaining = claimDeadline.timeIntervalSinceNow
        guard remaining > 0 else { return false }
        Task {
            try? await Task.sleep(nanoseconds: UInt64(remaining * 1_000_000_000) + 50_000_000)
            handle(action, seat: seat, auto: auto)
        }
        return true
    }

    // MARK: People leaving, going away and coming back (online)

    /// A person made a real move: they are here, so the missed-turn count starts again and the computer gives the seat back.
    private func personActed(_ seat: Int) {
        guard isOnline, state?.players.indices.contains(seat) == true, state?.players[seat].isBot == false else { return }
        away.acted(seat)
        if state?.players[seat].isAway == true { state?.setAway(seat, false) }
    }

    /// A person left the table. The computer sits down in their place with their name, so the game goes on for
    /// everybody else. (The host leaving ends the game for everyone: see `close()`.)
    private func seatLeft(_ seat: Int) {
        guard isOnline, seat != mySeat, var s = state, s.players.indices.contains(seat), !s.players[seat].isBot else { return }
        s.replaceWithBot(seat: seat)
        state = s
        away.acted(seat)
        changed()
    }

    /// A person whose seat was on autopilot says they are back.
    private func cameBack(_ seat: Int) {
        guard isOnline, state?.players.indices.contains(seat) == true, state?.players[seat].isAway == true else { return }
        away.acted(seat)
        state?.setAway(seat, false)
        changed()
    }

    /// Online only: a person's time ran out. The host plays the draw and a discard for them, never an opening or a
    /// lay-off, so the table keeps moving without making decisions that matter. The second time in a row the seat
    /// goes on autopilot until the person says they are back.
    private func turnTimedOut(_ seat: Int) {
        guard var s = state, s.playTimeout(seat: seat, tracker: &away) else { return }
        state = s
        changed()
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
            state!.turnDeadline = Date().addingTimeInterval(LobbyPolicy.turnLimit(quick: quick, missedTurns: away.missedTurns(seat)))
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
                let humansWhoCanClaim = s.claimEligibleSeats().filter { !s.players[$0].isBot && !s.players[$0].isAway }
                if !humansWhoCanClaim.isEmpty && !claimSkipped {
                    claimDeadline = Date().addingTimeInterval(claimWindow)
                    claimWaitActive = true
                    guard await sleep(claimWindow) else { return }
                    claimWaitActive = false
                }
                if let seat = botClaimant(state!) {
                    handle(.claim, seat: seat, auto: true)
                    return
                }
            }
            let seat = state!.current
            // A computer, or a person who is away: the computer plays the seat.
            if state!.players[seat].isBot || state!.players[seat].isAway {
                claimSkipped = false
                guard await sleep(Double.random(in: AppSettings.shared.gameSpeed.botDelay)) else { return }
                handle(Bot.nextAction(state: state!, seat: seat), seat: seat, auto: true)
            } else if isOnline {
                let deadline = ensureDeadline(for: seat)
                guard await sleep(deadline.timeIntervalSinceNow) else { return }
                turnTimedOut(seat)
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

    override func close() {
        loop?.cancel()
        heartbeat?.cancel()
        // The host leaving ends an online game for everybody: the others are told, instead of waiting for ever.
        if let service, let code, state?.phase != .gameOver {
            Task { await service.setStatus(code: code, "abandoned") }
        }
        service?.stopListening()
        if !isOnline { GameStore.shared.flush() }
    }
}

/// Online oyunda ev sahibi olmayan oyuncu: sadece kendi görünümünü dinler, hamleleri gönderir.
@MainActor
final class ClientSession: GameSession {
    /// How long the host's heartbeat (every 10 s) may be missing before the player is told.
    static let hostSilenceLimit: TimeInterval = 45

    private let service: RoomService
    private let code: String
    private let uid: String
    /// The last heartbeat value seen and when it arrived here (by this phone's clock, so a wrong clock cannot matter).
    private var lastBeat: Date?
    private var lastBeatArrived = Date()
    private var watchdog: Task<Void, Never>?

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
        service.listenRoom(code: code) { [weak self] room in
            Task { @MainActor in self?.roomChanged(room) }
        }
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard let self else { return }
                self.checkHost()
            }
        }
    }

    private var gameIsOver: Bool { state?.phase == .gameOver }

    private func roomChanged(_ room: Room?) {
        guard tableProblem != .hostLeft, !gameIsOver else { return }
        // The room is gone, or the host left while the game was still going: nothing more will happen.
        // ("finished" is the normal end of a game; the host's last move may arrive after the room changed.)
        guard let room, room.status != "abandoned" else { tableProblem = .hostLeft; return }
        if room.hostSeenAt != lastBeat {
            lastBeat = room.hostSeenAt
            lastBeatArrived = Date()
            if tableProblem == .hostSilent { tableProblem = nil }
        }
    }

    private func checkHost() {
        guard !gameIsOver, tableProblem != .hostLeft else { return }
        if Date().timeIntervalSince(lastBeatArrived) > Self.hostSilenceLimit { tableProblem = .hostSilent }
    }

    override var canReport: Bool { true }

    override func report(seat: Int) {
        guard let p = state?.players[safe: seat], let reported = p.uid, reported != uid else { return }
        let name = p.name, svc = service, room = code, me = uid
        Task { await svc.report(code: room, reporterUid: me, reportedUid: reported, reportedName: name) }
    }

    override func submit(_ action: Action) { service.send(code: code, uid: uid, action: action) }
    override func requestMoreTime() { service.send(code: code, uid: uid, action: .moreTime) }
    override func undo() { banner = BannerMessage(key: "coach.noUndoOnline", tone: .info) }

    override func close() {
        watchdog?.cancel()
        // Leaving a running game: the computer takes the seat so the others can finish.
        if tableProblem != .hostLeft, !gameIsOver { service.send(code: code, uid: uid, action: .leaveTable) }
        service.stopListening()
    }
}
