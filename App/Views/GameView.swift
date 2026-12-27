import SwiftUI
import UIKit
import AmerikanoCore

/// The game table (DESIGN.md §4.4). `GameView` only owns the session so "Yeniden Oyna" can swap it;
/// everything else lives in `GameScreen`.
struct GameView: View {
    @State private var current: GameSession
    let onExit: () -> Void

    init(session: GameSession, onExit: @escaping () -> Void) {
        _current = State(initialValue: session)
        self.onExit = onExit
    }

    var body: some View {
        GameScreen(session: current, onExit: onExit, onReplay: replayAction)
            .id(current.id)
            .whiteClock()
    }

    /// Offline games can start again with the same players and rules.
    private var replayAction: (() -> Void)? {
        guard !current.isOnline, let s = current.state else { return nil }
        return {
            let players = s.players.map {
                PlayerState(id: $0.id, name: $0.name, uid: $0.uid, isBot: $0.isBot, botLevel: $0.botLevel)
            }
            let seat = current.mySeat
            current.close()
            current = HostSession(state: GameState(players: players, config: s.config), mySeat: seat)
        }
    }
}

// MARK: - Supporting types

/// What opens over the table (GameSheets.swift, ScorePanel.swift).
private enum GameSheet {
    case scores, help, goal, table, report
    case layOff(PendingLayOff)
}

private struct TableMetrics {
    var handCardW: CGFloat
    var compactPlates: Bool
}

/// What can be done with this hand is worked out once per move, not on every redraw.
private final class Insight {
    private var key: [Int] = []
    /// A complete opening, when there is one.
    private(set) var opening: [[Int]]?
    /// After opening: new sets or runs that could go to the table now.
    private(set) var newGroups: [[Int]] = []
    /// Cards still missing to open (or to finish, in a hand that is played out in one go).
    private(set) var missing = 0
    /// A card that fits a group on the table; a joker only when nothing else does.
    private(set) var fitting: Int?

    func update(_ s: GameState, seat: Int, playing: Bool) {
        let me = s.players[seat]
        let now = [s.handIndex, s.eventSeq, s.current, playing ? 1 : 0] + me.hand.map { $0.id }
        guard now != key else { return }
        key = now
        opening = nil; newGroups = []; missing = 0; fitting = nil
        guard playing else { return }
        if me.opened {
            newGroups = Advisor.newGroupsNow(state: s, seat: seat)
            let fits = me.hand.filter { !Advisor.legalTargets(state: s, seat: seat, card: $0.id).isEmpty }
            fitting = (fits.first { !$0.isJoker } ?? fits.first)?.id
        } else {
            opening = Advisor.canOpenNow(state: s, seat: seat)
            if opening == nil { missing = Planner.missing(me.hand, contract: s.contract, config: s.config) }
        }
    }

    /// Something can go to the table right now.
    var canMeld: Bool { opening != nil || !newGroups.isEmpty || fitting != nil }
}

// MARK: - Screen

private struct GameScreen: View {
    @ObservedObject var session: GameSession
    @ObservedObject private var settings = AppSettings.shared
    @StateObject private var arrange = HandArrangeState()
    @StateObject private var board = FlightBoard()
    let onExit: () -> Void
    let onReplay: (() -> Void)?

    @State private var selectedID: Int?
    @State private var tray: Tray?
    @State private var trayHistory: [Tray] = []
    @State private var local: CoachMessage?
    @State private var hintIDs: Set<Int> = []
    @State private var dismissedBanner: BannerMessage?
    @State private var sheet: GameSheet?
    @State private var confirmExit = false
    @State private var showSort = false
    @State private var insight = Insight()
    /// The panel at the end of a hand waits until the last card has been seen on the pile.
    @State private var showResult = false
    @State private var trayNotice: String?
    @State private var showTutorial = false
    @State private var showRules = false
    @State private var turnDone = false
    /// The card she threw in her last turn.
    @State private var thrown: Int?

    /// The table is measured again when the letters change their size (`Theme.letters`).
    @Environment(\.dynamicTypeSize) private var typeSize

    private var mySeat: Int { session.mySeat }
    /// Two lines of `headline` and the three step chips.
    private var bannerHeight: CGFloat { pt(104 * Theme.letters).rounded() }
    private var pilesStageHeight: CGFloat { pt(190) }
    private var actionStageHeight: CGFloat { pt(76) }
    private var maxTableWidth: CGFloat { pt(720) }

    // MARK: Body

    var body: some View {
        GeometryReader { geo in
            ZStack {
                FeltBackground()
                if let s = session.state, s.players.indices.contains(mySeat) {
                    // The table is laid out on a virtual canvas and shrunk to fit short phones (see `tableScale`).
                    let _ = typeSize
                    let scale = tableScale(for: geo.size)
                    let canvas = CGSize(width: geo.size.width / scale, height: geo.size.height / scale)
                    let over = (s.phase == .handOver || s.phase == .gameOver) && showResult
                    content(s, size: canvas, button: buttonHeight(scale))
                        .environment(\.fingerHeight, Theme.M.finger / scale)
                        .frame(width: canvas.width, height: canvas.height, alignment: .top)
                        .scaleEffect(scale, anchor: .top)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                        .notRead(when: over)
                    if over {
                        ResultView(state: s, mySeat: mySeat, isHost: session.isHost,
                                   onNext: { session.submit(.nextHand) },
                                   onScoreboard: { show(.scores) },
                                   onHome: { session.close(); onExit() },
                                   onReplay: onReplay,
                                   onExtraHand: session.canPlayExtraHand ? { session.playExtraHand() } : nil)
                            .settling()
                            .transition(.opacity)
                    }
                } else {
                    VStack(spacing: Theme.M.m) {
                        ProgressView().tint(.white).scaleEffect(1.6)
                        Text(L("common.loading")).font(Theme.body).foregroundStyle(Theme.onFelt)
                        if session.tableProblem == .hostSilent {
                            Text(L("online.hostSilent")).font(Theme.bodyStrong).foregroundStyle(Theme.onFelt)
                                .multilineTextAlignment(.center).padding(.horizontal, Theme.M.l)
                        }
                        // If the game never arrives (the host left, or the connection dropped) there must be a way out.
                        Button { session.close(); onExit() } label: { Text(L("game.exit")) }
                            .buttonStyle(OnFeltButtonStyle())
                            .frame(maxWidth: pt(280))
                            .padding(.top, Theme.M.xl)
                    }
                }
            }
        }
        .covered(sheet != nil) {
            if let sheet, let s = session.state, s.players.indices.contains(mySeat) { panel(sheet, s).environment(\.hurry, hurry) }
        }
        .onNewValue(of: session.claimOffer?.id) { id in if id != nil { Feedback.offer() } }
        .onNewValue(of: arrange.order) { session.updateHandOrder($0); touched() }
        // A message she has tapped away may come again later ("30 seconds left" in her next turn).
        .onNewValue(of: session.banner) { if $0 == nil { dismissedBanner = nil } }
        .onAppear {
            // An online table stops for everybody when a phone goes to sleep, so the screen stays on.
            if session.isOnline { KeepAwake.hold("game") }
            if let s = session.state, s.players.indices.contains(mySeat) {
                if !session.handOrder.isEmpty { arrange.restore(order: session.handOrder) }
                arrange.sync(hand: s.players[mySeat].hand)
                board.begin(hand: s.handIndex, seq: s.moves?.last?.seq ?? 0)
                showResult = s.phase == .handOver || s.phase == .gameOver
                thrown = lastThrown(s)?.id
                #if DEBUG
                if ScreenshotMode.fillsTray {
                    openTray(prefill: nil)
                    for id in (insight.opening ?? []).flatMap({ $0 }).prefix(4) { tapCard(id, s) }
                } else if ScreenshotMode.opensTray {
                    openTray(prefill: insight.opening ?? insight.newGroups)
                } else if ScreenshotMode.screen == .leave {
                    confirmExit = true
                } else if let panel = photographed(s) {
                    show(panel)
                } else if ScreenshotMode.screen == .hint {
                    after(1) { showHint() }
                } else if ScreenshotMode.screen == .marked, let card = ScreenshotMode.fitting(in: s) {
                    after(1) { tapCard(card, s) }
                } else if let move = ScreenshotMode.flight(me: s.players[mySeat], opening: insight.opening) {
                    after(1.5) { session.submit(move) }
                }
                after(1) { ScreenshotMode.letTimePass(session) }
                #endif
            }
        }
        .onDisappear { KeepAwake.release("game") }
        .question(L("game.exitTitle"), exitMessage, isPresented: $confirmExit) {
            Button(L("game.exitStay")) { confirmExit = false }.buttonStyle(SecondaryButtonStyle())
            Button(L("game.exit")) { session.close(); onExit() }
                .buttonStyle(PrimaryButtonStyle(tint: session.isOnline ? Theme.danger : Theme.primary))
        }
        .question(L("hand.sort"), isPresented: $showSort) {
            Button(L("hand.sortByRank")) { showSort = false; sort(byRank: true) }.buttonStyle(SecondaryButtonStyle())
            Button(L("hand.sortBySuit")) { showSort = false; sort(byRank: false) }.buttonStyle(SecondaryButtonStyle())
            Button(L("common.cancel")) { showSort = false }.buttonStyle(QuietButtonStyle())
        }
        // The host left (or closed) the table while the game was running: nothing more will happen, say so and go home.
        .message(L("online.hostLeftTitle"), L("online.hostLeftBody"),
                 isPresented: Binding(get: { session.tableProblem == .hostLeft }, set: { if !$0 { session.close(); onExit() } }))
        .fullScreenCover(isPresented: $showRules) {
            RulesView(onBack: { showRules = false }).environmentObject(AppSettings.shared).preferredColorScheme(.light)
        }
        // The tutorial runs on its own scripted state; the live session is never touched.
        .fullScreenCover(isPresented: $showTutorial) {
            TutorialView { _ in showTutorial = false }
                .environmentObject(AppSettings.shared)
        }
    }

    /// What leaving does depends on the game: offline it is saved; online a computer takes the seat, and when the
    /// host leaves the game ends for everybody.
    private var exitMessage: String {
        guard session.isOnline else { return L("game.exitBody") }
        return session.isHost ? L("game.exitBodyHost") : L("game.exitBodyGuest")
    }

    // MARK: Fitting the table to the screen

    /// The stack of top bar, opponents, table, coach banner, piles, buttons and hand needs about 840 pt even after the
    /// space cascade has squeezed everything (compact opponents, 85 % hand cards, short groups on the table), and
    /// DESIGN.md §4.4 says the table must never scroll. Phones shorter than a Pro Max (most iPhones) do not have that
    /// much room, so the hand was cut off at the bottom.
    ///
    /// The table is therefore laid out on a virtual canvas `1/scale` times larger than the screen and shrunk to fit.
    /// The scale depends only on the screen, the card-size setting and the text size, never on the game state, so
    /// nothing jumps while she plays. Big phones and iPads get 1.0 and look exactly as designed.
    private func tableScale(for size: CGSize) -> CGFloat {
        guard size.width > 0, size.height > 0 else { return 1 }
        var scale: CGFloat = 1
        while scale > 0.56 {
            if worstCaseHeight(width: size.width / scale, button: buttonHeight(scale)) <= size.height / scale { return scale }
            scale -= 0.04
        }
        return 0.56
    }

    /// The tallest stack the cascade can still squeeze: compact plates, 85 % hand cards, two lines of short groups,
    /// the full-size piles stage and up to 15 cards in hand.
    private func worstCaseHeight(width w: CGFloat, button: CGFloat) -> CGFloat {
        let cw = max(240, min(w, maxTableWidth) - 2 * Theme.M.gutter)
        let hand = HandView.estimatedHeight(cards: 15, containerWidth: cw,
                                            cardW: (settings.cardScale.handWidth * 0.85).rounded())
        let top = button + goalHeight + PlayerPlate.height(compact: true) + pt(64)      // … and two lines of short groups
        let toolbar = HandToolbar.height(twoRows: isNarrow(w), button: button)
        let gaps: CGFloat = 6 * Theme.M.s + Theme.M.s      // seven sections, plus the bottom padding
        return top + bannerHeight + pilesStageHeight + toolbar + hand + gaps
    }

    /// "Leave", "Help" and the four tools above the hand.
    private func buttonHeight(_ scale: CGFloat) -> CGFloat { max(Theme.M.buttonQuiet, (Theme.M.finger / scale).rounded(.up)) }
    /// "This hand: …" and, online, the code of the table.
    private var goalHeight: CGFloat { pt(28 * Theme.letters) }
    private var codeHeight: CGFloat { pt(22 * Theme.letters) }
    private func isNarrow(_ width: CGFloat) -> Bool { width < pt(420 * Theme.letters) }

    // MARK: Content

    @ViewBuilder
    private func content(_ s: GameState, size: CGSize, button: CGFloat) -> some View {
        let me = s.players[mySeat]
        let myTurn = s.current == mySeat && (s.phase == .draw || s.phase == .play)
        let playing = myTurn && s.phase == .play
        let _ = insight.update(s, seat: mySeat, playing: playing)
        let selectedCard = me.hand.first { $0.id == selectedID }
        let targets = targetsFor(s, card: selectedCard, allowed: playing && s.canLayOff(seat: mySeat))
        let targetIDs = Set(targets.map { $0.meld })
        let stageH: CGFloat = playing ? actionStageHeight : pilesStageHeight
        let trayOpen = tray != nil
        let narrow = isNarrow(size.width)
        let room = me.hand.count + (playing ? 0 : 1)          // during a turn she holds one card more
        let m = metrics(s, me: me, room: room, size: size, narrow: narrow, button: button)
        let wide = size.width >= pt(600)
        // Clamped: a zero width from the first layout pass must never produce a negative frame.
        let handWidth = max(240, min(size.width, maxTableWidth) - 2 * Theme.M.gutter)
        let coach = coachState(s, me: me, myTurn: myTurn, playing: playing, selected: selectedCard, targets: targets)
        // Moves whose cards are still travelling (see TableMotion).
        let moving = board.pending(s, still: reduceMotion || session.hurrying)
        let flights = moving.compactMap { FlightBoard.flight($0, state: s, mySeat: mySeat) }
        let toHand = Set(flights.compactMap { f -> Int? in if case .card(let id) = f.to { return id } else { return nil } })
        let toTable = FlightBoard.hiddenOnTable(moving, state: s)

        VStack(spacing: Theme.M.s) {
            // The tray covers the banner. When her time runs out, the clock speaks in the place of the top bar.
            if trayOpen, let clock {
                CoachBanner(text: clock.text, myTurn: true, tone: clock.tone, step: nil, actionable: clock.action != nil, onTap: clock.action)
                    .frame(height: button + goalHeight + codeHeight)
                    .onAppear { UIAccessibility.post(notification: .announcement, argument: clock.text) }
            } else {
                topBar(s, button: button)
            }
            if trayOpen {
                OpeningTrayView(hand: me.hand, rules: TrayRules(state: s, opened: me.opened), tray: trayBinding,
                                width: handWidth, cardW: settings.cardScale.trayWidth,
                                notice: trayNotice,
                                onHelp: { helpFillTray(me) },
                                onOpen: { groups, discard in commitTray(groups, discard, me: me) },
                                onNotReady: { reason in trayNotice = reason; touched(); Feedback.tap() },
                                onClose: closeTray)
                    .frame(maxHeight: .infinity)
            } else {
                plates(s, compact: m.compactPlates, width: min(size.width, maxTableWidth) - 2 * Theme.M.gutter)
                tableSection(s, targetIDs: targetIDs, flying: toTable)
                    .spot(.table)
                CoachBanner(text: coach.text, myTurn: myTurn, tone: coach.tone, step: stepIndex(s, myTurn: myTurn, targets: !targets.isEmpty),
                            hint: coach.hint, actionable: coach.action != nil, onTap: coach.action)
                    .frame(height: bannerHeight)
                stage(s, me: me, myTurn: myTurn, playing: playing, selected: selectedCard,
                      discardInFlight: moving.contains { $0.kind == .discard })
                    .frame(height: stageH)
            }
            HandToolbar(hasSelection: selectedID != nil && !trayOpen, wide: wide, twoRows: narrow, button: button,
                        onSort: { showSort = true; touched() },
                        onAuto: { autoArrange(s, me: me) },
                        onLeft: { nudge(-1, me: me) },
                        onRight: { nudge(1, me: me) },
                        onUndo: { undo(s) },
                        onHint: { showHint() })
            HandView(hand: me.hand, arrange: arrange, room: room, containerWidth: handWidth, cardW: m.handCardW,
                     selectedID: trayOpen ? nil : selectedID,
                     trayIDs: tray?.cards ?? [],
                     hintIDs: hintIDs,
                     flyingIDs: toHand,
                     onTap: { tapCard($0, s) })
                .spot(.hand)
        }
        .padding(.horizontal, Theme.M.gutter)
        .padding(.bottom, Theme.M.s)
        .frame(maxWidth: maxTableWidth)
        .frame(maxWidth: .infinity)
        .flights(flights, board: board, duration: FlightBoard.duration(settings.gameSpeed))
        .onNewValue(of: s.handIndex) { _ in
            arrange.reset(hand: s.players[mySeat].hand)
            board.begin(hand: s.handIndex, seq: s.moves?.last?.seq ?? 0)
            selectedID = nil; tray = nil; trayHistory = []; local = nil; hintIDs = []; showResult = false; turnDone = false
        }
        .onNewValue(of: me.hand.map { $0.id }) { ids in
            arrange.sync(hand: s.players[mySeat].hand)
            if let sel = selectedID, !ids.contains(sel) { selectedID = nil }
            tray?.keepOnly(s.players[mySeat].hand)
        }
        .onNewValue(of: myTurn) { now in
            guard now else { return }
            turnDone = false
            thrown = nil
            if s.phase == .draw { after(cardTime) { Feedback.yourTurn() } }
        }
        // Her turn is over (she played, or the clock did it for her online): nothing stays selected or on the tray.
        .onNewValue(of: s.current) { now in
            guard now != mySeat else { return }
            selectedID = nil; tray = nil; trayHistory = []
            if case .layOff? = sheet { sheet = nil }
        }
        .onNewValue(of: s.moves?.last?.seq ?? 0) { _ in movesChanged(s) }
        .onNewValue(of: s.phase) { phase in
            guard phase == .handOver || phase == .gameOver else { showResult = false; return }
            selectedID = nil; tray = nil; trayHistory = []
            after(session.hurrying ? 0.4 : cardTime + 0.8) {
                guard let now = session.state, now.phase == .handOver || now.phase == .gameOver else { return }
                withAnimation(Theme.anim(0.25)) { showResult = true }
                let winner = now.phase == .gameOver ? now.standings.first?.id : now.lastResult?.winnerSeat
                if winner == mySeat { Feedback.won() }
            }
        }
    }

    // MARK: Motion and sound

    /// How long a card is on its way (0 when nothing moves).
    private var cardTime: Double { reduceMotion ? 0 : FlightBoard.duration(settings.gameSpeed) }

    private func after(_ seconds: Double, _ work: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: work)
    }

    /// Something was played. The cards fly by themselves; here only the sounds, and the cases without flights.
    private func movesChanged(_ s: GameState) {
        let moves = s.moves ?? []
        let last = moves.last?.seq ?? 0
        // What was said about the position before this move is no longer true.
        local = nil
        hintIDs = []
        guard board.hand == s.handIndex, let landed = board.landed, last > landed else {
            board.begin(hand: s.handIndex, seq: last)          // undo, or a new hand
            return
        }
        if session.hurrying || reduceMotion || board.pending(s, still: false).isEmpty { board.skip(to: last) }
        // Whatever becomes of its flight, a card is in its place after this time.
        after(cardTime + 0.5) {
            if let now = session.state, now.handIndex == s.handIndex, now.moves?.last?.seq ?? 0 >= last { board.land(last) }
        }
        guard !session.hurrying, let move = moves.last else { return }
        let (sound, late) = FlightBoard.sound(move)
        after(late ? cardTime * 0.85 : 0) { sound.play() }
    }

    private func targetsFor(_ s: GameState, card: Card?, allowed: Bool) -> [(meld: Int, options: [LayOffOption])] {
        guard allowed, let card else { return [] }
        return Advisor.legalTargets(state: s, seat: mySeat, card: card.id)
    }

    // MARK: Vertical space cascade (DESIGN.md §4.4)

    /// Her cards and the players' plates keep one size while she draws, plays and opens: they are worked out for the
    /// draw, the moment that needs the most room. Only the table in between grows and shrinks, so nothing she looks at or
    /// touches moves during a turn.
    private func metrics(_ s: GameState, me: PlayerState, room: Int, size: CGSize, narrow: Bool, button: CGFloat) -> TableMetrics {
        let cw = max(240, min(size.width, maxTableWidth) - 2 * Theme.M.gutter)
        let base = settings.cardScale.handWidth
        let top: CGFloat = button + goalHeight + (session.roomCode != nil ? codeHeight : 0)
        let toolbar: CGFloat = HandToolbar.height(twoRows: narrow, button: button)
        /// What is left for the table while she draws, with plates of full height.
        func remaining(_ factor: CGFloat) -> CGFloat {
            let hand = HandView.totalHeight(hand: me.hand, room: room, arrange: arrange, containerWidth: cw, cardW: (base * factor).rounded())
            let fixed: CGFloat = top + PlayerPlate.height(compact: false) + bannerHeight + pilesStageHeight + toolbar + hand
            return size.height - Theme.M.s - 6 * Theme.M.s - fixed
        }
        // With groups on the table her cards and the plates give up some of their room for two rows of small cards.
        let need: CGFloat = pt(s.melds.isEmpty ? 90 : 170)
        let factor = [1, 0.95, 0.9].first { remaining($0) >= need } ?? 0.85
        return TableMetrics(handCardW: (base * factor).rounded(), compactPlates: remaining(factor) < need)
    }

    // MARK: Top bar

    private func topBar(_ s: GameState, button: CGFloat) -> some View {
        let exit = L("game.exit"), help = "?\u{00A0}" + L("game.help")          // the question mark stays with its word
        return VStack(spacing: 0) {
            HStack(spacing: Theme.M.s) {
                Button(exit) { confirmExit = true; touched() }
                    .buttonStyle(QuietButtonStyle())
                    .frame(width: Theme.buttonWidth(exit, least: pt(96)))
                Spacer(minLength: 0)
                Text(L("game.handOf", s.handIndex + 1, s.handCount))
                    .font(Theme.bodyStrong).foregroundStyle(Theme.onFelt)
                    .lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                Button(help) { show(.help) }
                    .buttonStyle(QuietButtonStyle())
                    .frame(width: Theme.buttonWidth(help, least: pt(132)))
            }
            .frame(height: button)
            Text(L("game.goal", L10n.contractPhrase(s.contract)))
                .font(Theme.bodyStrong).foregroundStyle(Theme.onFelt)
                .lineLimit(1).minimumScaleFactor(0.75)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: goalHeight)
                .accessibilityAddTraits(.isHeader)
            if let code = session.roomCode {
                Text(code).font(Theme.label).foregroundStyle(Theme.onFelt)
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: codeHeight)
            }
        }
    }

    // MARK: The other players

    /// In turn order from her left, so the ring moves the way the game does.
    private func plates(_ s: GameState, compact: Bool, width: CGFloat) -> some View {
        let n = s.players.count
        let order = (1..<max(n, 2)).map { (mySeat + $0) % n }.filter { $0 != mySeat }
        let plate = (width - pt(6) * CGFloat(order.count - 1)) / CGFloat(max(order.count, 1))
        let stacked = PlayerPlate.namesNeedALine(order.map { s.players[$0].name }, plate: plate)
        return HStack(spacing: pt(6)) {
            ForEach(order, id: \.self) { i in
                PlayerPlate(player: s.players[i],
                            active: s.current == i && (s.phase == .draw || s.phase == .play),
                            last: s.lastMove(of: i), compact: compact, stacked: stacked)
            }
        }
    }

    // MARK: Table

    /// All groups are in sight at all times: with whole cards and their names as long as there is room for that, then as small cards,
    /// and where even these would be hard to read (a crowded table while the others play) in short.
    private func tableSection(_ s: GameState, targetIDs: Set<Int>, flying: Set<Int>) -> some View {
        let owners = s.players.map { p in s.melds.filter { $0.owner == p.id } }.filter { !$0.isEmpty }
        return GeometryReader { geo in
            let w = geo.size.width / Theme.unit, h = geo.size.height / Theme.unit
            if owners.isEmpty {
                emptyTable(s, low: h < 90)
            } else if SmallLayout.wholeHeight(owners, card: settings.cardScale.meldWidth / Theme.unit, width: w, line: 22 * Theme.letters) <= h {
                meldsList(s, targetIDs: targetIDs, width: geo.size.width, flying: flying, onTap: { tapMeld($0, s) })
                    .padding(Theme.M.s)
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                    .background(tableShape.fill(Theme.feltDeep.opacity(0.55)))
            } else {
                allInSight(s, owners.flatMap { $0 }, targetIDs: targetIDs, flying: flying, width: w, height: h)
            }
        }
    }

    private var tableShape: RoundedRectangle { RoundedRectangle(cornerRadius: Theme.M.radiusPanel, style: .continuous) }

    @ViewBuilder
    private func emptyTable(_ s: GameState, low: Bool) -> some View {
        if low {
            Text(L("table.empty")).font(Theme.bodyStrong).foregroundStyle(Theme.onFelt)
                .lineLimit(2).minimumScaleFactor(0.75)
                .padding(.horizontal, Theme.M.m)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                .background(tableShape.fill(Theme.feltDeep))
        } else {
            GoalPicture(contract: s.contract)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(tableShape.fill(Theme.feltDeep.opacity(0.55)))
        }
    }

    /// A tap shows the groups large, with the names of their owners. Only on a small card group that takes her card it adds the card.
    private func allInSight(_ s: GameState, _ melds: [Meld], targetIDs: Set<Int>, flying: Set<Int>, width: CGFloat, height: CGFloat) -> some View {
        let air: CGFloat = height < 120 ? 4 : 12
        let cards = SmallLayout.arrange(melds, width: width - 42, height: height - 2 * air)
        let marksTable = cards == nil && !targetIDs.isEmpty
        return ZStack(alignment: .leading) {
            Button { show(.table) } label: {
                Image(systemName: "chevron.right").font(.system(size: pt(20), weight: .bold)).foregroundStyle(Theme.onFelt)
                    .padding(.trailing, pt(8))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .background(tableShape.fill(Theme.feltDeep))
                    .overlay(tableShape.strokeBorder(marksTable ? Theme.accent : Color.clear, lineWidth: pt(3)))
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(marksTable ? L("coach.pickTarget") : L("table.summary", melds.count))
            if let cards {
                SmallCards(shown: cards, targetIDs: targetIDs, flyingIDs: flying, onTap: { tapMeld($0, s) })
                    .padding(.leading, pt(10))
            } else {
                MiniGroups(melds: melds, targetIDs: targetIDs, flyingIDs: flying)
                    .padding(EdgeInsets(top: pt(4), leading: pt(8), bottom: pt(4), trailing: pt(30)))
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    /// The first group with a plus, in the order they are shown.
    private func firstTarget(_ ids: Set<Int>, _ s: GameState) -> Int? {
        s.players.flatMap { p in s.melds.filter { $0.owner == p.id } }.first { ids.contains($0.id) }?.id
    }

    @ViewBuilder
    private func meldsList(_ s: GameState, targetIDs: Set<Int>, width: CGFloat, flying: Set<Int> = [],
                           onTap: @escaping (Meld) -> Void) -> some View {
        VStack(alignment: .leading, spacing: pt(8)) {
            if s.melds.isEmpty {
                Text(L("table.empty")).font(Theme.body).foregroundStyle(Theme.onFelt)
            }
            ForEach(s.players) { p in
                let ms = s.melds.filter { $0.owner == p.id }
                if !ms.isEmpty {
                    Text(p.id == mySeat ? L("table.mine") : L("table.ofPlayer", L10n.possessive(p.name)))
                        .font(Theme.label).foregroundStyle(Theme.onFelt)
                    FlowLayout(spacing: pt(8)) {
                        ForEach(ms) { m in
                            MeldView(m, width: settings.cardScale.meldWidth, highlighted: targetIDs.contains(m.id),
                                     maxWidth: width - pt(16), flyingIDs: flying)
                                .spot(.meld(m.id))
                                .contentShape(Rectangle())
                                .onTapGesture { onTap(m) }
                                .id(TableSpot.meld(m.id))         // for rolling; not just the number, players and cards have numbers too
                        }
                    }
                }
            }
        }
    }

    // MARK: Coach banner

    private struct CoachState {
        var text: String
        var tone: CoachMessage.Tone
        var action: (() -> Void)?
        /// A small second line: what a tap does ("dokunun: beklemeden geçin"), or how often she may still take a card.
        var hint: String?
        init(_ msg: CoachMessage, hint: String? = nil, action: (() -> Void)? = nil) {
            self.text = msg.text; self.tone = msg.tone; self.hint = hint; self.action = action
        }
        init(text: String, tone: CoachMessage.Tone, action: (() -> Void)? = nil) {
            self.text = text; self.tone = tone; self.action = action
        }
    }

    /// Which of the three steps comes next. "Open" only when there is something to open or to add.
    private func stepIndex(_ s: GameState, myTurn: Bool, targets: Bool) -> Int? {
        guard myTurn else { return nil }
        if s.phase == .draw { return 0 }
        if lastCard(s) != nil { return 2 }
        return (selectedID == nil ? insight.canMeld : targets) ? 1 : 2
    }

    private func coachState(_ s: GameState, me: PlayerState, myTurn: Bool, playing: Bool,
                            selected: Card?, targets: [(meld: Int, options: [LayOffOption])]) -> CoachState {
        // 0. the table itself has a problem (online), or the computer has been playing for her
        if session.tableProblem == .hostSilent {
            return CoachState(text: L("online.hostSilent"), tone: .warning, action: nil)
        }
        if me.isAway {
            return CoachState(text: L("online.awayBack"), tone: .warning, action: { session.submit(.imBack) })
        }
        // 1. a question that waits for her answer
        if let o = session.claimOffer {
            let who = s.players.indices.contains(o.from) ? s.players[o.from].name : ""
            return CoachState(CoachMessage(key: "coach.claimAsk", args: [who, o.card.label], tone: .ready),
                              hint: L("game.claimLeft", max(0, s.config.outOfTurnPickLimit - me.claimsUsed)))
        }
        // 2. a message she just caused (hint, undo result, gentle refusal)
        if let local { return CoachState(local, action: nil) }
        // 3. the session's persistent banner (joker taken, turn clock, undo result)
        if let b = session.banner, b != dismissedBanner {
            if let clock { return clock }
            let tone: CoachMessage.Tone = b.tone == .ready ? .ready : (b.tone == .warning ? .warning : .info)
            return CoachState(CoachMessage(key: b.key, args: b.args, tone: tone), action: nil)
        }
        // 4. derived from the state of the game
        guard s.phase == .draw || s.phase == .play else { return CoachState(CoachMessage(key: "coach.arrange"), action: nil) }
        if !myTurn {
            if session.claimPending != nil { return CoachState(CoachMessage(key: "coach.claimPending"), action: nil) }
            if let name = session.whoLeft.first { return CoachState(CoachMessage(key: "online.someoneLeft", args: [name]), action: nil) }
            // Online her time was up and the computer has thrown a card for her. She may not have seen it.
            if session.isOnline, let card = lastThrown(s), card.id != thrown {
                return CoachState(CoachMessage(key: "online.timeUp", args: [card.label], tone: .warning), action: nil)
            }
            let key = turnDone ? "coach.turnDone" : "coach.otherTurn"
            let hurry = session.canHurry
            return CoachState(CoachMessage(key: key, args: [s.players[s.current].name]),
                              hint: hurry ? L("coach.hurry") : nil, action: hurry ? { session.hurry() } : nil)
        }
        if s.phase == .draw { return CoachState(CoachMessage(key: s.cardsToDraw == 0 ? "coach.deckOver" : "coach.yourTurnDraw"), action: nil) }
        if let last = lastCard(s) {
            return CoachState(CoachMessage(key: "coach.lastCard", tone: .ready),
                              action: selected == nil ? { clearMessages(); Feedback.tap(); selectedID = last } : nil)
        }
        if let c = selected {
            if !targets.isEmpty { return CoachState(CoachMessage(key: "coach.pickTarget", tone: .ready), action: nil) }
            // A joker she has just swapped off the table cannot be played this turn — say so, never stay silent.
            if c.isJoker && me.frozenJokers.contains(c.id) {
                return CoachState(CoachMessage(key: "coach.jokerFrozen", tone: .warning), action: nil)
            }
            if c.isJoker { return CoachState(CoachMessage(key: "coach.jokerWarning", tone: .warning), action: nil) }
            return CoachState(CoachMessage(key: "coach.discardConfirm", args: [c.label]), action: nil)
        }
        if !me.opened {
            if !s.canOpenNow(seat: mySeat) { return CoachState(CoachMessage(key: "coach.cannotOpenYet"), action: nil) }
            if let groups = insight.opening {
                return CoachState(CoachMessage(key: "coach.openReady", tone: .ready), action: { openTray(prefill: groups) })
            }
            return CoachState(distance(s), action: nil)
        }
        if !s.canLayOff(seat: mySeat) { return CoachState(CoachMessage(key: "coach.layOffWait"), action: nil) }
        if !insight.newGroups.isEmpty {
            let groups = insight.newGroups
            return CoachState(CoachMessage(key: "coach.newGroupReady", tone: .ready), action: { openTray(prefill: groups) })
        }
        if let card = insight.fitting {
            return CoachState(CoachMessage(key: "coach.layOffAvailable", tone: .ready), action: { clearMessages(); Feedback.tap(); selectedID = card })
        }
        return CoachState(CoachMessage(key: "coach.discardPrompt"), action: nil)
    }

    /// The clock of her turn, when she has done nothing for a while (online). Whatever she touches then gives her more time.
    private var clock: CoachState? {
        guard let b = session.banner, b.isClock else { return nil }
        let text = CoachMessage(key: b.key, args: b.args).text
        return b.key == BannerMessage.timeLeft ? CoachState(text: text + " — " + L("online.moreTime"), tone: .warning, action: { clearMessages() })
            : CoachState(text: text, tone: .warning)
    }

    /// The same on a page that covers the banner: back to the table. Where it needs two lines, it breaks at the dash.
    private var hurry: Hurry? {
        guard let b = session.banner, b.isClock else { return nil }
        let back = L("home.backToTable").replacingOccurrences(of: " ", with: "\u{00A0}")
        return Hurry(text: CoachMessage(key: BannerMessage.timeLeft, args: b.args).text + " — " + back) { show(nil) }
    }

    /// She only has to throw this card to win the hand. Also when it is a joker: then the points of the others even count twice.
    private func lastCard(_ s: GameState) -> Int? {
        let hand = s.players[mySeat].hand
        return s.current == mySeat && s.phase == .play && hand.count == 1 ? hand[0].id : nil
    }

    /// How far she is from opening, in cards: the one number everybody at the table is thinking about.
    private func distance(_ s: GameState) -> CoachMessage {
        if s.contract.goOutFromHand { return CoachMessage(key: "coach.missingToFinish", args: ["\(insight.missing)"]) }
        guard insight.missing == 1 else { return CoachMessage(key: "coach.missingToOpen", args: ["\(insight.missing)"]) }
        let open = Advisor.contractProgress(state: s, seat: mySeat).filter { !$0.satisfied }
        if open.count == 1, open[0].size - open[0].have == 1 {
            return CoachMessage(key: "coach.openMissingOne", args: [L10n.groupName(kind: open[0].kind, size: open[0].size)])
        }
        return CoachMessage(key: "coach.missingOneToOpen")
    }

    // MARK: Stage (the only place with actionable controls)

    @ViewBuilder
    private func stage(_ s: GameState, me: PlayerState, myTurn: Bool, playing: Bool, selected: Card?,
                       discardInFlight: Bool) -> some View {
        if playing {
            actionStage(s, me: me, selected: selected)
        } else {
            pilesStage(s, canDraw: s.phase == .draw && myTurn, me: me, discardInFlight: discardInFlight)
        }
    }

    @ViewBuilder
    private func actionStage(_ s: GameState, me: PlayerState, selected: Card?) -> some View {
        if let c = selected {
            HStack(spacing: Theme.M.s) {
                Button(L("game.discardCard", c.label)) { discard(c) }
                    .buttonStyle(PrimaryButtonStyle())
                Button(L("game.deselect")) { clearMessages(); selectedID = nil }
                    .buttonStyle(QuietButtonStyle()).frame(width: Theme.buttonWidth(L("game.deselect"), least: pt(118)))
            }
        } else if let groups = insight.opening ?? (insight.newGroups.isEmpty ? nil : insight.newGroups) {
            HStack(spacing: Theme.M.s) {
                Button(me.opened ? L("game.showNewGroup") : L("game.showOpening")) { openTray(prefill: groups) }
                    .buttonStyle(ReadyButtonStyle())
                Button(L("game.arrangeMyself")) { openTray(prefill: nil) }
                    .buttonStyle(QuietButtonStyle()).frame(width: Theme.buttonWidth(L("game.arrangeMyself"), least: pt(138)))
            }
        } else {
            PileStrip(deckCount: s.cardsToDraw, top: s.discard.last, detail: pileDetail(s))
        }
    }

    /// The deck on the left, the thrown cards on the right; always the same two places. When she is asked about the
    /// thrown card, the answers take the deck's place.
    private func pilesStage(_ s: GameState, canDraw: Bool, me: PlayerState, discardInFlight: Bool) -> some View {
        // A card that is still flying to the pile is not on it yet. The words name it already: it is the one she would get.
        let top = discardInFlight ? s.discard.dropLast().last : s.discard.last
        let offer = session.claimOffer
        let quiet = !canDraw && offer == nil && session.canAskAboutThrownCard
        let left = s.cardsToDraw, over = canDraw && left == 0          // nothing to draw: the hand ends when she taps the deck
        return HStack(spacing: Theme.M.s) {
            if offer != nil {
                ClaimQuestion(extraCard: s.config.outOfTurnPickExtraCard,
                              onTake: { answer(take: true) }, onPass: { answer(take: false) })
            } else {
                PileTile(card: left == 0 ? nil : .hidden, faceDown: true,
                         title: over ? L("game.endHand") : canDraw ? L("game.drawDeck") : L("game.deck"),
                         detail: over ? L("game.deckOver") : L("game.drawDeckCount", left),
                         enabled: canDraw, spot: .deck) { drawAction(.drawDeck) }
            }
            PileTile(card: top, title: pileTitle(s, canDraw: canDraw), detail: pileDetail(s),
                     enabled: (canDraw && !s.discard.isEmpty) || offer != nil, quietAction: quiet,
                     ring: offer.flatMap { o in o.seconds.map { (o.started, $0) } }, spot: .discard) {
                if canDraw { drawAction(.drawDiscard) } else if quiet { session.askAboutThrownCard() }
            }
        }
    }

    private func pileTitle(_ s: GameState, canDraw: Bool) -> String {
        guard let next = s.discard.last else { return L("game.pileEmpty") }
        return canDraw ? L("game.drawDiscard", next.label) : L("game.pile")
    }

    /// Who threw the card on top.
    private func pileDetail(_ s: GameState) -> String {
        guard let who = s.topThrownBy, s.players.indices.contains(who) else { return " " }
        return who == mySeat ? L("game.thrownByYou") : L("game.thrownBy", s.players[who].name)
    }

    private func answer(take: Bool) {
        clearMessages()
        Feedback.move()
        session.answerClaim(take: take)
    }

    // MARK: Panels

    @ViewBuilder
    private func panel(_ sh: GameSheet, _ s: GameState) -> some View {
        let close = { show(nil) }
        switch sh {
        case .help: helpPanel
        case .goal: GoalPanel(state: s, mySeat: mySeat, onClose: close)
        case .scores: ScorePanel(state: s, mySeat: mySeat, onClose: close)
        case .table: tablePanel(s)
        case .report:
            ReportFlow(players: s.players.filter { $0.id != mySeat && !$0.isBot && $0.uid != nil },
                       onReport: { session.report(seat: $0.id) }, onClose: close)
        case .layOff(let p):
            LayOffPanel(pending: p,
                        onPick: { show(nil); performLayOff(card: p.card, meld: p.meld, option: $0) },
                        onClose: close)
        }
    }

    private var helpPanel: some View {
        SheetPanel(L("game.help"), onClose: { show(nil) }) {
            Button(L("game.helpThisHand")) { show(.goal) }.buttonStyle(SecondaryButtonStyle())
            Button(L("game.scoreboard")) { show(.scores) }.buttonStyle(SecondaryButtonStyle())
            Button(L("game.helpHowTo")) { showRules = true; show(nil) }.buttonStyle(SecondaryButtonStyle())
            // At a table with other people (maybe strangers) a player can be reported from here as well as from the lobby.
            if session.canReport {
                Button(L("game.reportPlayer")) { show(.report) }.buttonStyle(SecondaryButtonStyle())
            }
            Button(L("game.helpTutorial")) { showTutorial = true; show(nil) }.buttonStyle(SecondaryButtonStyle())
        }
    }

    /// All groups with whole cards and the names of their owners.
    private func tablePanel(_ s: GameState) -> some View {
        let card = s.players[mySeat].hand.first { $0.id == selectedID }
        let playing = s.current == mySeat && s.phase == .play
        let ids = Set(targetsFor(s, card: card, allowed: playing && s.canLayOff(seat: mySeat)).map { $0.meld })
        return ScrollViewReader { reader in
            SheetPanel(L("table.title"), dark: true, onClose: { show(nil) }) {
                meldsList(s, targetIDs: ids, width: pt(320), onTap: { if card != nil { show(nil); tapMeld($0, s) } })
            }
            .onAppear {
                guard let id = firstTarget(ids, s) else { return }
                DispatchQueue.main.async { reader.scrollTo(TableSpot.meld(id), anchor: .center) }
            }
        }
    }

    #if DEBUG
    /// Photographs of the panels (`ScreenshotMode`).
    private func photographed(_ s: GameState) -> GameSheet? {
        switch ScreenshotMode.screen {
        case .help, .timePanel: return .help
        case .goal: return .goal
        case .scores, .scores5, .hand5: return .scores
        case .groups: return .table
        case .layOff: return ScreenshotMode.layOff(in: s).map { .layOff($0) }
        default: return nil
        }
    }
    #endif

    // MARK: Actions

    private var trayBinding: Binding<Tray> {
        Binding(get: { tray ?? Tray() },
                set: { new in
                    if let old = tray, old.plates != new.plates { trayHistory.append(old) }
                    trayNotice = nil
                    tray = new
                    touched()
                })
    }

    /// Any action of hers clears the previous hint and dismisses the session's banner.
    private func clearMessages() {
        local = nil
        hintIDs = []
        dismissedBanner = session.banner
        touched()
    }

    /// Online nobody who is doing something is hurried (see `TurnWatch`).
    private func touched() { session.touched(reading: tray != nil || sheet != nil || showRules || showTutorial) }

    /// Opens a page over the table, or closes it.
    private func show(_ page: GameSheet?) {
        sheet = page
        touched()
    }

    /// The card that was thrown from her seat last, as long as she has done nothing else since.
    private func lastThrown(_ s: GameState) -> Card? {
        guard let move = s.lastMove(of: mySeat), move.kind == .discard else { return nil }
        return move.card
    }

    private func tapCard(_ id: Int, _ s: GameState) {
        clearMessages()
        Feedback.tap()
        if var t = tray {
            trayNotice = nil
            trayHistory.append(t)
            t.tap(id, hand: s.players[mySeat].hand, rules: TrayRules(state: s, opened: s.players[mySeat].opened))
            withAnimation(Theme.anim(0.2)) { tray = t }
            return
        }
        selectedID = (selectedID == id) ? nil : id
    }

    private func drawAction(_ a: Action) {
        clearMessages()
        selectedID = nil
        session.submit(a)
        Feedback.move()
    }

    private func discard(_ c: Card) {
        clearMessages()
        selectedID = nil
        session.submit(.discard(card: c.id))
        turnDone = true
        thrown = c.id
        Feedback.move()
    }

    private func sort(byRank: Bool) {
        guard let s = session.state, s.players.indices.contains(mySeat) else { return }
        clearMessages()
        selectedID = nil
        let hand = s.players[mySeat].hand
        if byRank { arrange.sortByRank(hand: hand) } else { arrange.sortBySuit(hand: hand) }
        Feedback.tap()
    }

    private func autoArrange(_ s: GameState, me: PlayerState) {
        clearMessages()
        selectedID = nil
        withAnimation(Theme.anim(0.3)) {
            arrange.autoArrange(hand: me.hand, contract: s.contract, config: s.config)
        }
        local = CoachMessage(key: "coach.autoArranged")
        Feedback.tap()
    }

    private func nudge(_ delta: Int, me: PlayerState) {
        guard let id = selectedID else { return }
        SecondTap.isWelcome()
        arrange.nudge(id, by: delta, hand: me.hand)
        Feedback.tap()
    }

    private func undo(_ s: GameState) {
        hintIDs = []
        local = nil
        touched()
        if tray != nil, let prev = trayHistory.popLast() {
            withAnimation(Theme.anim(0.2)) { tray = prev }
            Feedback.tap()
            return
        }
        if arrange.undo(hand: s.players[mySeat].hand) {
            selectedID = nil
            Feedback.tap()
            return
        }
        // Turn undo (offline) or the plain-language reason why not (session posts the banner).
        dismissedBanner = nil
        selectedID = nil
        tray = nil
        trayHistory = []
        session.undo()
        Feedback.tap()
    }

    private func showHint() {
        guard let s = session.state, s.players.indices.contains(mySeat) else { return }
        clearMessages()
        dismissedBanner = session.banner
        let me = s.players[mySeat]
        if let last = lastCard(s) { selectedID = last; hintIDs = [last]; return }
        guard let h = session.hint() else { local = CoachMessage(key: "coach.noHint"); return }
        switch h.kind {
        case .drawDeck:
            local = CoachMessage(key: s.cardsToDraw == 0 ? "coach.deckOver" : "coach.hintDeck", tone: .ready)
        case .drawDiscard:
            local = CoachMessage(key: "coach.hintPile", args: [s.discard.last?.label ?? ""], tone: .ready)
        case .claim:
            local = CoachMessage(key: "coach.claimOffer", args: [s.discard.last?.label ?? ""], tone: .ready)
            if session.claimOffer == nil { session.askAboutThrownCard() }
        case .openNow:
            hintIDs = Set(h.groups.flatMap { $0 })
            local = CoachMessage(key: "coach.openReady", tone: .ready)
        case .newGroup:
            hintIDs = Set(h.groups.flatMap { $0 })
            local = CoachMessage(key: "coach.newGroupReady", tone: .ready)
        case .layOff:
            hintIDs = Set(h.cardIDs)
            selectedID = h.cardIDs.first
            local = CoachMessage(key: "coach.pickTarget", tone: .ready)
        case .wait:
            local = CoachMessage(key: "coach.otherTurn", args: [s.players[s.current].name])
        case .discard, .cannotOpenYet, .needCards:
            // Nothing to open or to add: the useful advice is which card to let go.
            if let c = me.hand.first(where: { $0.id == h.discardID ?? h.cardIDs.first }) {
                selectedID = c.id
                hintIDs = [c.id]
                local = CoachMessage(key: "coach.hintThrow", args: [c.label], tone: .ready)
            } else {
                local = distance(s)
            }
        case .none:
            local = CoachMessage(key: "coach.noHint")
        }
    }

    // MARK: Opening

    private func openTray(prefill: [[Int]]?) {
        clearMessages()
        trayNotice = nil
        selectedID = nil
        trayHistory = []
        guard let s = session.state, s.players.indices.contains(mySeat) else { return }
        withAnimation(Theme.anim(0.3)) { tray = prefill.map { Tray(groups: $0) } ?? TrayRules(state: s, opened: s.players[mySeat].opened).emptyTray }
        touched()
    }

    private func closeTray() {
        clearMessages()
        trayHistory = []
        withAnimation(Theme.anim(0.3)) { tray = nil }
    }

    private func helpFillTray(_ me: PlayerState) {
        clearMessages()
        guard let s = session.state else { return }
        if let g = insight.opening ?? (insight.newGroups.isEmpty ? nil : insight.newGroups) {
            if let tray { trayHistory.append(tray) }
            withAnimation(Theme.anim(0.3)) { tray = Tray(groups: g) }
        } else if me.opened {
            trayNotice = L("tray.noNewGroup")
        } else {
            let missing = Advisor.contractProgress(state: s, seat: mySeat).filter { !$0.satisfied }
                .map { L10n.groupName(kind: $0.kind, size: $0.size) }.joined(separator: ", ")
            trayNotice = missing.isEmpty ? L("coach.noHint") : L("tray.cannotYet", missing)
        }
    }

    /// Everything on the tray goes to the table: her opening, or (after it) one new group per plate.
    private func commitTray(_ groups: [[Int]], _ discard: Int?, me: PlayerState) {
        clearMessages()
        selectedID = nil
        withAnimation(Theme.anim(0.3)) { tray = nil }
        trayHistory = []
        if let discard { thrown = discard }
        Feedback.move()
        if me.opened {
            for g in groups { session.submit(.newGroup(cards: g)) }
        } else {
            session.submit(.open(groups: groups, discard: discard))
        }
    }

    // MARK: Lay off (select a card, then tap a glowing group)

    private func tapMeld(_ m: Meld, _ s: GameState) {
        guard s.players.indices.contains(mySeat) else { return }
        let me = s.players[mySeat]
        let playing = s.current == mySeat && s.phase == .play
        clearMessages()
        guard playing, let card = me.hand.first(where: { $0.id == selectedID }) else { return }
        guard me.opened, s.canLayOff(seat: mySeat) else {
            local = CoachMessage(key: "coach.layOffWait", tone: .warning)
            return
        }
        let opts = m.options(for: card, config: s.config)
        switch opts.count {
        case 0:
            let none = targetsFor(s, card: card, allowed: true).isEmpty
            local = CoachMessage(key: none ? "coach.noTarget" : "coach.pickTarget", tone: .warning)
        case 1:
            show(nil)
            performLayOff(card: card, meld: m, option: opts[0])
        default:
            show(.layOff(PendingLayOff(card: card, meld: m, options: opts)))
        }
    }

    private func performLayOff(card: Card, meld: Meld, option: LayOffOption) {
        selectedID = nil
        session.submit(.layOff(card: card.id, meld: meld.id, option: option))
        Feedback.move()
    }
}
