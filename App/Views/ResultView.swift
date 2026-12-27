import SwiftUI
import AmerikanoCore

/// End of hand / end of game: a paper panel over the table. Who finished, what this hand cost everybody, how the game
/// stands now and what the next hand asks for. Nothing advances by itself.
struct ResultView: View {
    let state: GameState
    let mySeat: Int
    let isHost: Bool
    let onNext: () -> Void
    let onScoreboard: () -> Void
    let onHome: () -> Void
    var onReplay: (() -> Void)? = nil
    /// "Bir El Daha": the same players, the same scores, one more hand. Only against the computer.
    var onExtraHand: (() -> Void)? = nil

    private var over: Bool { state.phase == .gameOver }
    private var iWon: Bool {
        over ? state.standings.first?.id == mySeat : state.lastResult?.winnerSeat == mySeat
    }

    var body: some View {
        ScrollViewReader { page in
            panel
                // On a small phone with large letters her own row could be out of sight.
                .onAppear { DispatchQueue.main.async { page.scrollTo(rowID(mySeat)) } }
                .readFirst()
        }
    }

    private var panel: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            if iWon { Celebration() }
            // On a screen that is too low (five at the table on a small phone) it gets `tight`: one line for the title, and the way
            // to the scoreboard beside the main button, so that everybody's points are in sight. It scrolls only where even that is
            // too high.
            ViewThatFits(in: .vertical) {
                paper(tight: false) { content(tight: false) }
                paper(tight: true) { content(tight: true) }
                paper(tight: false) { HuggingScroll { content(tight: false) } }
            }
            .padding(Theme.M.m)
        }
    }

    private func paper<Rows: View>(tight: Bool, @ViewBuilder _ rows: () -> Rows) -> some View {
        VStack(spacing: Theme.M.l) {
            rows()
            buttons(tight: tight)
        }
        .padding(Theme.M.l)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusTray, style: .continuous).fill(Theme.surface))
        .frame(maxWidth: pt(560))
    }

    private func content(tight: Bool) -> some View {
        VStack(alignment: .leading, spacing: Theme.M.m) {
            if over { gameOver(tight: tight) } else { handOver(tight: tight) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: End of hand

    @ViewBuilder
    private func handOver(tight: Bool) -> some View {
        if let r = state.lastResult {
            headline(title: L("result.handOver"), text: winnerText(r), person: r.winnerSeat, trophy: false, tight: tight)
            if let m = ScoreText.multiplier(state: state, result: r) {
                chip(m, tight: tight)
            } else if ScoreText.deckRanOut(r) {
                Text(L("result.deckEmpty")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                    .lineLimit(tight ? 1 : 2).minimumScaleFactor(0.7)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: pt(6)) {
                columns([L("result.thisHand"), L("score.total")])
                ForEach(state.standings) { p in
                    let leads = p.id == state.standings.first?.id
                    let penalty = p.id != r.winnerSeat && !p.opened && state.config.notOpenedPenalty > 0
                    row(p, numbers: [L("result.plus", points(p, r)), "\(p.totalScore)"],
                        note: penalty ? L("result.notOpened", state.config.notOpenedPenalty) : (leads ? L("result.leads") : nil),
                        warning: penalty, leader: leads, tight: tight)
                }
            }
            if nextHand == nil {
                Text(L("result.lastHandDone")).font(Theme.body).foregroundStyle(Theme.inkSoft)
            }
        }
    }

    /// "3. el · 3 üçlü seri": stands on the button that starts it, so it is in sight on the smallest phone too.
    private var nextHand: String? {
        let i = state.handIndex + 1
        return state.contracts.indices.contains(i) ? L("common.handDetail", i + 1, L10n.contractPhrase(state.contracts[i])) : nil
    }

    private func winnerText(_ r: HandResult) -> String {
        guard let w = r.winnerSeat else { return L("result.draw") }
        return ScoreText.winner(state.players[w], r, mySeat: mySeat)
    }

    private func points(_ p: PlayerState, _ r: HandResult) -> Int { r.points.indices.contains(p.id) ? r.points[p.id] : 0 }

    /// Tight: in one line if it fits, otherwise in two. Never in tiny letters, and never cut.
    @ViewBuilder
    private func chip(_ text: String, tight: Bool) -> some View {
        if tight {
            ViewThatFits(in: .horizontal) {
                gold(Text(text).font(Theme.bodyStrong).lineLimit(1))
                gold(Text(text).font(Theme.label).lineLimit(1))
                gold(Text(text.replacingOccurrences(of: " — ", with: " —\n")).font(Theme.bodyStrong).lineLimit(2).minimumScaleFactor(0.7))
            }
        } else {
            gold(Text(text).font(Theme.bodyStrong))
        }
    }

    private func gold<Words: View>(_ words: Words) -> some View {
        words.foregroundStyle(Theme.onAccent)
            .padding(.horizontal, Theme.M.m).padding(.vertical, pt(8))
            .background(Capsule().fill(Theme.accent))
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: End of game

    @ViewBuilder
    private func gameOver(tight: Bool) -> some View {
        let ranking = state.standings
        if let first = ranking.first {
            headline(title: L("result.gameOver"),
                     text: first.id == mySeat ? L("result.championYou") : L("result.champion", first.name),
                     person: first.id, trophy: true, tight: tight)
        }
        VStack(spacing: pt(6)) {
            columns([L("score.total")], hint: L("result.lowestWins"))
            ForEach(Array(ranking.enumerated()), id: \.element.id) { i, p in
                row(p, numbers: ["\(p.totalScore)"], note: L("result.handsWon", p.handsWon), leader: i == 0, place: i + 1, tight: tight)
            }
        }
    }

    // MARK: Pieces

    private func headline(title: String, text: String, person: Int?, trophy: Bool, tight: Bool) -> some View {
        HStack(spacing: Theme.M.m) {
            if trophy {
                Image(systemName: "trophy.fill").font(.system(size: pt(44))).foregroundStyle(Theme.accent)
                    .accessibilityHidden(true)
            } else if let person {
                Avatar(player: state.players[person], size: pt(52))
            }
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(Theme.body).foregroundStyle(Theme.inkSoft)
                Text(text).font(Theme.title).foregroundStyle(Theme.ink)
                    .lineLimit(tight ? 1 : 2).minimumScaleFactor(tight ? 0.6 : 0.75)
                    .accessibilityAddTraits(.isHeader)
            }
        }
    }

    private var numberWidth: CGFloat { pt(64) }
    private func rowID(_ seat: Int) -> String { "row \(seat)" }

    /// What the numbers mean. `hint`: a word about them, at the left where there is room for it.
    private func columns(_ titles: [String], hint: String? = nil) -> some View {
        HStack(spacing: Theme.M.s) {
            Text(hint ?? "").font(Theme.body).frame(maxWidth: .infinity, alignment: .leading).notRead(when: hint == nil)
            ForEach(titles, id: \.self) { t in
                Text(t).font(Theme.label).frame(width: numberWidth, alignment: .trailing).accessibilityHidden(true)
            }
        }
        .foregroundStyle(Theme.inkSoft)
        .lineLimit(1).minimumScaleFactor(0.7)
        .padding(.trailing, Theme.M.s)
    }

    /// One player: place, badge, name with a short note, and the points. The last number is the one that counts.
    private func row(_ p: PlayerState, numbers: [String], note: String?, warning: Bool = false, leader: Bool, place: Int? = nil,
                     tight: Bool) -> some View {
        HStack(spacing: Theme.M.s) {
            if let place { Text("\(place).").font(Theme.number).fixedSize().frame(minWidth: pt(26), alignment: .leading) }
            Avatar(player: p, size: pt(34))
            VStack(alignment: .leading, spacing: 0) {
                Text(ScoreText.name(p, mySeat: mySeat)).font(Theme.bodyStrong).lineLimit(1).minimumScaleFactor(0.7)
                if let note {
                    // Always one line: then all rows are in sight on a small phone, hers too.
                    Text(note).font(Theme.small).foregroundStyle(leader ? Theme.onAccent : (warning ? Theme.warning : Theme.inkSoft))
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .padding(.vertical, tight ? 0 : pt(2))
            Spacer(minLength: 0)
            ForEach(Array(numbers.enumerated()), id: \.offset) { i, n in
                Text(n).font(i == numbers.count - 1 ? Theme.number.weight(.bold) : Theme.number)
                    .lineLimit(1).minimumScaleFactor(0.7)
                    .frame(width: numberWidth, alignment: .trailing)
            }
        }
        .foregroundStyle(leader ? Theme.onAccent : Theme.ink)
        .padding(.horizontal, Theme.M.s)
        .frame(minHeight: pt(tight ? 46 : 50))
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous)
            .fill(leader ? Theme.accent : Theme.canvas))
        .id(rowID(p.id))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(([place.map { "\($0)." }, ScoreText.name(p, mySeat: mySeat), note].compactMap { $0 }
                             + (over ? [L("score.total") + " " + numbers[0]]
                                     : [L("result.thisHand") + " " + numbers[0], L("score.total") + " " + numbers[1]])).joined(separator: ", "))
    }

    // MARK: Buttons (no auto-advance, ever)

    @ViewBuilder
    private func buttons(tight: Bool) -> some View {
        let beside = tight && (over || isHost)          // the sentence for those who wait needs the whole width
        VStack(spacing: Theme.M.s) {
            if over, let onExtraHand {
                main(L("result.extraHand"), beside: beside, action: onExtraHand)
                HStack(spacing: Theme.M.s) {
                    if let onReplay { Button(L("result.playAgain"), action: onReplay).buttonStyle(SecondaryButtonStyle(fills: true, side: Theme.M.s)) }
                    Button(L("result.home"), action: onHome).buttonStyle(SecondaryButtonStyle(fills: true, side: Theme.M.s))
                }
                .fixedSize(horizontal: false, vertical: true)          // both as high as the higher one
            } else if over {
                main(L("result.home"), beside: beside, action: onHome)
            } else if isHost {
                main(nextHand == nil ? L("result.finish") : L("result.next"), detail: nextHand, beside: beside, action: onNext)
            } else {
                VStack(spacing: 2) {
                    Text(L("result.waitHost")).font(Theme.bodyStrong)
                    if let nextHand, !tight { Text(nextHand).font(Theme.label) }
                }
                .foregroundStyle(Theme.ink)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: Theme.M.buttonPrimary)
            }
            if !beside { Button(L("game.scoreboard"), action: onScoreboard).buttonStyle(QuietButtonStyle()) }
        }
    }

    /// The main button. In the tight version the way to the scoreboard is beside it instead of below; there the words get smaller, but
    /// none is broken or cut: a text may have as many lines as it has words, and the detail two when one is not enough.
    @ViewBuilder
    private func main(_ title: String, detail: String? = nil, beside: Bool, action: @escaping () -> Void) -> some View {
        if beside {
            let scores = L("game.scoreboard")
            Beside(share: 0.4, gap: Theme.M.s) {
                Button(action: onScoreboard) {
                    Text(scores).lineLimit(scores.contains(" ") ? 2 : 1).minimumScaleFactor(0.6)
                }
                .buttonStyle(QuietButtonStyle(fills: true, side: Theme.M.s))
                Button(action: action) {
                    VStack(spacing: 2) {
                        Text(title).lineLimit(1).minimumScaleFactor(0.6)
                        if let detail {
                            ViewThatFits(in: .horizontal) {
                                Text(detail).font(Theme.label).lineLimit(1)
                                Text(detail).font(Theme.labelPlain).lineLimit(1)
                                Text(detail).font(Theme.label).lineLimit(2).minimumScaleFactor(0.6)
                            }
                        }
                    }
                }
                .buttonStyle(PrimaryButtonStyle(fills: true, side: Theme.M.s))
            }
        } else {
            Button(action: action) {
                VStack(spacing: 2) {
                    Text(title)
                    if let detail { Text(detail).font(Theme.label) }
                }
            }
            .buttonStyle(PrimaryButtonStyle())
        }
    }
}

/// Two buttons next to each other, both as high as the higher one. The first gets this share of the width.
private struct Beside: Layout {
    let share: CGFloat, gap: CGFloat

    private func widths(_ width: CGFloat) -> [CGFloat] {
        let first = (max(0, width - gap) * share).rounded()
        return [first, max(0, width - gap - first)]
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let heights = zip(subviews, widths(width)).map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }
        return CGSize(width: width, height: heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        for (part, width) in zip(subviews, widths(bounds.width)) {
            part.place(at: CGPoint(x: x, y: bounds.minY), proposal: ProposedViewSize(width: width, height: bounds.height))
            x += width + gap
        }
    }
}

/// As high as its content; it scrolls only when the screen is too low for that.
struct HuggingScroll<Content: View>: View {
    @ViewBuilder let content: () -> Content
    @State private var height: CGFloat?

    var body: some View {
        ScrollView {
            content().background(GeometryReader { g in
                Color.clear
                    .onAppear { height = g.size.height }
                    .onNewValue(of: g.size.height) { height = $0 }
            })
        }
        .stillWhenItFits()
        .frame(maxHeight: height)
    }
}

private extension View {
    /// Nothing to scroll, nothing to drag.
    @ViewBuilder func stillWhenItFits() -> some View {
        if #available(iOS 16.4, *) { scrollBounceBehavior(.basedOnSize) } else { self }
    }
}

/// A round badge with the first letter of a name; every seat has its own colour.
struct Avatar: View {
    let player: PlayerState
    let size: CGFloat
    var body: some View {
        Text(String(player.name.prefix(1)).uppercased(with: L10n.locale))
            .font(.system(size: size * 0.52, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Circle().fill(Theme.person(player.id)))
            .overlay(Circle().strokeBorder(.white, lineWidth: 1.5))
            .accessibilityHidden(true)
    }
}

/// Suit signs fall for four seconds when she has won: behind the panel, so they never cover her points. Not with Reduce Motion.
struct Celebration: View {
    @State private var start = Date()
    @State private var over = false
    private static let pieces: [(x: Double, delay: Double, speed: Double, turn: Double, size: Double, suit: Int)] = (0..<48).map { i in
        // A fixed scatter (golden-ratio steps), so it looks random and is always the same.
        let r = { (k: Double) in (Double(i) * 0.618_034 * k).truncatingRemainder(dividingBy: 1) }
        return (r(1), r(1.7) * 1.6, 0.75 + r(2.3) * 0.6, r(3.1) * 360, 20 + r(4.7) * 18, i % 4)
    }

    private var frozen: Double? {
        #if DEBUG
        return ScreenshotMode.celebration
        #else
        return nil
        #endif
    }

    var body: some View {
        if !reduceMotion, !over {
            TimelineView(.animation) { ctx in
                Canvas { g, size in
                    let t = frozen ?? ctx.date.timeIntervalSince(start)
                    guard t < 4.2 else { return }
                    for p in Self.pieces {
                        let age = t - p.delay
                        guard age > 0 else { continue }
                        let y = -40 + age * p.speed * Double(size.height) * 0.42
                        let x = p.x * Double(size.width) + sin(age * 2.2 + p.turn) * 18
                        var c = g
                        c.opacity = min(1, max(0, (4.0 - t) * 1.5))
                        c.translateBy(x: x, y: y)
                        c.rotate(by: .degrees(p.turn + age * 90))
                        let sign = ["♠", "♥", "♦", "♣"][p.suit]
                        c.draw(Text(sign).font(.system(size: pt(p.size))).foregroundColor([Theme.accent, Theme.primary, Theme.accent, Color.white][p.suit]),
                               at: .zero)
                    }
                }
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
            .accessibilityHidden(true)
            // Otherwise it would go on drawing nothing, sixty times a second, for as long as the result is open.
            .task {
                try? await Task.sleep(nanoseconds: 4_300_000_000)
                over = frozen == nil
            }
        }
    }
}
