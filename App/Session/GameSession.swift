import Foundation
import SwiftUI
import AmerikanoCore

/// A persistent coach message (replaces the old fading toast). `key` is an `L10n` key.
struct BannerMessage: Equatable {
    enum Tone { case info, ready, warning }
    var key: String
    var args: [String] = []
    var tone: Tone = .info

    /// So many seconds are left in her turn, and she can have more.
    static let timeLeft = "online.timeLeft"
    /// She has had more time twice: after so many seconds the computer plays for her.
    static let timeEnds = "online.timeEnds"
    /// The clock of her turn speaks.
    var isClock: Bool { key == Self.timeLeft || key == Self.timeEnds }
}

private extension Array {
    /// The element at `index`, or nil when there is none.
    subscript(safe index: Int) -> Element? { indices.contains(index) ? self[index] : nil }
}

/// "Do you want this card?": somebody threw a card that the local player may take out of turn.
struct ClaimOffer: Equatable {
    var card: Card
    /// The seat that threw it.
    var from: Int
    /// Which throw this is about (`ClaimDesk.throwID`).
    var id: Int
    var started = Date()
    /// Online the others are waiting, so there is a clock. Nil offline: the game waits for her answer.
    var seconds: Double?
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
    let id = UUID()
    @Published var state: GameState? { didSet { noticeWhoLeft(oldValue); stateDidChange() } }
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

    func submit(_ action: Action) {}
    func undo() {}
    func close() {}

    /// The question about the thrown card, or nil when there is nothing to ask.
    @Published var claimOffer: ClaimOffer?
    /// Online: the local player said yes, and the player in turn (who has the first right) has not decided yet.
    @Published var claimPending: Int?
    /// Her answer to `claimOffer`.
    func answerClaim(take: Bool) {}
    /// She tapped the thrown card although nobody asked her: the card does not obviously help, but it is her decision.
    /// Online the others do not wait for her answer, so the question simply disappears when the game goes on.
    var canAskAboutThrownCard: Bool {
        guard claimOffer == nil, claimPending == nil, let s = state else { return false }
        return s.claimEligibleSeats().contains(mySeat)
    }
    func askAboutThrownCard() {
        guard canAskAboutThrownCard, let s = state, let id = ClaimDesk.throwID(s), let card = s.discard.last else { return }
        claimOffer = ClaimOffer(card: card, from: s.lastDiscardBy ?? 0, id: id, seconds: nil)
    }

    /// Offline: the computers finish their moves at once and it is her turn (or a question for her) again.
    func hurry() {}
    var canHurry: Bool { false }
    @Published var hurrying = false

    /// Offline, after the last hand: the same players go on for one more, with the scores as they are.
    func playExtraHand() {}
    var canPlayExtraHand: Bool { false }

    /// Online: the local player can report the people at the table (App Store guideline 1.2).
    var canReport: Bool { false }
    /// Online: reports the person in this seat to the app's owner (see `RoomService.report`) and blocks them.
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

    // MARK: Names (online)

    /// What everybody at the table is really called, by seat. Reports and the other phones get these names.
    private var realNames: [String] = []
    /// Seats that are only called "Player 2" on this phone (see `Blocked`). It stays that way at this table: a computer
    /// that takes over keeps the name of the person who left.
    private var nameless = Set<Int>()

    /// Takes a position in which the names are real and gives back the one this phone shows.
    func adopt(_ s: GameState) -> GameState {
        realNames = s.players.map { $0.name }
        return hidingNames(s)
    }

    private func hidingNames(_ s: GameState) -> GameState {
        var s = s
        for p in s.players where p.id != mySeat && Blocked.hides(realNames[safe: p.id] ?? p.name, of: p.uid) { nameless.insert(p.id) }
        for i in nameless where s.players.indices.contains(i) { s.players[i].name = Blocked.standIn(seat: i) }
        return s
    }

    /// For the other phones: each of them decides for itself which names it shows.
    func withRealNames(_ s: GameState) -> GameState {
        var s = s
        for i in nameless where s.players.indices.contains(i) { s.players[i].name = realNames[safe: i] ?? s.players[i].name }
        return s
    }

    /// Blocks the person in this seat: their name disappears at once. Returns what a report has to say.
    func block(seat: Int) -> (uid: String, name: String)? {
        guard seat != mySeat, let s = state, let p = s.players[safe: seat], let uid = p.uid else { return nil }
        Blocked.add(uid, name: p.name)
        state = hidingNames(s)
        return (uid, realNames[safe: seat] ?? p.name)
    }

    // MARK: Somebody leaves (online)

    /// Who has left: a computer plays in their seat. The first name is said while the others play, so it never hides what she has
    /// to do in her own turn.
    @Published private(set) var whoLeft: [String] = []
    /// Since when it can be read.
    private var leftShown = Date()

    private func noticeWhoLeft(_ before: GameState?) {
        guard isOnline, let old = before, let new = state else { return }
        let gone = new.players.filter { $0.isBot && old.players[safe: $0.id]?.isBot == false }.map { $0.name }
        if whoLeft.isEmpty { leftShown = Date() }
        if !gone.isEmpty { whoLeft += gone }
        guard !whoLeft.isEmpty, isHers(old) != isHers(new) else { return }
        // Her turn begins: it has been said, unless there was no time to read it. Then it comes back after her turn.
        if isHers(new), Date().timeIntervalSince(leftShown) > 5 { whoLeft.removeFirst() }
        leftShown = Date()
    }

    private func isHers(_ s: GameState) -> Bool { s.current == mySeat && (s.phase == .draw || s.phase == .play) }

    private func stateDidChange() {
        if claimPending != nil, claimPending != state.flatMap(ClaimDesk.throwID) { claimPending = nil }
        watchTheClock()
    }

    // MARK: The clock of her turn (online)

    private var watch = TurnWatch()
    private var clock: Task<Void, Never>?
    /// The longest time a turn can begin with at this table.
    var fullTurn: TimeInterval { LobbyPolicy.turnLimit(quick: false) }
    /// Asks the referee for more time.
    func askForTime() {}

    /// She did something. Nobody who is busy is hurried: when the time gets short, this phone asks for more by itself, and at once
    /// when she is being reminded. `reading`: she looks at the tray or at a panel, where people think longer before the next tap.
    func touched(reading: Bool = false) {
        watch.touched(at: Date().timeIntervalSinceReferenceDate, reading: reading)
        if banner?.isClock == true { watchTheClock() }
    }

    private func watchTheClock() {
        clock?.cancel()
        guard isOnline, let s = state, isHers(s), s.turnDeadline != nil else { return remind(nil) }
        clock = Task { [weak self] in
            while !Task.isCancelled {
                guard let wait = self?.lookAtTheClock(s) else { return }
                do { try await Task.sleep(nanoseconds: UInt64(max(0, wait) * 1_000_000_000) + 1_000_000) } catch { return }
            }
        }
    }

    /// Does what the clock says, and returns when to look again.
    private func lookAtTheClock(_ s: GameState) -> TimeInterval? {
        guard let deadline = s.turnDeadline?.timeIntervalSinceReferenceDate else { return nil }
        switch watch.step(turn: s.turnName, deadline: deadline, full: fullTurn, drawing: s.phase == .draw, now: Date().timeIntervalSinceReferenceDate) {
        case .wait(let seconds):
            remind(nil)
            return seconds
        case .ask:
            remind(nil)
            askForTime()
            return 0
        case .remind(let seconds, let wait):
            remind(BannerMessage(key: watch.canAsk ? BannerMessage.timeLeft : BannerMessage.timeEnds, args: [String(seconds)], tone: .warning))
            return wait
        }
    }

    private func remind(_ message: BannerMessage?) {
        let before = banner?.isClock == true
        guard let message else {
            if before { banner = nil }
            return
        }
        if !before { Feedback.yourTurn() }
        if banner != message { banner = message }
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
    /// Who may have the thrown card, who is asked and in which order.
    private var desk = ClaimDesk()
    /// Online: until when the people who were asked about this card can answer.
    private var claimWindow: (id: Int, ends: Date)?
    /// The person in turn wants to draw from the deck, but somebody else may still want the thrown card first.
    private var heldDraw: Int?
    private var history: [Snapshot] = []
    /// The turn that has got its time, how often it was made longer, and what was held back from somebody who had missed the one before.
    private var timedTurn: String?
    private var extensionsUsed = 0
    private var heldBack: TimeInterval = 0
    /// A random table ("quick"): shorter turns, because strangers are waiting.
    private let quick: Bool
    /// Who ran out of time how often in a row (online). Never sent to anybody.
    private var away = AwayTracker()
    private var heartbeat: Task<Void, Never>?
    /// When this phone was last seen awake (see `noticeSleep`).
    private var awake = Date()
    /// She has left. What still arrives is not for this table any more.
    private var closed = false

    override var isOnline: Bool { service != nil }
    override var roomCode: String? { code }
    override var canReport: Bool { service != nil && hostUid != nil }

    override func report(seat: Int) {
        guard let service, let code, let me = hostUid, let person = block(seat: seat) else { return }
        Task { await service.report(code: code, reporterUid: me, reportedUid: person.uid, reportedName: person.name) }
    }

    init(state: GameState, mySeat: Int, service: RoomService? = nil, code: String? = nil, hostUid: String? = nil,
         handOrder: [Int] = [], quick: Bool = false) {
        self.service = service
        self.code = code
        self.hostUid = hostUid
        self.quick = quick
        super.init()
        self.mySeat = mySeat
        self.state = service == nil ? state : adopt(state)
        self.handOrder = handOrder
        if let service, let code {
            service.listenActions(code: code) { [weak self] uid, action in
                Task { @MainActor in self?.receive(action, fromUID: uid) }
            }
            // Every 10 seconds "I am still here": the other players watch this to know whether the table is alive.
            heartbeat = Task { [weak self] in
                var second = 0
                while !Task.isCancelled {
                    if second % 10 == 0 { service.heartbeat(code: code) }
                    second += 1
                    do { try await Task.sleep(nanoseconds: 1_000_000_000) } catch { return }
                    self?.noticeSleep()
                }
            }
        }
        refreshUndo()
        publish()
        if isOnline { autosave() }
        drive()
    }

    override func submit(_ action: Action) { handle(action, seat: mySeat) }

    override func updateHandOrder(_ ids: [Int]) {
        handOrder = ids
        autosave()
    }

    private func receive(_ action: Action, fromUID uid: String) {
        guard !closed, let seat = state?.players.first(where: { $0.uid == uid })?.id else { return }
        handle(action, seat: seat)
    }

    /// `auto` = the move comes from the computer (a bot, or a person's seat on autopilot), not from the person.
    private func handle(_ action: Action, seat: Int, auto: Bool = false) {
        noticeSleep()
        guard let before = state else { return }
        // Table management: never an engine move.
        switch action {
        case .moreTime: grantMoreTime(seat); return
        case .leaveTable: seatLeft(seat); return
        case .imBack: cameBack(seat); return
        case .passClaim:
            desk.sync(before)
            desk.decline(seat)
            drive()
            return
        case .claim where !auto:
            // A person wants the thrown card. When they get it is up to the desk: the player in turn comes first.
            guard before.claimEligibleSeats().contains(seat) else { return }
            desk.sync(before)
            desk.want(seat)
            if seat == mySeat { claimOffer = nil; claimPending = ClaimDesk.throwID(before) }
            drive()
            return
        case .drawDeck where !auto && seat == before.current && before.phase == .draw:
            // Choosing the deck sets the thrown card free. If somebody else takes it, that happens first.
            desk.sync(before)
            if desk.step(before, timeIsUp: windowIsOver(before), inTurnPassed: true) != .nothing {
                heldDraw = seat
                drive()
                return
            }
        default: break
        }
        commit(action, seat: seat, auto: auto)
    }

    /// Plays a move for good.
    private func commit(_ action: Action, seat: Int, auto: Bool) {
        guard let before = state else { return }
        do {
            try state!.apply(action, by: seat)
            pushHistory(before, seat: seat)
            lastError = nil
            heldDraw = seat == before.current ? nil : heldDraw
            if !auto { theyAreHere(seat) }
            changed()
        } catch let e as GameError {
            if seat == mySeat { lastError = e }
        } catch {}
    }

    // MARK: The thrown card

    private func windowIsOver(_ s: GameState) -> Bool {
        guard isOnline, let w = claimWindow, w.id == ClaimDesk.throwID(s) else { return false }
        return w.ends <= Date()
    }

    /// Opens the answering time for this card (once) and returns when it ends.
    private func openWindow(_ id: Int) -> Date {
        if let w = claimWindow, w.id == id { return w.ends }
        let ends = Date().addingTimeInterval(LobbyPolicy.claimWindow)
        claimWindow = (id, ends)
        return ends
    }

    /// Tells the asked people's phones that they are being asked (the others only learn that they are not).
    private func publishAsking(_ seats: [Int]?) {
        guard isOnline, state?.asking != seats else { return }
        state!.asking = seats
        publish()
    }

    override func answerClaim(take: Bool) {
        guard claimOffer != nil else { return }
        claimOffer = nil
        handle(take ? .claim : .passClaim, seat: mySeat)
    }

    override func askAboutThrownCard() {
        guard canAskAboutThrownCard, let s = state else { return }
        guard !isOnline else { return super.askAboutThrownCard() }
        desk.sync(s)
        desk.ask(mySeat)
        drive()
    }

    // MARK: Pace

    override var canHurry: Bool {
        guard !isOnline, !hurrying, claimOffer == nil, let s = state else { return false }
        return s.current != mySeat && (s.phase == .draw || s.phase == .play)
    }

    override func hurry() {
        guard canHurry else { return }
        hurrying = true
        drive()
    }

    private func pause(before action: Action) -> Double {
        hurrying ? 0.04 : AppSettings.shared.gameSpeed.pause(before: action)
    }

    override var canPlayExtraHand: Bool { !isOnline && state?.phase == .gameOver }

    override func playExtraHand() {
        guard canPlayExtraHand, state!.addExtraHand() else { return }
        history = []
        changed()
    }

    // MARK: People leaving, going away and coming back (online)

    /// A person made a real move, or asks for more time: the missed turns are forgotten, and the computer gives the seat back.
    /// After a missed turn the next one is short: they get the rest of a normal one now.
    private func theyAreHere(_ seat: Int) {
        guard isOnline, var s = state, s.players.indices.contains(seat), !s.players[seat].isBot else { return }
        away.acted(seat)
        s.setAway(seat, false)
        if seat == s.current, let deadline = s.turnDeadline, timedTurn == s.turnName {
            s.turnDeadline = deadline.addingTimeInterval(heldBack)
            heldBack = 0
        }
        state = s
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
        desk = ClaimDesk()
        heldDraw = nil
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
        guard !closed, let state else { return }
        let over = state.phase == .gameOver
        if !isOnline {
            if over { GameStore.shared.clear() } else { GameStore.shared.save(state: state, mySeat: mySeat, order: handOrder) }
        } else if over {
            TableMemory.phone.forget()
        } else if let code, let hostUid {
            TableMemory.phone.keep(code: code, uid: hostUid, state: withRealNames(state), seat: mySeat, order: handOrder)
        }
    }

    private func publish() {
        guard let service, let code, let state else { return }
        service.publish(code: code, state: withRealNames(state))
        if state.phase == .gameOver { Task { await service.setStatus(code: code, "finished") } }
    }

    // MARK: Online turn clock

    override var fullTurn: TimeInterval { LobbyPolicy.turnLimit(quick: quick) }

    /// Sets (once per turn) the deadline everyone sees, and returns it.
    private func ensureDeadline() -> Date {
        guard let s = state else { return .distantFuture }
        if let deadline = s.turnDeadline, timedTurn == s.turnName { return deadline }
        let limit = LobbyPolicy.turnLimit(quick: quick, missedTurns: away.missedTurns(s.current))
        timedTurn = s.turnName
        extensionsUsed = 0
        heldBack = fullTurn - limit
        let deadline = Date().addingTimeInterval(limit)
        state!.turnDeadline = deadline
        publish()
        return deadline
    }

    /// Whoever asks for more time is there (their phone asks by itself while they are busy, see `TurnWatch`).
    private func grantMoreTime(_ seat: Int) {
        guard isOnline, let s = state, s.current == seat, let deadline = s.turnDeadline, extensionsUsed < LobbyPolicy.extensions else { return }
        extensionsUsed += 1
        state!.turnDeadline = deadline.addingTimeInterval(LobbyPolicy.extraTime)
        theyAreHere(seat)
        publish()
        drive()
    }

    override func askForTime() { handle(.moreTime, seat: mySeat) }

    /// This phone is the referee: while it sleeps (a call, the app in the background) nobody can play, so that time belongs to
    /// nobody's turn. A little is added, because moves that were sent in the meantime still have to arrive.
    private func noticeSleep() {
        let now = Date(), slept = now.timeIntervalSince(awake)
        awake = now
        guard isOnline, slept > 5 else { return }
        if let w = claimWindow { claimWindow = (w.id, max(w.ends.addingTimeInterval(slept), now.addingTimeInterval(5))) }
        guard let deadline = state?.turnDeadline else { return }
        state!.turnDeadline = max(deadline.addingTimeInterval(slept), now.addingTimeInterval(10))
        publish()
    }

    // MARK: Bot ve zamanlayıcı döngüsü

    private func drive() {
        loop?.cancel()
        loop = Task { await step() }
    }

    private func sleep(_ seconds: Double) async -> Bool {
        do { try await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000)); return !Task.isCancelled }
        catch { return false }
    }

    /// Works out what happens next and waits for it. Every change of the game starts this again from the top.
    private func step() async {
        noticeSleep()
        guard let s = state else { return }
        switch s.phase {
        case .gameOver:
            quiet()
        case .handOver:
            quiet()
            guard isOnline else { return }
            if await sleep(20) { handle(.nextHand, seat: mySeat) }
        case .draw, .play:
            guard await thrownCardIsSettled(s) else { return }
            await turn(s)
        }
    }

    /// Nothing is being asked and nobody is in a hurry.
    private func quiet() {
        if claimOffer != nil { claimOffer = nil }
        if hurrying { hurrying = false }
    }

    /// Goes through everybody who may have the thrown card (see `ClaimDesk`). True when the player in turn can go on.
    private func thrownCardIsSettled(_ s: GameState) async -> Bool {
        let seat = s.current
        let computer = s.players[seat].isBot || s.players[seat].isAway
        if desk.sync(s), !isOnline, AppSettings.shared.askEveryCard { desk.ask(mySeat) }
        guard let id = ClaimDesk.throwID(s), let card = s.discard.last else {
            if claimOffer != nil { claimOffer = nil }
            return true
        }
        switch desk.step(s, timeIsUp: windowIsOver(s), inTurnPassed: heldDraw == seat) {
        case .give(let taker):
            claimOffer = nil
            let person = !s.players[taker].isBot
            // A computer's move needs a moment to be seen; a person gets the card at once.
            guard await sleep(person ? 0 : (heldDraw == nil ? pause(before: .claim) : 0.15)) else { return false }
            commit(.claim, seat: taker, auto: !person)
            return false
        case .ask(let people):
            hurrying = false
            if isOnline {
                let ends = openWindow(id)
                if !computer { _ = ensureDeadline() }                  // the clock of the person in turn runs on
                publishAsking(people)
                if people.contains(mySeat) { offer(card, id: id, from: s.lastDiscardBy, seconds: LobbyPolicy.claimWindow) } else { claimOffer = nil }
                guard await sleep(ends.timeIntervalSinceNow + 0.1) else { return false }
                noticeSleep()                                          // then there is some time left
                if windowIsOver(s) { claimOffer = nil; publishAsking(nil) }
                drive()
            } else {
                // Offline there is no clock. The card lands on the pile first, then the game waits for her answer.
                if claimOffer?.id != id {
                    guard await sleep(0.45 * AppSettings.shared.gameSpeed.animation) else { return false }
                    offer(card, id: id, from: s.lastDiscardBy, seconds: nil)
                }
            }
            return false
        case .nothing:
            if claimOffer != nil { claimOffer = nil }
            // Somebody said yes while the person in turn is still deciding: they get the card when the time is over.
            if isOnline, !computer, !desk.wanting.isEmpty, !windowIsOver(s) {
                let ends = openWindow(id)
                _ = ensureDeadline()
                guard await sleep(ends.timeIntervalSinceNow + 0.1) else { return false }
                drive()
                return false
            }
            return true
        }
    }

    private func offer(_ card: Card, id: Int, from: Int?, seconds: Double?) {
        guard claimOffer?.id != id else { return }
        claimOffer = ClaimOffer(card: card, from: from ?? 0, id: id, seconds: seconds)
    }

    /// The player in turn: a computer plays (after a pause, so its move can be followed); online a person has a clock.
    private func turn(_ s: GameState) async {
        let seat = s.current
        if s.players[seat].isBot || s.players[seat].isAway {
            let action = Bot.nextAction(state: s, seat: seat)
            guard await sleep(pause(before: action)) else { return }
            commit(action, seat: seat, auto: true)
            return
        }
        if seat == mySeat, hurrying { hurrying = false }
        if heldDraw == seat {
            heldDraw = nil
            commit(.drawDeck, seat: seat, auto: false)
            return
        }
        guard isOnline else { return }
        while case let left = ensureDeadline().timeIntervalSinceNow, left > 0 {
            guard await sleep(left) else { return }
            noticeSleep()                                              // then there is some time left
        }
        turnTimedOut(seat)
    }

    override func close() {
        closed = true
        loop?.cancel()
        heartbeat?.cancel()
        // The host leaving ends an online game for everybody: the others are told, instead of waiting for ever.
        if let service, let code, state?.phase != .gameOver {
            Task { await service.setStatus(code: code, "abandoned") }
        }
        service?.stopListening()
        if isOnline { TableMemory.phone.forget() } else { GameStore.shared.flush() }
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
    /// Until when she has only just sat down.
    private var arrival = Date().addingTimeInterval(15)
    /// A random table: shorter turns.
    private var quick = false
    /// She has left. What still arrives is not for this table any more.
    private var closed = false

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
                guard let self, !self.closed else { return }
                if let me = st.players.first(where: { $0.uid == uid }) {
                    self.mySeat = me.id
                    // The computer has played for her while the phone had closed the app: here she is again. (The first view can be an old one.)
                    if me.isAway, Date() < self.arrival { self.arrival = .distantPast; self.submit(.imBack) }
                }
                self.state = self.adopt(st)
                if self.gameIsOver { TableMemory.phone.forget() } else { TableMemory.phone.keep(code: code, uid: uid) }
                self.refreshOffer(st)
            }
        }
        service.listenRoom(code: code) { [weak self] room in
            Task { @MainActor in self?.roomChanged(room) }
        }
        watchdog = Task { [weak self] in
            while !Task.isCancelled {
                let before = Date()
                try? await Task.sleep(nanoseconds: 5_000_000_000)
                guard let self else { return }
                // This phone was asleep itself: the host was not silent, nobody was listening.
                if Date().timeIntervalSince(before) > 15 { self.lastBeatArrived = Date() }
                self.checkHost()
            }
        }
    }

    private var gameIsOver: Bool { state?.phase == .gameOver }

    // MARK: The thrown card

    private var answeredThrow: Int?
    private var offerTimer: Task<Void, Never>?

    /// The host says whom it is asking (`GameState.asking`); the question disappears when the time is over.
    private func refreshOffer(_ s: GameState) {
        guard let id = ClaimDesk.throwID(s), id != answeredThrow, s.asking?.contains(mySeat) == true, let card = s.discard.last else {
            offerTimer?.cancel()
            if claimOffer != nil { claimOffer = nil }
            return
        }
        guard claimOffer?.id != id else { return }
        claimOffer = ClaimOffer(card: card, from: s.lastDiscardBy ?? 0, id: id, seconds: LobbyPolicy.claimWindow)
        offerTimer?.cancel()
        offerTimer = Task { [weak self] in
            do { try await Task.sleep(nanoseconds: UInt64(LobbyPolicy.claimWindow * 1_000_000_000)) } catch { return }
            guard let self, self.claimOffer?.id == id else { return }
            self.claimOffer = nil
        }
    }

    override func answerClaim(take: Bool) {
        guard let offer = claimOffer else { return }
        answeredThrow = offer.id
        offerTimer?.cancel()
        claimOffer = nil
        if take { claimPending = offer.id }
        submit(take ? .claim : .passClaim)
    }

    private func roomChanged(_ room: Room?) {
        guard !closed, tableProblem != .hostLeft, !gameIsOver else { return }
        // The room is gone, or the host left while the game was still going: nothing more will happen.
        // ("finished" is the normal end of a game; the host's last move may arrive after the room changed.)
        guard let room, room.status != "abandoned" else {
            tableProblem = .hostLeft
            TableMemory.phone.forget()
            return
        }
        quick = room.quick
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
        guard let person = block(seat: seat) else { return }
        let svc = service, room = code, me = uid
        Task { await svc.report(code: room, reporterUid: me, reportedUid: person.uid, reportedName: person.name) }
    }

    override func submit(_ action: Action) { service.send(code: code, uid: uid, action: action) }
    override var fullTurn: TimeInterval { LobbyPolicy.turnLimit(quick: quick) }
    override func askForTime() { service.send(code: code, uid: uid, action: .moreTime) }
    override func undo() { banner = BannerMessage(key: "coach.noUndoOnline", tone: .info) }

    override func close() {
        closed = true
        watchdog?.cancel()
        offerTimer?.cancel()
        // Leaving a running game: the computer takes the seat so the others can finish.
        if tableProblem != .hostLeft, !gameIsOver { service.send(code: code, uid: uid, action: .leaveTable) }
        TableMemory.phone.forget()
        service.stopListening()
    }
}
