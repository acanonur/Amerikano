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

private struct PendingLayOff: Identifiable {
    var card: Card
    var meld: Meld
    var options: [LayOffOption]
    var id: Int { meld.id }
}

private enum GameSheet: Identifiable {
    case scores, help, goal, table, rules, report
    case layOff(PendingLayOff)

    var id: String {
        switch self {
        case .scores: return "scores"
        case .help: return "help"
        case .goal: return "goal"
        case .table: return "table"
        case .rules: return "rules"
        case .report: return "report"
        case .layOff(let p): return "layoff-\(p.meld.id)"
        }
    }
}

private struct TableMetrics {
    var handCardW: CGFloat
    var compactOpponents: Bool
    var collapsedTable: Bool
}

// MARK: - Screen

private struct GameScreen: View {
    @ObservedObject var session: GameSession
    @ObservedObject private var settings = AppSettings.shared
    @StateObject private var arrange = HandArrangeState()
    let onExit: () -> Void
    let onReplay: (() -> Void)?

    @State private var selectedID: Int?
    @State private var tray: TrayState?
    @State private var trayHistory: [TrayState] = []
    @State private var local: CoachMessage?
    @State private var hintIDs: Set<Int> = []
    @State private var dismissedBanner: BannerMessage?
    @State private var sheet: GameSheet?
    @State private var confirmExit = false
    @State private var showSort = false
    @State private var claimStart: Date?
    @State private var trayNotice: String?
    @State private var showTutorial = false
    @State private var turnDone = false

    /// The banner holds two lines of `headline` plus the three step chips, so its box has to grow with
    /// Dynamic Type or the text spills over the stage. Clamped like every other size in `Theme`.
    @ScaledMetric(relativeTo: .body) private var bannerScaled: CGFloat = 104

    private var mySeat: Int { session.mySeat }
    private var bannerHeight: CGFloat { min(bannerScaled, 104 * 1.35).rounded() }
    private let pileCardW: CGFloat = 64
    private let pilesStageHeight: CGFloat = 190
    private let actionStageHeight: CGFloat = 76

    // MARK: Body

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Theme.felt.ignoresSafeArea()
                if let s = session.state, s.players.indices.contains(mySeat) {
                    // The table is laid out on a virtual canvas and shrunk to fit short phones (see `tableScale`).
                    let scale = tableScale(for: geo.size)
                    let canvas = CGSize(width: geo.size.width / scale, height: geo.size.height / scale)
                    content(s, size: canvas)
                        .frame(width: canvas.width, height: canvas.height, alignment: .top)
                        .scaleEffect(scale, anchor: .top)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                    if s.phase == .handOver || s.phase == .gameOver {
                        ResultView(state: s, mySeat: mySeat, isHost: session.isHost,
                                   onNext: { session.submit(.nextHand) },
                                   onScoreboard: { sheet = .scores },
                                   onHome: { session.close(); onExit() },
                                   onReplay: onReplay)
                    }
                } else {
                    VStack(spacing: 12) {
                        ProgressView().tint(.white).scaleEffect(1.6)
                        Text(L("common.loading")).font(Theme.body).foregroundStyle(Theme.onFelt)
                        if session.tableProblem == .hostSilent {
                            Text(L("online.hostSilent")).font(Theme.bodyStrong).foregroundStyle(Theme.onFelt)
                                .multilineTextAlignment(.center).padding(.horizontal, Theme.M.l)
                        }
                        // If the game never arrives (the host left, or the connection dropped) there must be a way out.
                        Button { session.close(); onExit() } label: { Text(L("game.exit")) }
                            .buttonStyle(OnFeltButtonStyle())
                            .frame(maxWidth: 280)
                            .padding(.top, 24)
                    }
                }
            }
        }
        .onChange(of: canClaimNow) { now in claimStart = now ? Date() : nil }
        .onChange(of: arrange.order) { session.updateHandOrder($0) }
        .onAppear {
            // An online table stops for everybody when a phone goes to sleep, so the screen stays on.
            if session.isOnline { KeepAwake.hold("game") }
            if let s = session.state, s.players.indices.contains(mySeat) {
                if !session.handOrder.isEmpty { arrange.restore(order: session.handOrder) }
                arrange.sync(hand: s.players[mySeat].hand)
            }
        }
        .onDisappear { KeepAwake.release("game") }
        .confirmationDialog(L("game.exitTitle"), isPresented: $confirmExit, titleVisibility: .visible) {
            Button(L("game.exit"), role: .destructive) { session.close(); onExit() }
            Button(L("game.exitStay"), role: .cancel) {}
        } message: {
            Text(exitMessage)
        }
        // The host left (or closed) the table while the game was running: nothing more will happen, say so and go home.
        .alert(L("online.hostLeftTitle"), isPresented: Binding(get: { session.tableProblem == .hostLeft }, set: { _ in })) {
            Button(L("common.ok")) { session.close(); onExit() }
        } message: {
            Text(L("online.hostLeftBody"))
        }
        .confirmationDialog(L("hand.sort"), isPresented: $showSort, titleVisibility: .visible) {
            Button(L("hand.sortByRank")) { sort(byRank: true) }
            Button(L("hand.sortBySuit")) { sort(byRank: false) }
            Button(L("common.cancel"), role: .cancel) {}
        }
        .sheet(item: $sheet) { sh in sheetContent(sh) }
        // The tutorial runs on its own scripted state; the live session is never touched.
        .fullScreenCover(isPresented: $showTutorial) {
            TutorialView { _ in showTutorial = false }
                .environmentObject(AppSettings.shared)
        }
    }

    private var canClaimNow: Bool {
        session.state?.claimEligibleSeats().contains(mySeat) ?? false
    }

    /// What leaving does depends on the game: offline it is saved; online a computer takes the seat, and when the
    /// host leaves the game ends for everybody.
    private var exitMessage: String {
        guard session.isOnline else { return L("game.exitBody") }
        return session.isHost ? L("game.exitBodyHost") : L("game.exitBodyGuest")
    }

    // MARK: Fitting the table to the screen

    /// The stack of top bar, opponents, table, coach banner, piles, buttons and hand needs about 840 pt even after the
    /// space cascade has squeezed everything (compact opponents, 85 % hand cards, a one-line table summary), and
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
            if worstCaseHeight(width: size.width / scale) <= size.height / scale { return scale }
            scale -= 0.04
        }
        return 0.56
    }

    /// The tallest stack the cascade can still squeeze: compact opponents, 85 % hand cards, a collapsed table summary,
    /// the full-size piles stage and up to 15 cards in hand.
    private func worstCaseHeight(width w: CGFloat) -> CGFloat {
        let cw = max(240, min(w, 720) - 2 * Theme.M.gutter)
        let hand = HandView.estimatedHeight(cards: 15, containerWidth: cw,
                                            cardW: (settings.cardScale.handWidth * 0.85).rounded())
        let top: CGFloat = 84 + 52 + 64          // top bar and goal line, compact opponents, one-line table summary
        let toolbar = HandToolbar.height(twoRows: w < 420)
        let gaps: CGFloat = 6 * Theme.M.s + Theme.M.s      // seven sections, plus the bottom padding
        return top + bannerHeight + pilesStageHeight + toolbar + hand + gaps
    }

    // MARK: Content

    @ViewBuilder
    private func content(_ s: GameState, size: CGSize) -> some View {
        let me = s.players[mySeat]
        let myTurn = s.current == mySeat && (s.phase == .draw || s.phase == .play)
        let playing = myTurn && s.phase == .play
        let openGroups: [[Int]]? = (playing && !me.opened) ? Advisor.canOpenNow(state: s, seat: mySeat) : nil
        let layOffOK = playing && s.canLayOff(seat: mySeat)
        let selectedCard = me.hand.first { $0.id == selectedID }
        let targets = targetsFor(s, card: selectedCard, allowed: layOffOK)
        let targetIDs = Set(targets.map { $0.meld })
        let hasStageAction = playing && tray == nil && (selectedCard != nil || openGroups != nil)
        let stageH: CGFloat = playing ? (hasStageAction ? actionStageHeight : 0) : pilesStageHeight
        let trayOpen = tray != nil
        let m = metrics(s, me: me, size: size, stageH: stageH, trayOpen: trayOpen, narrow: size.width < 420)
        let wide = size.width >= 600
        let narrow = size.width < 420
        // Clamped: a zero width from the first layout pass must never produce a negative frame.
        let handWidth = max(240, min(size.width, 720) - 2 * Theme.M.gutter)
        let coach = coachState(s, me: me, myTurn: myTurn, playing: playing, openGroups: openGroups,
                               selected: selectedCard, targets: targets)

        VStack(spacing: Theme.M.s) {
            topBar(s)
            if trayOpen {
                OpeningTrayView(state: s, seat: mySeat, tray: trayBinding,
                                cardW: settings.cardScale.trayWidth,
                                notice: trayNotice,
                                onHelp: { helpFillTray(s, openGroups: openGroups) },
                                onOpen: { groups, discard in commitOpen(groups, discard) },
                                onNotReady: { reason in trayNotice = reason; Feedback.tap() },
                                onClose: closeTray)
                    .frame(maxHeight: .infinity)
            } else {
                opponents(s, compact: m.compactOpponents)
                tableSection(s, collapsed: m.collapsedTable, targetIDs: targetIDs, hasTargets: !targets.isEmpty,
                             width: handWidth)
                CoachBanner(text: coach.text, myTurn: myTurn, tone: coach.tone, step: stepIndex(s, myTurn: myTurn),
                            actionable: coach.action != nil, onTap: coach.action)
                    .frame(height: bannerHeight)
                if stageH > 0 { stage(s, me: me, myTurn: myTurn, playing: playing, openGroups: openGroups, selected: selectedCard) }
            }
            HandToolbar(hasSelection: selectedID != nil && !trayOpen, wide: wide, twoRows: narrow,
                        onSort: { showSort = true },
                        onAuto: { autoArrange(s, me: me) },
                        onLeft: { nudge(-1, me: me) },
                        onRight: { nudge(1, me: me) },
                        onUndo: { undo(s) },
                        onHint: { showHint() })
            HandView(hand: me.hand, arrange: arrange, containerWidth: handWidth, cardW: m.handCardW,
                     selectedID: trayOpen ? nil : selectedID,
                     trayIDs: tray?.allIDs ?? [],
                     hintIDs: hintIDs,
                     onTap: { tapCard($0, s) })
        }
        .padding(.horizontal, Theme.M.gutter)
        .padding(.bottom, Theme.M.s)
        .frame(maxWidth: 720)
        .frame(maxWidth: .infinity)
        .onChange(of: s.handIndex) { _ in
            arrange.reset(hand: s.players[mySeat].hand)
            selectedID = nil; tray = nil; trayHistory = []; local = nil; hintIDs = []
        }
        .onChange(of: me.hand.map { $0.id }) { ids in
            arrange.sync(hand: s.players[mySeat].hand)
            if let sel = selectedID, !ids.contains(sel) { selectedID = nil }
            tray?.pruneMissing(from: s.players[mySeat].hand)
        }
        .onChange(of: myTurn) { now in if now { turnDone = false } }
        .onChange(of: s.eventSeq) { _ in
            local = nil; hintIDs = []
            if s.current != mySeat || s.phase == .handOver || s.phase == .gameOver {
                selectedID = nil; tray = nil; trayHistory = []
            }
        }
    }

    private func targetsFor(_ s: GameState, card: Card?, allowed: Bool) -> [(meld: Int, options: [LayOffOption])] {
        guard allowed, let card else { return [] }
        return Advisor.legalTargets(state: s, seat: mySeat, card: card.id)
    }

    // MARK: Vertical space cascade (DESIGN.md §4.4)

    private func metrics(_ s: GameState, me: PlayerState, size: CGSize, stageH: CGFloat, trayOpen: Bool, narrow: Bool) -> TableMetrics {
        let cw = max(240, min(size.width, 720) - 2 * Theme.M.gutter)
        let base = settings.cardScale.handWidth
        let top: CGFloat = 84 + (session.roomCode != nil ? 22 : 0)
        let toolbar: CGFloat = HandToolbar.height(twoRows: narrow)
        let banner: CGFloat = bannerHeight
        func handH(_ f: CGFloat) -> CGFloat {
            HandView.totalHeight(hand: me.hand, arrange: arrange, containerWidth: cw, cardW: (base * f).rounded())
        }
        func remaining(_ f: CGFloat, _ opp: CGFloat) -> CGFloat {
            let sections: CGFloat = trayOpen ? 4 : 7
            let gaps = (sections - 1) * Theme.M.s
            let fixed = top + toolbar + handH(f) + gaps + (trayOpen ? 0 : opp + banner + stageH)
            return size.height - Theme.M.s - fixed
        }
        // With groups on the table the panel needs room for one whole row of cards (header, owner line, 64 pt cards,
        // caption). Below that the one-line summary ("4 groups on the table, tap to see") is better than half-cut
        // cards (DESIGN.md §4.4 draws "flex ≥ 160").
        let need: CGFloat = trayOpen ? 230 : (s.melds.isEmpty ? 90 : 170)
        var factor: CGFloat = 1
        var opp: CGFloat = 76
        var rem = remaining(factor, opp)
        if rem < need {
            for f in [0.95, 0.9, 0.85] as [CGFloat] {
                factor = f
                rem = remaining(f, opp)
                if rem >= need { break }
            }
        }
        var compact = false
        if rem < need && !trayOpen {
            compact = true
            opp = 52
            rem = remaining(factor, opp)
        }
        return TableMetrics(handCardW: (base * factor).rounded(), compactOpponents: compact,
                            collapsedTable: !trayOpen && rem < need)
    }

    // MARK: Top bar

    private func topBar(_ s: GameState) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: Theme.M.s) {
                Button(L("game.exit")) { confirmExit = true }
                    .buttonStyle(DestructiveTextButtonStyle())
                    .background(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous).fill(Color.white))
                    .frame(width: 96)
                Spacer(minLength: 0)
                Text(L("game.handOf", s.handIndex + 1, s.handCount))
                    .font(Theme.bodyStrong).foregroundStyle(Theme.onFelt)
                    .lineLimit(1).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                Button { sheet = .help } label: { Text("? " + L("game.help")) }
                    .buttonStyle(QuietButtonStyle())
                    .frame(width: 132)
            }
            .frame(height: Theme.M.buttonQuiet)
            Text(L("game.goal", L10n.contractPhrase(s.contract)))
                .font(Theme.body).foregroundStyle(Theme.onFelt)
                .lineLimit(1).minimumScaleFactor(0.85)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 28)
                .accessibilityAddTraits(.isHeader)
            if let code = session.roomCode {
                Text(code).font(Theme.label).foregroundStyle(Theme.onFelt)
                    .frame(maxWidth: .infinity, alignment: .leading).frame(height: 18)
            }
        }
    }

    // MARK: Opponents

    private func opponents(_ s: GameState, compact: Bool) -> some View {
        HStack(spacing: 6) {
            ForEach(s.players.filter { $0.id != mySeat }) { p in
                let active = s.current == p.id && (s.phase == .draw || s.phase == .play)
                VStack(spacing: 0) {
                    Text((active ? "▸ " : "") + p.name)
                        .font(Theme.label).lineLimit(1).minimumScaleFactor(0.85)
                    Text(active ? L("opp.playing") : L("common.cards", p.hand.count))
                        .font(Theme.label).lineLimit(1).minimumScaleFactor(0.85)
                    if !compact {
                        let tag = [p.isBot ? L("common.computer") : (p.isAway ? L("opp.away") : nil), p.opened ? L("opp.opened") : nil]
                            .compactMap { $0 }.joined(separator: " · ")
                        Text(tag.isEmpty ? " " : tag)
                            .font(Theme.small).lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
                .foregroundStyle(Theme.onFelt)
                .padding(.vertical, 6).padding(.horizontal, 4)
                .frame(maxWidth: .infinity, minHeight: compact ? 52 : 76)
                .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.feltDeep))
                .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous)
                    .strokeBorder(active ? Theme.accent : Color.clear, lineWidth: 4))
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: Table

    @ViewBuilder
    private func tableSection(_ s: GameState, collapsed: Bool, targetIDs: Set<Int>, hasTargets: Bool, width: CGFloat) -> some View {
        if collapsed {
            if s.melds.isEmpty {
                Text(L("table.empty")).font(Theme.body).foregroundStyle(Theme.onFelt)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
            } else {
                Button { sheet = .table } label: {
                    HStack {
                        Text(hasTargets ? L("coach.pickTarget") : L("table.summary", s.melds.count))
                            .font(Theme.bodyStrong).lineLimit(2).multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.system(size: 22, weight: .bold))
                    }
                    .foregroundStyle(Theme.onFelt)
                    .padding(.horizontal, Theme.M.m)
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.feltDeep))
                    .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous)
                        .strokeBorder(hasTargets ? Theme.success : Color.clear, lineWidth: 4))
                }
                .buttonStyle(.plain)
            }
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 8) {
                    Text(L("table.title")).font(Theme.label).foregroundStyle(Theme.onFelt)
                    meldsList(s, targetIDs: targetIDs, width: width, onTap: { tapMeld($0, s) })
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(Theme.M.s)
            }
            .frame(maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: Theme.M.radiusPanel, style: .continuous).fill(Theme.feltDeep.opacity(0.55)))
        }
    }

    @ViewBuilder
    private func meldsList(_ s: GameState, targetIDs: Set<Int>, width: CGFloat, onTap: @escaping (Meld) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if s.melds.isEmpty {
                Text(L("table.empty")).font(Theme.body).foregroundStyle(Theme.onFelt)
            }
            ForEach(s.players) { p in
                let ms = s.melds.filter { $0.owner == p.id }
                if !ms.isEmpty {
                    Text(p.id == mySeat ? L("table.mine") : L("table.ofPlayer", L10n.possessive(p.name)))
                        .font(Theme.label).foregroundStyle(Theme.onFelt)
                    FlowLayout(spacing: 8) {
                        ForEach(ms) { m in
                            MeldView(m, width: settings.cardScale.meldWidth, highlighted: targetIDs.contains(m.id), maxWidth: width - 16)
                                .contentShape(Rectangle())
                                .onTapGesture { onTap(m) }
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
        init(_ msg: CoachMessage, action: (() -> Void)? = nil) {
            self.text = msg.text; self.tone = msg.tone; self.action = action
        }
        init(text: String, tone: CoachMessage.Tone, action: (() -> Void)? = nil) {
            self.text = text; self.tone = tone; self.action = action
        }
    }

    private func stepIndex(_ s: GameState, myTurn: Bool) -> Int? {
        guard myTurn else { return nil }
        if s.phase == .draw { return 0 }
        return (selectedID != nil && tray == nil) ? 2 : 1
    }

    private func coachState(_ s: GameState, me: PlayerState, myTurn: Bool, playing: Bool, openGroups: [[Int]]?,
                            selected: Card?, targets: [(meld: Int, options: [LayOffOption])]) -> CoachState {
        // 0. the table itself has a problem (online), or the computer has been playing for her
        if session.tableProblem == .hostSilent {
            return CoachState(text: L("online.hostSilent"), tone: .warning, action: nil)
        }
        if me.isAway {
            return CoachState(text: L("online.awayBack"), tone: .warning, action: { session.submit(.imBack) })
        }
        // 1. a message she just caused (hint, undo result, gentle refusal)
        if let local { return CoachState(local, action: nil) }
        // 2. the session's persistent banner (joker taken, turn clock, undo result)
        if let b = session.banner, b != dismissedBanner {
            if b.key == "online.timeLeft" {
                let left = CoachMessage(key: b.key, args: b.args, tone: .warning).text
                return CoachState(text: left + " — " + L("online.moreTime"), tone: .warning,
                                  action: { session.requestMoreTime() })
            }
            let tone: CoachMessage.Tone = b.tone == .ready ? .ready : (b.tone == .warning ? .warning : .info)
            return CoachState(CoachMessage(key: b.key, args: b.args, tone: tone), action: nil)
        }
        // 3. derived from the state of the game
        guard s.phase == .draw || s.phase == .play else { return CoachState(CoachMessage(key: "coach.arrange"), action: nil) }
        if !myTurn {
            if canClaimNow, let top = s.discard.last {
                return CoachState(CoachMessage(key: "coach.claimOffer", args: [top.label], tone: .ready), action: nil)
            }
            if turnDone { return CoachState(CoachMessage(key: "coach.turnDone", args: [s.players[s.current].name]), action: nil) }
            return CoachState(CoachMessage(key: "coach.otherTurn", args: [s.players[s.current].name]), action: nil)
        }
        if s.phase == .draw { return CoachState(CoachMessage(key: "coach.yourTurnDraw"), action: nil) }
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
            if let groups = openGroups {
                return CoachState(CoachMessage(key: "coach.openReady", tone: .ready), action: { openTray(prefill: groups) })
            }
            let missing = Advisor.contractProgress(state: s, seat: mySeat).filter { !$0.satisfied }
            if missing.count == 1, missing[0].size - missing[0].have == 1 {
                return CoachState(CoachMessage(key: "coach.openMissingOne",
                                                    args: [L10n.groupName(kind: missing[0].kind, size: missing[0].size)]), action: nil)
            }
            if !missing.isEmpty {
                let names = missing.map { L10n.groupName(kind: $0.kind, size: $0.size) }.joined(separator: ", ")
                return CoachState(CoachMessage(key: "coach.openMissing", args: [names]), action: nil)
            }
            return CoachState(CoachMessage(key: "coach.arrange"), action: nil)
        }
        if !s.canLayOff(seat: mySeat) { return CoachState(CoachMessage(key: "coach.layOffWait"), action: nil) }
        let anyFits = me.hand.contains { !Advisor.legalTargets(state: s, seat: mySeat, card: $0.id).isEmpty }
        if anyFits { return CoachState(CoachMessage(key: "coach.layOffAvailable", tone: .ready), action: nil) }
        return CoachState(CoachMessage(key: "coach.discardPrompt"), action: nil)
    }

    // MARK: Stage (the only place with actionable controls)

    @ViewBuilder
    private func stage(_ s: GameState, me: PlayerState, myTurn: Bool, playing: Bool,
                       openGroups: [[Int]]?, selected: Card?) -> some View {
        if playing {
            actionStage(openGroups: openGroups, selected: selected)
        } else {
            pilesStage(s, canDraw: s.phase == .draw && myTurn, me: me)
        }
    }

    @ViewBuilder
    private func actionStage(openGroups: [[Int]]?, selected: Card?) -> some View {
        if let c = selected {
            HStack(spacing: Theme.M.s) {
                Button(L("game.discardCard", c.label)) { discard(c) }
                    .buttonStyle(PrimaryButtonStyle())
                Button(L("game.deselect")) { clearMessages(); selectedID = nil }
                    .buttonStyle(QuietButtonStyle()).frame(width: 118)
            }
        } else if let groups = openGroups {
            HStack(spacing: Theme.M.s) {
                Button(L("game.showOpening")) { openTray(prefill: groups) }
                    .buttonStyle(ReadyButtonStyle())
                Button(L("game.arrangeMyself")) { openTray(prefill: nil) }
                    .buttonStyle(QuietButtonStyle()).frame(width: 138)
            }
        }
    }

    private func pilesStage(_ s: GameState, canDraw: Bool, me: PlayerState) -> some View {
        let top = s.discard.last
        let claimsLeft = max(0, s.config.outOfTurnPickLimit - me.claimsUsed)
        return HStack(alignment: .top, spacing: Theme.M.s) {
            PileTile(card: Card.hidden, faceDown: true, cardW: pileCardW,
                     title: L("game.drawDeck"), detail: L("game.drawDeckCount", s.deck.count),
                     enabled: canDraw, ring: nil) { drawAction(.drawDeck) }
            PileTile(card: top, faceDown: false, cardW: pileCardW,
                     title: top.map { L("game.drawDiscard", $0.label) } ?? "", detail: nil,
                     enabled: canDraw && top != nil, ring: nil) { drawAction(.drawDiscard) }
            if canClaimNow, let top {
                PileTile(card: top, faceDown: false, cardW: pileCardW,
                         title: L("game.claim", top.label),
                         detail: L("game.claimLeft", claimsLeft),
                         extra: s.config.outOfTurnPickExtraCard ? L("game.claimDetail") : nil,
                         enabled: true, ring: claimStart.map { ($0, settings.gameSpeed.claimWindow) }) { drawAction(.claim) }
            } else if session.canSkipClaimWait && canDraw {
                // Her own draw is being held for the out-of-turn window: let her go on at once.
                Button(L("game.skipClaim")) { session.skipClaimWait() }
                    .buttonStyle(PrimaryButtonStyle())
                    .frame(maxWidth: .infinity)
            } else {
                Color.clear.frame(maxWidth: .infinity, minHeight: 1)   // permanently reserved slot: layout never shifts
            }
        }
        .frame(height: pilesStageHeight)
    }

    // MARK: Sheets

    @ViewBuilder
    private func sheetContent(_ sh: GameSheet) -> some View {
        switch sh {
        case .scores:
            if let s = session.state { ScoreboardView(state: s, mySeat: mySeat) }
        case .help:
            helpSheet
        case .goal:
            if let s = session.state { goalSheet(s) }
        case .table:
            if let s = session.state { tableSheet(s) }
        case .rules:
            RulesView(onBack: { sheet = nil }).environmentObject(AppSettings.shared)
        case .report:
            if let s = session.state {
                ReportSheet(players: s.players.filter { $0.id != mySeat && !$0.isBot && $0.uid != nil },
                            onReport: { session.report(seat: $0.id) },
                            onClose: { sheet = nil })
            }
        case .layOff(let p):
            LayOffSheet(pending: p,
                        onPick: { opt in
                            sheet = nil
                            performLayOff(card: p.card, meld: p.meld, option: opt)
                        },
                        onCancel: { sheet = nil })
        }
    }

    private var helpSheet: some View {
        // Scrollable: at a table with other people there is one more button (report a player), and the sheet opens half-height.
        ScrollView {
            helpButtons
                .padding(Theme.M.l)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.canvas.ignoresSafeArea())
        .presentationDetents([.medium, .large])
    }

    private var helpButtons: some View {
        VStack(spacing: Theme.M.m) {
            Text(L("game.help")).font(Theme.title).foregroundStyle(Theme.ink)
            Button(L("game.helpThisHand")) { switchSheet(.goal) }.buttonStyle(SecondaryButtonStyle())
            Button(L("game.scoreboard")) { switchSheet(.scores) }.buttonStyle(SecondaryButtonStyle())
            Button(L("game.helpHowTo")) { switchSheet(.rules) }.buttonStyle(SecondaryButtonStyle())
            // At a table with other people (maybe strangers) a player can be reported from here as well as from the lobby.
            if session.canReport {
                Button(L("game.reportPlayer")) { switchSheet(.report) }.buttonStyle(SecondaryButtonStyle())
            }
            Button(L("game.helpTutorial")) {
                sheet = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { showTutorial = true }
            }.buttonStyle(SecondaryButtonStyle())
            Button(L("common.close")) { sheet = nil }.buttonStyle(QuietButtonStyle())
        }
    }

    private func switchSheet(_ next: GameSheet) {
        sheet = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { sheet = next }
    }

    private func goalSheet(_ s: GameState) -> some View {
        let items = Advisor.contractProgress(state: s, seat: mySeat)
        let byID = Dictionary(s.players[mySeat].hand.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return VStack(alignment: .leading, spacing: Theme.M.m) {
            Text(L("game.helpThisHand")).font(Theme.title).foregroundStyle(Theme.ink)
            Text(L("game.goal", L10n.contractPhrase(s.contract))).font(Theme.headline).foregroundStyle(Theme.ink)
            if s.contract.goOutFromHand {
                Text(L("tray.goOutRule")).font(Theme.body).foregroundStyle(Theme.ink)
            }
            ForEach(Array(items.enumerated()), id: \.offset) { _, it in
                HStack(spacing: 8) {
                    Image(systemName: it.satisfied ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .font(.system(size: 28)).foregroundStyle(it.satisfied ? Theme.success : Theme.warning)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(it.satisfied ? L("tray.ok", L10n.groupName(kind: it.kind, size: it.size))
                                          : L10n.groupName(kind: it.kind, size: it.size))
                            .font(Theme.bodyStrong).foregroundStyle(it.satisfied ? Theme.success : Theme.warning)
                        if it.satisfied {
                            Text(it.cardIDs.compactMap { byID[$0]?.label }.joined(separator: " "))
                                .font(Theme.body).foregroundStyle(Theme.ink)
                        } else if it.size - it.have == 1 {
                            Text(L("group.missingOne")).font(Theme.body).foregroundStyle(Theme.warning)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            Spacer(minLength: 0)
            Button(L("common.close")) { sheet = nil }.buttonStyle(SecondaryButtonStyle())
        }
        .padding(Theme.M.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Theme.canvas.ignoresSafeArea())
    }

    private func tableSheet(_ s: GameState) -> some View {
        let me = s.players[mySeat]
        let playing = s.current == mySeat && s.phase == .play
        let card = me.hand.first { $0.id == selectedID }
        let ids = Set(targetsFor(s, card: card, allowed: playing && s.canLayOff(seat: mySeat)).map { $0.meld })
        return VStack(spacing: Theme.M.m) {
            HStack {
                Text(L("table.title")).font(Theme.title).foregroundStyle(Theme.onFelt)
                Spacer()
                Button(L("common.close")) { sheet = nil }.buttonStyle(QuietButtonStyle()).frame(width: 130)
            }
            ScrollView {
                meldsList(s, targetIDs: ids, width: 340, onTap: { tapMeld($0, s) })
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(Theme.M.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.felt.ignoresSafeArea())
    }

    // MARK: Actions

    private var trayBinding: Binding<TrayState> {
        Binding(get: { tray ?? TrayState() },
                set: { new in
                    if let old = tray, old.plates != new.plates { trayHistory.append(old) }
                    trayNotice = nil
                    tray = new
                })
    }

    /// Any action of hers clears the previous hint and dismisses the session's banner.
    private func clearMessages() {
        local = nil
        hintIDs = []
        dismissedBanner = session.banner
    }

    private func tapCard(_ id: Int, _ s: GameState) {
        clearMessages()
        Feedback.tap()
        if tray != nil {
            var t = tray ?? TrayState()
            trayNotice = nil
            trayHistory.append(t)
            t.toggle(id)
            withAnimation(Theme.anim(0.2)) { tray = t }
            return
        }
        selectedID = (selectedID == id) ? nil : id
    }

    private func drawAction(_ a: Action) {
        clearMessages()
        selectedID = nil
        session.submit(a)
        Feedback.deal()
    }

    private func discard(_ c: Card) {
        clearMessages()
        selectedID = nil
        session.submit(.discard(card: c.id))
        turnDone = true
        Feedback.discard()
    }

    private func sort(byRank: Bool) {
        guard let s = session.state, s.players.indices.contains(mySeat) else { return }
        clearMessages()
        selectedID = nil
        let hand = s.players[mySeat].hand
        if byRank { arrange.sortByRank(hand: hand) } else { arrange.sortBySuit(hand: hand) }
        Feedback.deal()
    }

    private func autoArrange(_ s: GameState, me: PlayerState) {
        clearMessages()
        selectedID = nil
        withAnimation(Theme.anim(0.3)) {
            arrange.autoArrange(hand: me.hand, contract: s.contract, config: s.config)
        }
        local = CoachMessage(key: "coach.autoArranged")
        Feedback.deal()
    }

    private func nudge(_ delta: Int, me: PlayerState) {
        guard let id = selectedID else { return }
        arrange.nudge(id, by: delta, hand: me.hand)
        Feedback.tap()
    }

    private func undo(_ s: GameState) {
        hintIDs = []
        local = nil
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
        guard let h = session.hint() else { local = CoachMessage(key: "coach.noHint"); return }
        switch h.kind {
        case .drawDeck, .drawDiscard:
            local = CoachMessage(key: "coach.drawHelp", tone: .ready)
        case .claim:
            local = CoachMessage(key: "coach.claimOffer", args: [s.discard.last?.label ?? ""], tone: .ready)
        case .openNow:
            hintIDs = Set(h.groups.flatMap { $0 })
            local = CoachMessage(key: "coach.openReady", tone: .ready)
        case .layOff:
            hintIDs = Set(h.cardIDs)
            selectedID = h.cardIDs.first
            local = CoachMessage(key: "coach.pickTarget", tone: .ready)
        case .discard:
            if let id = h.discardID ?? h.cardIDs.first, me.hand.contains(where: { $0.id == id }) {
                selectedID = id
                hintIDs = [id]
            }
            local = CoachMessage(key: "coach.discardPrompt", tone: .ready)
        case .wait:
            local = CoachMessage(key: "coach.otherTurn", args: [s.players[s.current].name])
        case .cannotOpenYet:
            local = CoachMessage(key: "coach.cannotOpenYet")
        case .needCards:
            let names = h.missing.map { L10n.groupName(kind: $0.kind, size: $0.size) }.joined(separator: ", ")
            local = names.isEmpty ? CoachMessage(key: "coach.noHint")
                                  : CoachMessage(key: "coach.openMissing", args: [names])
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
        var t = TrayState()
        if let prefill { t.fill(prefill) }
        withAnimation(Theme.anim(0.3)) { tray = t }
    }

    private func closeTray() {
        clearMessages()
        trayHistory = []
        withAnimation(Theme.anim(0.3)) { tray = nil }
    }

    private func helpFillTray(_ s: GameState, openGroups: [[Int]]?) {
        clearMessages()
        if let g = openGroups ?? Advisor.canOpenNow(state: s, seat: mySeat) {
            trayHistory.append(tray ?? TrayState())
            var t = TrayState()
            t.fill(g)
            withAnimation(Theme.anim(0.3)) { tray = t }
        } else {
            let missing = Advisor.contractProgress(state: s, seat: mySeat).filter { !$0.satisfied }
                .map { L10n.groupName(kind: $0.kind, size: $0.size) }.joined(separator: ", ")
            trayNotice = missing.isEmpty ? L("coach.noHint") : L("tray.cannotYet", missing)
        }
    }

    private func commitOpen(_ groups: [[Int]], _ discard: Int?) {
        clearMessages()
        selectedID = nil
        session.submit(.open(groups: groups, discard: discard))
        Feedback.success()
        withAnimation(Theme.anim(0.5)) { tray = nil }
        trayHistory = []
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
            local = CoachMessage(key: "coach.pickTarget", tone: .warning)
        case 1:
            sheet = nil
            performLayOff(card: card, meld: m, option: opts[0])
        default:
            sheet = .layOff(PendingLayOff(card: card, meld: m, options: opts))
        }
    }

    private func performLayOff(card: Card, meld: Meld, option: LayOffOption) {
        selectedID = nil
        session.submit(.layOff(card: card.id, meld: meld.id, option: option))
        Feedback.tap()
    }
}

// MARK: - Pile tile (deck / discard / claim)

private struct PileTile: View {
    let card: Card?
    let faceDown: Bool
    let cardW: CGFloat
    let title: String
    let detail: String?
    var extra: String? = nil
    let enabled: Bool
    let ring: (start: Date, duration: Double)?
    let action: () -> Void

    var body: some View {
        if enabled {
            Button(action: action) { tile }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel([title, detail, extra].compactMap { $0 }.joined(separator: ". "))
        } else {
            tile
                .accessibilityElement(children: .ignore)
                .accessibilityLabel([title, detail, extra].compactMap { $0 }.joined(separator: ". "))
        }
    }

    private var tile: some View {
        VStack(spacing: 4) {
            ZStack {
                if let card {
                    CardView(card, width: cardW, faceDown: faceDown)
                } else {
                    CardSlotView(width: cardW, caption: nil)
                }
            }
            .frame(height: CardView.height(forWidth: cardW))
            VStack(spacing: 0) {
                Text(title).font(Theme.label).lineLimit(2).multilineTextAlignment(.center)
                if let detail { Text(detail).font(Theme.small).lineLimit(1).minimumScaleFactor(0.85) }
                if let extra { Text(extra).font(Theme.small).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.85) }
            }
            .frame(height: 80, alignment: .top)
        }
        .foregroundStyle(enabled ? Theme.onAccent : Theme.onFelt)
        .padding(6)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous)
            .fill(enabled ? Theme.accent : Theme.feltDeep))
        .overlay(alignment: .topTrailing) {
            if let ring { ClaimRing(start: ring.start, duration: ring.duration).padding(4) }
        }
    }
}

private struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1)
    }
}

/// Countdown ring with the seconds left in the middle (never colour-only).
private struct ClaimRing: View {
    let start: Date
    let duration: Double

    var body: some View {
        TimelineView(.periodic(from: start, by: 0.25)) { ctx in
            let left = max(0, duration - ctx.date.timeIntervalSince(start))
            ZStack {
                Circle().stroke(Theme.onAccent.opacity(0.25), lineWidth: 5)
                Circle().trim(from: 0, to: CGFloat(left / max(duration, 1)))
                    .stroke(Theme.onAccent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(ceil(left)))").font(Theme.label).foregroundStyle(Theme.onAccent)
            }
            .frame(width: 36, height: 36)
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Lay-off choice: two pictures first, words second

private struct LayOffSheet: View {
    let pending: PendingLayOff
    let onPick: (LayOffOption) -> Void
    let onCancel: () -> Void

    var body: some View {
        VStack(spacing: Theme.M.m) {
            Text(L("table.frontOrBack")).font(Theme.title).foregroundStyle(Theme.onFelt)
                .frame(maxWidth: .infinity, alignment: .leading)
            ScrollView {
                VStack(spacing: Theme.M.m) {
                    ForEach(Array(pending.options.enumerated()), id: \.offset) { _, opt in
                        Button { onPick(opt) } label: {
                            VStack(spacing: 8) {
                                MeldView(result(opt), width: 56, showCaption: false, maxWidth: 320)
                                Text(caption(opt)).font(Theme.buttonLarge).foregroundStyle(Theme.onAccent)
                                    .multilineTextAlignment(.center)
                            }
                            .padding(Theme.M.m)
                            .frame(maxWidth: .infinity)
                            .background(RoundedRectangle(cornerRadius: Theme.M.radiusPanel, style: .continuous).fill(Theme.accent))
                        }
                        .buttonStyle(PressScaleStyle())
                        .accessibilityLabel(caption(opt))
                    }
                }
            }
            Button(L("game.deselect"), action: onCancel).buttonStyle(OnFeltButtonStyle())
        }
        .padding(Theme.M.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.felt.ignoresSafeArea())
    }

    private func result(_ opt: LayOffOption) -> Meld {
        var m = pending.meld
        _ = m.apply(opt, card: pending.card)
        return m
    }

    private func caption(_ opt: LayOffOption) -> String {
        switch opt {
        case .runLow: return L("table.toFront")
        case .runHigh, .setAdd: return L("table.toBack")
        case .swap: return L("table.swapJoker")
        }
    }
}

// MARK: - Reporting a player

/// "Bir oyuncuyu bildir": the people at an online table, one button each. Asks once before anything is sent, and
/// says thank you afterwards (App Store guideline 1.2).
private struct ReportSheet: View {
    let players: [PlayerState]
    let onReport: (PlayerState) -> Void
    let onClose: () -> Void

    @State private var target: PlayerState?
    @State private var asking = false
    @State private var thanks = false

    var body: some View {
        VStack(spacing: Theme.M.m) {
            Text(L("game.reportPlayer")).font(Theme.title).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            if players.isEmpty {
                Text(L("game.reportNobody")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.center)
            } else {
                Text(L("game.reportWho")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                ForEach(players) { p in
                    Button(p.name) { target = p; asking = true }.buttonStyle(SecondaryButtonStyle())
                }
            }
            Spacer(minLength: 0)
            Button(L("common.close")) { onClose() }.buttonStyle(QuietButtonStyle())
        }
        .padding(Theme.M.l)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.canvas.ignoresSafeArea())
        .confirmationDialog(L("report.title"), isPresented: $asking, titleVisibility: .visible, presenting: target) { p in
            Button(L("report.confirm"), role: .destructive) {
                onReport(p)
                thanks = true
            }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { p in
            Text(L("report.body", p.name))
        }
        .alert(L("report.thanksTitle"), isPresented: $thanks) {
            Button(L("common.ok"), role: .cancel) { onClose() }
        } message: {
            Text(L("report.thanksBody"))
        }
    }
}
