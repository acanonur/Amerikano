import SwiftUI
import UIKit
import AmerikanoCore

/// How the tutorial ended.
enum TutorialOutcome {
    case skipped      // "Geç" at any step
    case startReal    // "Gerçek oyuna başla" on the last screen
    case closed       // "Kapat" on the last screen
}

// MARK: - Spotlight targets

private enum TutorialTarget: Hashable { case hand, goal, piles, stage, banner, tray }

private struct TutorialTargetKey: PreferenceKey {
    static var defaultValue: [TutorialTarget: Anchor<CGRect>] = [:]
    static func reduce(value: inout [TutorialTarget: Anchor<CGRect>], nextValue: () -> [TutorialTarget: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

private extension View {
    func tutorialTarget(_ target: TutorialTarget) -> some View {
        anchorPreference(key: TutorialTargetKey.self, value: .bounds) { [target: $0] }
    }
}

// MARK: - Menu shown by Home's "Nasıl Oynanır"

struct HowToView: View {
    @EnvironmentObject var settings: AppSettings
    let onBack: () -> Void
    let onStartReal: () -> Void

    @State private var showTutorial = false
    @State private var showRules = false

    var body: some View {
        ShellScreen(title: L("tutorial.title"), onBack: onBack) {
            VStack(spacing: Theme.M.m) {
                Button { showTutorial = true } label: { Text(L("tutorial.start")) }
                    .buttonStyle(PrimaryButtonStyle())
                Button { showRules = true } label: { Text(L("rules.title")) }
                    .buttonStyle(SecondaryButtonStyle())
            }
        }
        .fullScreenCover(isPresented: $showTutorial) {
            TutorialView { outcome in
                showTutorial = false
                if outcome == .startReal { onStartReal() }
            }
            .environmentObject(settings)
        }
        .fullScreenCover(isPresented: $showRules) {
            RulesView(onBack: { showRules = false }).environmentObject(settings)
        }
    }
}

// MARK: - The tutorial

/// One real hand with prepared cards (`Tutorial.lessonState`), 7 steps, one idea each. It is drawn with the same parts as the real
/// table, so that nothing looks different when she plays. A dimmed backdrop with a spotlight, one sentence, `Devam` and `Geç`.
/// Every step waits for the real gesture; nothing plays for her.
struct TutorialView: View {
    @EnvironmentObject var settings: AppSettings
    let onFinish: (TutorialOutcome) -> Void

    private let stepCount = 7

    @State private var game: GameState?
    @State private var step = 1
    /// She has done what this step asks for.
    @State private var stepDone = false
    @StateObject private var arrange = HandArrangeState()
    /// Her opening, once the cards are arranged.
    @State private var opening: [[Int]] = []
    @State private var showTray = false
    @State private var selectedID: Int?
    @State private var finished = false
    /// The table is measured again when the letters change their size (`Theme.letters`).
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GeometryReader { geo in
            ZStack {
                FeltBackground()
                if let g = game {
                    // Laid out on a larger canvas and drawn smaller on a small phone, like the real table (`GameScreen.tableScale`).
                    let _ = typeSize
                    let scale = Self.scale(height: geo.size.height)
                    let canvas = CGSize(width: geo.size.width / scale, height: geo.size.height / scale)
                    table(g, width: max(240, min(canvas.width, pt(560)) - 2 * Theme.M.gutter))
                        .environment(\.fingerHeight, Theme.M.finger / scale)
                        .frame(width: canvas.width, height: canvas.height, alignment: .top)
                        .scaleEffect(scale, anchor: .top)
                        .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
                }
                if finished { finishPanel }
            }
        }
        .overlayPreferenceValue(TutorialTargetKey.self) { anchors in spotlight(anchors) }
        .animation(Theme.anim(0.25), value: step)
        .animation(Theme.anim(0.25), value: stepDone)
        .onAppear(perform: setup)
        .whiteClock()
    }

    /// The most room is needed when her cards lie in three rows: she has arranged them.
    private static func scale(height: CGFloat) -> CGFloat {
        min(1, max(0.6, height / pt(620 + 170 * Theme.letters)))
    }

    private func setup() {
        guard game == nil else { return }
        let g = Tutorial.lessonState(playerName: L("common.you"), botNames: ["Ayşe", "Mehmet", "Zeynep"])
        game = g
        arrange.reset(hand: g.players[0].hand)
        #if DEBUG
        playForPhotograph()
        #endif
    }

    // MARK: Table

    private func table(_ g: GameState, width: CGFloat) -> some View {
        let me = g.players[0]
        let selected = me.hand.first { $0.id == selectedID }
        // As at the real table: the tray takes the place of everything above her cards.
        let tray = showTray && !me.opened
        return VStack(spacing: Theme.M.m) {
            Text(L("game.goal", L10n.contractPhrase(g.contract)))
                .font(Theme.bodyStrong)
                .foregroundStyle(Theme.onFelt)
                .multilineTextAlignment(.center)
                .lineLimit(2).minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: pt(36))
                .tutorialTarget(.goal)
            middle(g, me: me, tray: tray)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if !tray {
                banner(me: me, selected: selected)
                stageButton(selected: selected)
            }
            // A place is kept free for the card she draws, so no other card moves. The drawn card gets a frame.
            HandView(hand: me.hand, arrange: arrange, room: me.hand.count + (g.phase == .draw ? 1 : 0), containerWidth: width,
                     cardW: pt(92), selectedID: selectedID, trayIDs: tray ? Set(opening.flatMap { $0 }) : [],
                     hintIDs: step == 3 && stepDone ? Set(me.hand.suffix(1).map { $0.id }) : [], onTap: tap)
                .tutorialTarget(.hand)
        }
        .padding(.vertical, Theme.M.s)
        .frame(width: width)
    }

    /// The piles, then the opening tray, then her groups on the table.
    @ViewBuilder
    private func middle(_ g: GameState, me: PlayerState, tray: Bool) -> some View {
        if me.opened {
            groups(g.melds, title: L("table.mine"), ink: Theme.onFelt)
                .tutorialTarget(.tray)
        } else if tray {
            VStack(alignment: .leading, spacing: Theme.M.s) {
                groups(trayGroups(g, hand: me.hand), title: L("tray.title"), ink: Theme.ink)
                // Only once it can be used: there is never a dead button on the screen.
                if step == 6 {
                    Button { putOnTable() } label: { Text(L("tray.put")) }
                        .buttonStyle(ReadyButtonStyle())
                }
            }
            .padding(Theme.M.m)
            .panelBackground()
            .tutorialTarget(.tray)
        } else if step > 3 {
            PileStrip(deckCount: g.deck.count, top: g.discard.last, detail: " ")
                .frame(height: pt(76))
        } else {
            let canDraw = step == 3 && !stepDone
            let top = g.discard.last
            HStack(spacing: Theme.M.s) {
                PileTile(card: .hidden, faceDown: true, title: L("game.drawDeck"), detail: L("game.drawDeckCount", g.deck.count),
                         enabled: canDraw, spot: .deck) { draw(.drawDeck) }
                PileTile(card: top, title: top.map { L("game.drawDiscard", $0.label) } ?? L("game.pileEmpty"),
                         enabled: canDraw && top != nil, spot: .discard) { draw(.drawDiscard) }
            }
            .frame(height: pt(190))
            .tutorialTarget(.piles)
        }
    }

    private func groups(_ melds: [Meld], title: String, ink: Color) -> some View {
        VStack(alignment: .leading, spacing: Theme.M.s) {
            Text(title).font(Theme.bodyStrong).foregroundStyle(ink)
            FlowLayout(spacing: Theme.M.s) { ForEach(melds) { MeldView($0, width: pt(56)) } }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func trayGroups(_ g: GameState, hand: [Card]) -> [Meld] {
        opening.enumerated().compactMap { i, ids in
            Meld.make(from: ids.compactMap { id in hand.first { $0.id == id } }, allowJokers: false, config: g.config, id: i)
        }
    }

    // MARK: Coach banner and the button below it

    private func banner(me: PlayerState, selected: Card?) -> some View {
        let ready = !opening.isEmpty && !me.opened
        let text: String
        if me.opened {
            text = selected.map { L("coach.discardConfirm", $0.label) } ?? L("coach.discardPrompt")
        } else if ready {
            text = L("coach.openReady")
        } else {
            text = L(step > 3 || step == 3 && stepDone ? "coach.arrange" : "coach.yourTurnDraw")
        }
        // The banner is what step 5 is about.
        let action: (() -> Void)? = ready && step == 5 ? { Feedback.tap(); advance() } : nil
        return CoachBanner(text: text, myTurn: true, tone: ready ? .ready : .info,
                           step: me.opened ? 2 : (step < 3 || step == 3 && !stepDone ? 0 : 1),
                           actionable: action != nil, onTap: action)
            .frame(height: pt(104 * Theme.letters).rounded())
            .tutorialTarget(.banner)
    }

    /// The next button is always in the same place; what cannot be done yet is quiet, never faded.
    private func stageButton(selected: Card?) -> some View {
        Group {
            if step == stepCount, let card = selected {
                Button { discard(card) } label: { Text(L("game.discardCard", card.label)) }
                    .buttonStyle(PrimaryButtonStyle())
            } else if step == 4 && !stepDone {
                Button { autoArrange() } label: { Text(L("hand.autoArrange")) }
                    .buttonStyle(PrimaryButtonStyle())
            } else {
                Text(L(step == stepCount ? "game.step.discard" : "hand.autoArrange"))
                    .font(Theme.buttonLarge)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .padding(.horizontal, Theme.M.l)
                    .frame(maxWidth: .infinity, minHeight: Theme.M.buttonPrimary)
                    .background(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous)
                        .fill(Theme.canvasDeep))
            }
        }
        .tutorialTarget(.stage)
    }

    // MARK: What she does

    private func tap(_ id: Int) {
        guard step == 1 || step == stepCount else { return }
        Feedback.tap()
        selectedID = selectedID == id ? nil : id
    }

    private func draw(_ action: Action) {
        guard step == 3, !stepDone, var g = game, (try? g.apply(action, by: 0)) != nil else { return }
        game = g
        arrange.sync(hand: g.players[0].hand)
        Sound.slide.play()
        stepDone = true
    }

    private func autoArrange() {
        guard step == 4, !stepDone, let g = game else { return }
        let hand = g.players[0].hand
        opening = (Solver.findOpening(hand: hand, contract: g.contract, config: g.config) ?? []).map { $0.map { $0.id } }
        arrange.autoArrange(hand: hand, contract: g.contract, config: g.config)
        Sound.slide.play()
        stepDone = true
    }

    private func putOnTable() {
        guard step == 6, !stepDone, var g = game, (try? g.apply(.open(groups: opening, discard: nil), by: 0)) != nil else { return }
        game = g
        showTray = false
        Sound.opened.play()
        stepDone = true
    }

    private func discard(_ card: Card) {
        guard step == stepCount, var g = game, (try? g.apply(.discard(card: card.id), by: 0)) != nil else { return }
        game = g
        Sound.place.play()
        settings.hasSeenTutorial = true
        withAnimation(Theme.anim()) { finished = true }
    }

    private func advance() {
        selectedID = nil
        stepDone = false
        if step == 5 { showTray = true }
        step += 1
    }

    private func skip() {
        settings.hasSeenTutorial = true
        onFinish(.skipped)
    }

    #if DEBUG
    /// Photographs (`ScreenshotMode`): plays the lesson up to the step that is asked for.
    private func playForPhotograph() {
        guard let goal = ScreenshotMode.lesson else { return }
        Task { @MainActor in
            while step < goal.step || goal.done && !stepDone {
                try? await Task.sleep(nanoseconds: 200_000_000)
                switch step {
                case 3: draw(.drawDeck)
                case 4: autoArrange()
                case 6: putOnTable()
                default: break
                }
                if step < goal.step { advance() }
            }
        }
    }
    #endif

    // MARK: Spotlight and bubble

    /// What to touch, and once she has done it, what came of it.
    private var targets: [TutorialTarget] {
        switch step {
        case 1: return [.hand]
        case 2: return [.goal]
        case 3: return stepDone ? [.hand] : [.piles]
        case 4: return stepDone ? [.hand] : [.stage]
        case 5: return [.banner]
        case 6: return [.tray]
        default: return [.hand, .stage]
        }
    }

    @ViewBuilder private func spotlight(_ anchors: [TutorialTarget: Anchor<CGRect>]) -> some View {
        if game != nil && !finished {
            GeometryReader { geo in
                let hole = targets
                    .compactMap { anchors[$0].map { geo[$0] } }
                    .reduce(CGRect.null) { $0.union($1) }
                let padded = hole.isNull ? CGRect.zero : hole.insetBy(dx: -10, dy: -10)
                let bubbleAtTop = !hole.isNull && hole.midY > geo.size.height * 0.5
                ZStack {
                    if !hole.isNull {
                        Path { p in
                            p.addRect(CGRect(origin: .zero, size: geo.size))
                            p.addRoundedRect(in: padded, cornerSize: CGSize(width: pt(22), height: pt(22)))
                        }
                        .fill(Color.black.opacity(0.66), style: FillStyle(eoFill: true))
                        .allowsHitTesting(false)

                        RoundedRectangle(cornerRadius: pt(22), style: .continuous)
                            .stroke(Theme.accent, lineWidth: 4)
                            .frame(width: padded.width, height: padded.height)
                            .position(x: padded.midX, y: padded.midY)
                            .allowsHitTesting(false)
                    }
                    VStack(spacing: 0) {
                        if bubbleAtTop {
                            bubble.padding(.top, max(geo.safeAreaInsets.top, Self.windowInsets.top) + Theme.M.s)
                            Spacer(minLength: 0)
                        } else {
                            Spacer(minLength: 0)
                            bubble.padding(.bottom, max(geo.safeAreaInsets.bottom, Self.windowInsets.bottom) + Theme.M.s)
                        }
                    }
                    .padding(.horizontal, Theme.M.gutter)
                    .frame(maxWidth: pt(560) + 2 * Theme.M.gutter)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .ignoresSafeArea()
        }
    }

    /// The real safe-area insets of the screen. Inside the full-screen spotlight overlay (which ignores the safe area)
    /// `GeometryProxy.safeAreaInsets` can read 0, which put the coach card under the status bar and the clock.
    private static var windowInsets: UIEdgeInsets {
        UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first?.keyWindow?.safeAreaInsets ?? .zero
    }

    /// Steps 1, 2 and 5 only show something. Without a way forward from the start she would see nothing but "skip the
    /// lesson"; every other step says exactly what to tap, and goes on once she has done it.
    private var canContinue: Bool { [1, 2, 5].contains(step) || stepDone }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: Theme.M.m) {
            Text("\(step) / \(stepCount)")
                .font(Theme.label)
                .foregroundStyle(Theme.inkSoft)
                .accessibilityHidden(true)
            Text(L(stepDone ? "tutorial.step\(step).done" : "tutorial.step\(step)"))
                .font(Theme.body)
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if canContinue && step < stepCount {
                Button { advance() } label: { Text(L("common.next")) }
                    .buttonStyle(PrimaryButtonStyle())
            }
            Button { skip() } label: { Text(L("common.skip")) }
                .buttonStyle(QuietButtonStyle())
        }
        .padding(Theme.M.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusPanel, style: .continuous).fill(Theme.surface)
            .shadow(color: .black.opacity(0.3), radius: 10, y: 4))
        .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusPanel, style: .continuous)
            .strokeBorder(Theme.accent, lineWidth: 3))
    }

    // MARK: Last screen

    private var finishPanel: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            VStack(spacing: Theme.M.xl) {
                Spacer(minLength: 0)
                LogoView(size: pt(120))
                Text(L("tutorial.done"))
                    .font(Theme.display(40))
                    .foregroundStyle(Theme.primary)
                    .multilineTextAlignment(.center)
                Text(L("app.tagline")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                Spacer(minLength: 0)
                VStack(spacing: Theme.M.m) {
                    Button { onFinish(.startReal) } label: { Text(L("tutorial.playReal")) }
                        .buttonStyle(PrimaryButtonStyle())
                    Button { onFinish(.closed) } label: { Text(L("common.close")) }
                        .buttonStyle(QuietButtonStyle())
                }
            }
            .padding(.horizontal, Theme.M.gutter)
            .padding(.vertical, Theme.M.xl)
            .frame(maxWidth: pt(520))
        }
    }
}
