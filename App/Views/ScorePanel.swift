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
        }
    }

    private var header: some View {
        HStack(spacing: pt(4)) {
            Text(L("score.hands")).frame(width: firstColumn, alignment: .leading)
            ForEach(state.players) { p in
                Text(ScoreText.name(p, mySeat: mySeat)).frame(maxWidth: .infinity)
            }
        }
        .font(Theme.label).foregroundStyle(Theme.ink)
        .lineLimit(1).minimumScaleFactor(0.55)          // a smaller name rather than half of it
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
                    Text("\(v)")
                        .font(Theme.number).foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity, minHeight: pt(44))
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

    private var totalRow: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(L("score.total")).font(Theme.label)
            HStack(spacing: pt(4)) {
                Color.clear.frame(width: firstColumn, height: 1)
                ForEach(state.players) { Text("\($0.totalScore)").font(Theme.number.bold()).frame(maxWidth: .infinity) }
            }
        }
        .foregroundStyle(Theme.onAccent)
        .padding(.horizontal, Theme.M.s).padding(.vertical, pt(6))
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.accent))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken(L("score.total")) { $0.totalScore })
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
            if let r = result, let m = ScoreText.multiplier(state: state, result: r) { chip(m) }
            ForEach(state.players) { p in playerBlock(p) }
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text).font(Theme.bodyStrong).foregroundStyle(Theme.onAccent)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, Theme.M.m).padding(.vertical, pt(8))
            .background(Capsule().fill(Theme.accent))
    }

    private func playerBlock(_ p: PlayerState) -> some View {
        let pts = p.handScores.indices.contains(index) ? p.handScores[index] : 0
        let penalty = (result != nil && p.id != winner?.id && !didOpen(p)) ? state.config.notOpenedPenalty : 0
        return VStack(alignment: .leading, spacing: pt(6)) {
            HStack {
                Text(ScoreText.name(p, mySeat: mySeat)).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
                Spacer()
                Text(L("common.points", pts - penalty)).font(Theme.number).foregroundStyle(Theme.ink)
            }
            if penalty > 0 {
                HStack {
                    Spacer()
                    Text(L("result.notOpened", penalty)).font(Theme.label).foregroundStyle(Theme.warning)
                }
            }
            if let r = result, r.remainingHands.indices.contains(p.id), !r.remainingHands[p.id].isEmpty {
                Text(L("score.remaining")).font(Theme.label).foregroundStyle(Theme.inkSoft)
                FlowLayout(spacing: pt(4)) {
                    ForEach(r.remainingHands[p.id]) { c in CardView(c, width: pt(52)) }
                }
            }
        }
        .padding(Theme.M.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.surface))
        .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).strokeBorder(Theme.line, lineWidth: 1.5))
    }

    private func didOpen(_ p: PlayerState) -> Bool { p.opened }
}
