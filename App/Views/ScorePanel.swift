import SwiftUI
import AmerikanoCore

/// Shared display helpers for score screens.
enum ScoreText {
    static func name(_ p: PlayerState, mySeat: Int) -> String { p.id == mySeat ? L("common.you") : p.name }

    /// Why the points were multiplied, in words (nil when nothing was doubled).
    static func multiplier(state: GameState, result r: HandResult) -> String? {
        guard r.multiplier > 1 else { return nil }
        if state.contract.goOutFromHand { return L("result.doubleGoOut") }
        if state.lastCardWasJoker { return L("result.doubleJoker") }
        return L("result.doubleNobody")
    }

    static func deckRanOut(_ r: HandResult) -> Bool {
        guard let w = r.winnerSeat, r.remainingHands.indices.contains(w) else { return false }
        return !r.remainingHands[w].isEmpty
    }

    /// Who won the hand. When the deck ran out, nobody has finished it: the smallest hand wins.
    static func winner(_ w: PlayerState, _ r: HandResult?, mySeat: Int) -> String {
        if let r, deckRanOut(r) { return w.id == mySeat ? L("result.smallestYou") : L("result.smallest", w.name) }
        return w.id == mySeat ? L("result.winnerYou") : L("result.winner", w.name)
    }
}

/// Why the points were doubled: in one line if it fits, otherwise in two that break at the dash. Never in tiny letters, and never cut.
/// `tight`: rather one smaller line than two.
struct GoldChip: View {
    let text: String
    var tight = false

    var body: some View {
        if tight {
            ViewThatFits(in: .horizontal) { one(Theme.bodyStrong); one(Theme.label); two }
        } else {
            ViewThatFits(in: .horizontal) { one(Theme.bodyStrong); two }
        }
    }

    private func one(_ font: Font) -> some View { gold(Text(text).font(font).lineLimit(1)) }

    private var two: some View {
        gold(Text(text.replacingOccurrences(of: " — ", with: " —\n")).font(Theme.bodyStrong).lineLimit(2).minimumScaleFactor(0.7))
    }

    private func gold<Words: View>(_ words: Words) -> some View {
        words.foregroundStyle(Theme.onAccent)
            .padding(.horizontal, Theme.M.m).padding(.vertical, pt(8))
            .background(Capsule().fill(Theme.accent))
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// All hands of the game and how it stands; a tap on a hand shows it in detail (DESIGN.md §4.7).
struct ScorePanel: View {
    let state: GameState
    let mySeat: Int
    let onClose: () -> Void
    @State private var detail: Int?

    private var handsPlayed: Int { state.players.first?.handScores.count ?? 0 }
    private var firstColumn: CGFloat { pt(46) }          // narrow: the names need the room

    var body: some View {
        if let hand = detail {
            SheetPanel(L("score.detailTitle", hand + 1), onClose: { detail = nil }) { HandDetail(state: state, index: hand, mySeat: mySeat) }
        } else {
            SheetPanel(title: L("score.title"), onClose: onClose) {
                Text(L("result.lowestWins")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                if handsPlayed > 0 {
                    Text(L("score.tapRow")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                VStack(spacing: pt(6)) {
                    header
                    ForEach(0..<handsPlayed, id: \.self) { row($0) }
                }
            } footer: {
                totalRow
            }
            #if DEBUG
            .onAppear { detail = ScreenshotMode.handInDetail }
            #endif
        }
    }

    private var header: some View {
        ColumnNames(names: state.players.count, first: firstColumn, gap: pt(4), stroke: pt(1.5)) {
            Text(L("score.hands"))
            ForEach(state.players) { Text(ScoreText.name($0, mySeat: mySeat)) }
            ForEach(state.players) { _ in Rectangle().fill(Theme.line) }
        }
        .font(Theme.label).foregroundStyle(Theme.ink)
        .lineLimit(1).minimumScaleFactor(0.5)
        .padding(.horizontal, Theme.M.s)
        .accessibilityHidden(true)                      // every row says the names
    }

    private func spoken(_ row: String, points: (PlayerState) -> Int) -> String {
        row + ": " + state.players.map { ScoreText.name($0, mySeat: mySeat) + " " + L("common.points", points($0)) }.joined(separator: ", ")
    }

    private func row(_ i: Int) -> some View {
        Button { detail = i } label: {
            HStack(spacing: pt(4)) {
                Text("\(i + 1).").font(Theme.label).foregroundStyle(Theme.ink)
                    .frame(width: firstColumn, alignment: .leading)
                ForEach(state.players) { p in
                    let v = p.handScores.indices.contains(i) ? p.handScores[i] : 0
                    number(v, font: Theme.number).foregroundStyle(Theme.ink)
                        .frame(minHeight: pt(44))
                        .background { if v == 0 { RoundedRectangle(cornerRadius: pt(10)).fill(Theme.accent) } }
                }
            }
            .padding(.horizontal, Theme.M.s)
            .frame(minHeight: pt(60))
            .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.surface))
            .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).strokeBorder(Theme.line, lineWidth: 1.5))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(L("score.hand", i + 1)) { $0.handScores.indices.contains(i) ? $0.handScores[i] : 0 })
        .accessibilityAddTraits(.isButton)
    }

    /// Points in their column. With five at the table and large letters they become smaller: broken in two, or without a distance to
    /// the next ones, nobody could read them.
    private func number(_ points: Int, font: Font) -> some View {
        Text("\(points)").font(font).lineLimit(1).minimumScaleFactor(0.5).padding(.horizontal, pt(3)).frame(maxWidth: .infinity)
    }

    private var totalRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("score.total")).font(Theme.label)
            HStack(spacing: pt(4)) {
                Color.clear.frame(width: firstColumn, height: 1)
                ForEach(state.players) { number($0.totalScore, font: Theme.number.bold()) }
            }
        }
        .foregroundStyle(Theme.onAccent)
        .padding(.horizontal, Theme.M.s).padding(.vertical, pt(6))
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.accent))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(L("score.total")) { $0.totalScore })
    }
}

/// The names over their columns. When one of them is wider than its column (five at the table, large letters), every second name
/// stands a line higher with a thin line down to its numbers. So a name may be as wide as two columns.
/// The parts: the title of the first column, the names, and a line for every name.
private struct ColumnNames: Layout {
    let names: Int
    let first: CGFloat, gap: CGFloat, stroke: CGFloat

    private struct Place { let x: CGFloat, width: CGFloat, middle: CGFloat, upper: Bool }

    private func places(_ width: CGFloat, _ parts: Subviews) -> (line: CGFloat, two: Bool, names: [Place]) {
        let column = max(1, (width - first - CGFloat(names) * gap) / CGFloat(max(names, 1)))
        let sizes = (0...names).map { parts[$0].sizeThatFits(.unspecified) }
        let line = sizes.map(\.height).max() ?? 0
        let two = sizes.dropFirst().contains { $0.width > column }
        var out: [Place] = []
        for i in 0..<names {
            // The last name stands in the upper line, where it may reach as far to the left as the one before it leaves room.
            let last = i == names - 1
            let before = i > 1 ? out[i - 2].x + out[i - 2].width + 2 * gap : 0
            let most = !two ? column : last ? width - before : column * 2
            let w = min(most, parts[1 + i].sizeThatFits(ProposedViewSize(width: most, height: line)).width)
            let middle = first + gap + CGFloat(i) * (column + gap) + column / 2
            out.append(Place(x: min(max(middle - w / 2, 0), width - w), width: w, middle: middle, upper: two && (names - 1 - i) % 2 == 0))
        }
        return (line, two, out)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        let p = places(width, subviews)
        return CGSize(width: width, height: p.two ? 2 * p.line : p.line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let p = places(bounds.width, subviews)
        for (i, name) in p.names.enumerated() {
            subviews[1 + i].place(at: CGPoint(x: bounds.minX + name.x, y: bounds.minY + (p.two && !name.upper ? p.line : 0)),
                                  proposal: ProposedViewSize(width: name.width, height: p.line))
            subviews[1 + names + i].place(at: CGPoint(x: bounds.minX + name.middle - stroke / 2, y: bounds.minY + p.line),
                                          proposal: name.upper ? ProposedViewSize(width: stroke, height: p.line) : .zero)
        }
        // Beside the first name if there is room, otherwise above it.
        let title = subviews[0].sizeThatFits(.unspecified).width
        let low = p.two && (p.names.first.map { $0.upper || $0.x > title + gap } ?? false)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + (low ? p.line : 0)), proposal: .unspecified)
    }
}

/// One hand: what it asked for, who finished, why points were doubled, and the cards that were left as real pictures.
private struct HandDetail: View {
    let state: GameState
    let index: Int
    let mySeat: Int

    private var contract: Contract { state.contracts[min(index, state.contracts.count - 1)] }
    /// The cards that were left are only known for the hand that was finished last.
    private var result: HandResult? {
        guard let r = state.lastResult, index == (state.players.first?.handScores.count ?? 0) - 1 else { return nil }
        return r
    }
    private var winner: PlayerState? {
        if let r = result, let w = r.winnerSeat { return state.players[w] }
        let zero = state.players.filter { $0.handScores.indices.contains(index) && $0.handScores[index] == 0 }
        return zero.count == 1 ? zero[0] : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.M.m) {
            Text(L("game.goal", L10n.contractPhrase(contract))).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let w = winner {
                Text(ScoreText.winner(w, result, mySeat: mySeat))
                    .font(Theme.headline).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let r = result, let m = ScoreText.multiplier(state: state, result: r) { GoldChip(text: m) }
            ForEach(state.players) { p in playerBlock(p) }
        }
    }

    private func playerBlock(_ p: PlayerState) -> some View {
        let pts = p.handScores.indices.contains(index) ? p.handScores[index] : 0
        let penalty = (result != nil && p.id != winner?.id && !didOpen(p)) ? state.config.notOpenedPenalty : 0
        return VStack(alignment: .leading, spacing: pt(6)) {
            HStack {
                Text(ScoreText.name(p, mySeat: mySeat)).font(Theme.bodyStrong).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: Theme.M.s)
                Text(L("common.points", pts - penalty)).font(Theme.number).foregroundStyle(Theme.ink).fixedSize()
            }
            if penalty > 0 {
                HStack {
                    Spacer()
                    Text(L("result.notOpened", penalty)).font(Theme.label).foregroundStyle(Theme.warning)
                }
            }
            if let left = leftCards(p), !left.isEmpty {
                Text(L("score.remaining")).font(Theme.label).foregroundStyle(Theme.inkSoft)
                FlowLayout(spacing: pt(4)) {
                    ForEach(left) { c in CardView(c, width: pt(52)) }
                }
            }
        }
        .padding(Theme.M.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).strokeBorder(Theme.line, lineWidth: 1.5))
    }

    private func didOpen(_ p: PlayerState) -> Bool { p.opened }

    /// What was left in this hand, sorted by number.
    private func leftCards(_ p: PlayerState) -> [Card]? {
        guard let r = result, r.remainingHands.indices.contains(p.id) else { return nil }
        let hand = r.remainingHands[p.id]
        return Solver.sortedByRank(hand).compactMap { id in hand.first { $0.id == id } }
    }
}
