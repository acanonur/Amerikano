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

/// A real hand on a scripted deal (`Tutorial.scriptedState`), 7 steps, one idea each. A dimmed backdrop with a
/// spotlight, one sentence, `Devam` and `Geç`. Every step waits for the real gesture; nothing plays for her.
struct TutorialView: View {
    @EnvironmentObject var settings: AppSettings
    let onFinish: (TutorialOutcome) -> Void

    private let stepCount = 7

    @State private var game: GameState?
    @State private var step = 1
    @State private var stepDone = false
    @State private var order: [Int] = []
    @State private var drawn = false
    @State private var newCardID: Int?
    @State private var opening: [[Int]] = []
    @State private var arranged = false
    @State private var showTray = false
    @State private var opened = false
    @State private var selectedID: Int?
    @State private var finished = false
    @State private var dragID: Int?
    @State private var dragOffset: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Theme.feltGradient.ignoresSafeArea()
                if let g = game { table(g, geo) }
                if finished { finishPanel }
            }
        }
        .overlayPreferenceValue(TutorialTargetKey.self) { anchors in spotlight(anchors) }
        .animation(Theme.anim(0.25), value: step)
        .onAppear(perform: setup)
    }

    // MARK: Setup

    private func setup() {
        guard game == nil else { return }
        var g = Tutorial.scriptedState(playerName: L("common.you"), botNames: ["Ayşe", "Mehmet", "Zeynep"])
        g.current = 0
        g.phase = .draw
        // The scripted turn must be one where opening is allowed right after the draw.
        if g.players[0].turnsTaken < 1 { g.players[0].turnsTaken = 1 }
        game = g
        order = g.players[0].hand.map { $0.id }
    }

    // MARK: Table

    private func handCards(_ g: GameState) -> [Card] {
        let byID = Dictionary(uniqueKeysWithValues: g.players[0].hand.map { ($0.id, $0) })
        return order.compactMap { byID[$0] }
    }

    private func table(_ g: GameState, _ geo: GeometryProxy) -> some View {
        let compact = geo.size.height < 760
        let perRow = compact ? 7 : 5
        let gap: CGFloat = 6
        let availW = min(geo.size.width, 560) - 2 * Theme.M.gutter
        let cardW = min(96, (availW - CGFloat(perRow - 1) * gap) / CGFloat(perRow))
        return VStack(spacing: compact ? 8 : 12) {
            Text(L("game.goal", L10n.contractPhrase(g.contract)))
                .font(Theme.bodyStrong)
                .foregroundStyle(Theme.onFelt)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, Theme.M.xs)
                .tutorialTarget(.goal)

            middle(g, compact: compact, availW: availW)
            banner(g)
            Spacer(minLength: 0)
            stageButton(g)
            handGrid(handCards(g), width: cardW, perRow: perRow, gap: gap)
                .tutorialTarget(.hand)
        }
        .padding(.horizontal, Theme.M.gutter)
        .padding(.vertical, Theme.M.s)
        .frame(maxWidth: pt(560))
        .frame(maxWidth: .infinity)
    }

    // MARK: Middle area: piles, then the opening tray, then the groups on the table

    @ViewBuilder private func middle(_ g: GameState, compact: Bool, availW: CGFloat) -> some View {
        if opened {
            VStack(alignment: .leading, spacing: Theme.M.s) {
                Text(L("table.mine")).font(Theme.label).foregroundStyle(Theme.onFelt)
                FlowLayout(spacing: Theme.M.m) {
                    ForEach(g.melds) { MeldView($0, width: compact ? 40 : 48, showCaption: false) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else if showTray {
            trayView(g, availW: availW)
        } else {
            pilesView(g, compact: compact)
        }
    }

    private func pilesView(_ g: GameState, compact: Bool) -> some View {
        let top = g.discard.last ?? Card.hidden
        let canDraw = step == 3 && !drawn
        return HStack(alignment: .top, spacing: Theme.M.xl) {
            pileButton(Card.hidden, faceDown: true, label: L("game.drawDeck"), compact: compact, enabled: canDraw) {
                draw(.drawDeck)
            }
            pileButton(top, faceDown: false, label: L("game.drawDiscard", L10n.cardName(top)), compact: compact, enabled: canDraw) {
                draw(.drawDiscard)
            }
        }
        .frame(maxWidth: .infinity)
        .tutorialTarget(.piles)
    }

    private func pileButton(_ card: Card, faceDown: Bool, label: String, compact: Bool, enabled: Bool,
                            action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: Theme.M.xs) {
                CardView(card, width: compact ? 60 : 76, faceDown: faceDown)
                Text(label)
                    .font(Theme.label)
                    .foregroundStyle(Theme.onFelt)
                    .multilineTextAlignment(.center)
                    .frame(width: pt(150))
            }
            .frame(minHeight: Theme.M.minTap)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }

    private func trayView(_ g: GameState, availW: CGFloat) -> some View {
        let byID = Dictionary(uniqueKeysWithValues: g.players[0].hand.map { ($0.id, $0) })
        return VStack(alignment: .leading, spacing: Theme.M.s) {
            Text(L("tray.title")).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
            FlowLayout(spacing: Theme.M.s) {
                ForEach(opening.indices, id: \.self) { i in
                    let cards = opening[i].compactMap { byID[$0] }
                    VStack(spacing: Theme.M.xs) {
                        HStack(spacing: pt(4)) { ForEach(cards) { CardView($0, width: pt(48), inTray: true) } }
                        if let m = Meld.make(from: cards, allowJokers: true, config: g.config) {
                            Text(L("tray.ok", L10n.groupName(kind: m.kind, size: cards.count)))
                                .font(Theme.label).foregroundStyle(Theme.success)
                        }
                    }
                }
            }
            // Shown only once it can actually be used: no dead button ever sits on screen.
            if step == 6 && !opened {
                Button { putOnTable() } label: { Text(L("tray.put")) }
                    .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(Theme.M.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelBackground()
        .tutorialTarget(.tray)
    }

    // MARK: Coach banner and stage button

    private func banner(_ g: GameState) -> some View {
        let ready = arranged && !opened && !opening.isEmpty
        let selected = handCards(g).first { $0.id == selectedID }
        let text: String
        if opened {
            text = selected != nil ? L("coach.discardConfirm", L10n.cardName(selected!)) : L("coach.opened")
        } else if step >= 7 {
            text = selected != nil ? L("coach.discardConfirm", L10n.cardName(selected!)) : L("coach.discardPrompt")
        } else if ready { text = L("coach.openReady") }
        else if drawn { text = L("coach.arrange") }
        else { text = L("coach.yourTurnDraw") }
        return VStack(spacing: Theme.M.s) {
            Text(text)
                .font(Theme.headline)
                .foregroundStyle(ready ? Theme.onAccent : Theme.ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if ready && !showTray && step == 5 {
                Button {
                    Feedback.tap()
                    showTray = true
                    stepDone = true
                } label: { Text(L("game.showOpening")) }
                .buttonStyle(PrimaryButtonStyle())
            }
        }
        .padding(Theme.M.m)
        .frame(maxWidth: .infinity, minHeight: Theme.M.coachBanner)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusPanel, style: .continuous)
            .fill(ready ? Theme.accent : Theme.surface))
        .tutorialTarget(.banner)
        .accessibilityElement(children: .contain)
    }

    @ViewBuilder
    private func stageButton(_ g: GameState) -> some View {
        let selected = handCards(g).first { $0.id == selectedID }
        let discarding = opened || step >= 7
        let enabled = discarding ? (selected != nil && step == 7) : (step == 4 && !stepDone)
        let title = discarding
            ? (selected.map { L("game.discardCard", L10n.cardName($0)) } ?? L("game.step.discard"))
            : L("hand.autoArrange")
        Group {
            if enabled {
                Button { if discarding { discardSelected() } else { autoArrange() } } label: { Text(title) }
                    .buttonStyle(PrimaryButtonStyle())
            } else {
                // Never faded: a step she cannot take yet is drawn quiet, full contrast.
                Text(title)
                    .font(Theme.buttonLarge)
                    .foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.85)
                    .padding(.horizontal, Theme.M.l)
                    .frame(maxWidth: .infinity, minHeight: Theme.M.buttonPrimary)
                    .background(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous)
                        .fill(Theme.canvasDeep))
            }
        }
        .tutorialTarget(.stage)
    }

    // MARK: Hand

    private func handGrid(_ hand: [Card], width: CGFloat, perRow: Int, gap: CGFloat) -> some View {
        let rows = stride(from: 0, to: hand.count, by: perRow).map { Array(hand[$0..<min($0 + perRow, hand.count)]) }
        let openingIDs = Set(opening.flatMap { $0 })
        return VStack(spacing: gap) {
            ForEach(rows.indices, id: \.self) { r in
                HStack(spacing: gap) {
                    ForEach(rows[r]) { c in
                        let index = r * perRow + (rows[r].firstIndex { $0.id == c.id } ?? 0)
                        let dragging = dragID == c.id
                        CardView(c, width: width, selected: selectedID == c.id, isNew: newCardID == c.id)
                            .overlay {
                                if arranged && !opened && openingIDs.contains(c.id) {
                                    RoundedRectangle(cornerRadius: width * 0.13, style: .continuous)
                                        .strokeBorder(Theme.accent, lineWidth: 4)
                                }
                            }
                            .offset(dragging ? dragOffset : .zero)
                            .zIndex(dragging ? 10 : 0)
                            .onTapGesture { tap(c) }
                            .gesture(DragGesture(minimumDistance: 12)
                                .onChanged { dragID = c.id; dragOffset = $0.translation }
                                .onEnded { endDrag($0.translation, index: index, width: width, perRow: perRow, gap: gap) })
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private func endDrag(_ t: CGSize, index: Int, width: CGFloat, perRow: Int, gap: CGFloat) {
        let dx = Int((t.width / (width + gap)).rounded())
        let dy = Int((t.height / (width * 1.42 + gap)).rounded())
        let target = max(0, min(order.count - 1, index + dx + dy * perRow))
        withAnimation(Theme.anim(0.2)) {
            dragID = nil
            dragOffset = .zero
            if target != index, order.indices.contains(index) {
                let id = order.remove(at: index)
                order.insert(id, at: target)
            }
        }
        if target != index {
            Feedback.tap()
            if step == 1 { stepDone = true }
        }
    }

    private func tap(_ c: Card) {
        guard step == 1 || step == 7 else { return }
        Feedback.tap()
        selectedID = (selectedID == c.id) ? nil : c.id
        if step == 1 { stepDone = true }
    }

    // MARK: Gestures that drive the script

    private func draw(_ action: Action) {
        guard step == 3, !drawn, var g = game else { return }
        let before = Set(g.players[0].hand.map { $0.id })
        guard (try? g.apply(action, by: 0)) != nil else { return }
        ensureOpenable(&g)
        game = g
        drawn = true
        if let n = g.players[0].hand.first(where: { !before.contains($0.id) }) {
            newCardID = n.id
            order.append(n.id)
        }
        // The card she sees may have been swapped by ensureOpenable; keep the order list in step with the hand.
        let ids = Set(g.players[0].hand.map { $0.id })
        order = order.filter { ids.contains($0) }
        for c in g.players[0].hand where !order.contains(c.id) { order.append(c.id); newCardID = c.id }
        Sound.slide.play()
        stepDone = true
    }

    /// The practice hand must be finishable whichever pile she draws from: if the drawn card does not complete the
    /// opening, quietly swap it for one that does (she never saw the face of the pile card).
    private func ensureOpenable(_ g: inout GameState) {
        func opens(_ hand: [Card]) -> Bool {
            Solver.findOpening(hand: hand, contract: g.contract, config: g.config) != nil
        }
        let hand = g.players[0].hand
        guard let drawnCard = hand.last, !opens(hand) else { return }
        for (i, candidate) in g.deck.enumerated().reversed().prefix(60) {
            var trial = hand
            trial[trial.count - 1] = candidate
            if opens(trial) {
                g.players[0].hand = trial
                g.deck[i] = drawnCard
                return
            }
        }
    }

    private func autoArrange() {
        guard step == 4, !stepDone, let g = game else { return }
        let hand = g.players[0].hand
        let groups = Solver.findOpening(hand: hand, contract: g.contract, config: g.config) ?? []
        opening = groups.map { $0.map { $0.id } }
        let used = Set(opening.flatMap { $0 })
        let rest = hand.filter { !used.contains($0.id) }
            .sorted { ($0.rank, $0.suit?.rawValue ?? 9) < ($1.rank, $1.suit?.rawValue ?? 9) }
        withAnimation(Theme.anim()) { order = opening.flatMap { $0 } + rest.map { $0.id } }
        newCardID = nil
        arranged = true
        Sound.slide.play()
        stepDone = true
    }

    private func putOnTable() {
        guard step == 6, !opened, var g = game else { return }
        guard (try? g.apply(.open(groups: opening, discard: nil), by: 0)) != nil else { return }
        game = g
        let ids = Set(g.players[0].hand.map { $0.id })
        order = order.filter { ids.contains($0) }
        opened = true
        showTray = false
        Sound.opened.play()
        stepDone = true
    }

    private func discardSelected() {
        guard step == 7, let id = selectedID, var g = game else { return }
        guard (try? g.apply(.discard(card: id), by: 0)) != nil else { return }
        game = g
        Sound.place.play()
        settings.hasSeenTutorial = true
        withAnimation(Theme.anim()) { finished = true }
    }

    private func advance() {
        selectedID = nil
        stepDone = false
        if step == 4 && opening.isEmpty { step = 7 } else { step += 1 }
    }

    private func skip() {
        settings.hasSeenTutorial = true
        onFinish(.skipped)
    }

    // MARK: Spotlight and bubble

    private func targets(for step: Int) -> [TutorialTarget] {
        switch step {
        case 1: return [.hand]
        case 2: return [.goal]
        case 3: return [.piles]
        case 4: return [.stage]
        case 5: return [.banner]
        case 6: return [.tray]
        default: return [.hand, .stage]
        }
    }

    @ViewBuilder private func spotlight(_ anchors: [TutorialTarget: Anchor<CGRect>]) -> some View {
        if game != nil && !finished {
            GeometryReader { geo in
                let hole = targets(for: step)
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

    private var canContinue: Bool { step == 2 || stepDone }

    private var bubble: some View {
        VStack(alignment: .leading, spacing: Theme.M.m) {
            Text("\(step) / \(stepCount)")
                .font(Theme.label)
                .foregroundStyle(Theme.inkSoft)
                .accessibilityHidden(true)
            Text(L("tutorial.step\(step)"))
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
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusPanel, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusPanel, style: .continuous)
            .strokeBorder(Theme.accent, lineWidth: 3))
        .shadow(color: .black.opacity(0.3), radius: 10, y: 4)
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
