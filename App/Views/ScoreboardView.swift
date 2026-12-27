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
}

/// Persistent scoreboard with per-hand history (DESIGN.md §4.7).
struct ScoreboardView: View {
    let state: GameState
    var mySeat: Int = 0
    @Environment(\.dismiss) private var dismiss
    @State private var detail: Int?

    private var handsPlayed: Int { state.players.first?.handScores.count ?? 0 }
    private var firstColumn: CGFloat { pt(76) }

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            VStack(alignment: .leading, spacing: Theme.M.m) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L("score.title")).font(Theme.title).foregroundStyle(Theme.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text(L("result.lowestWins")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                    }
                    Spacer()
                    Button(L("common.close")) { dismiss() }
                        .buttonStyle(SecondaryButtonStyle()).frame(width: Theme.buttonWidth(L("common.close"), least: pt(130)))
                }
                if handsPlayed > 0 {
                    Text(L("score.tapRow")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                }
                header
                ScrollView {
                    VStack(spacing: pt(6)) {
                        ForEach(0..<handsPlayed, id: \.self) { i in row(i) }
                    }
                }
                totalRow
            }
            .padding(Theme.M.gutter)
        }
        .sheet(item: Binding(get: { detail.map { HandIndex(value: $0) } }, set: { detail = $0?.value })) { h in
            HandDetailView(state: state, index: h.value, mySeat: mySeat).preferredColorScheme(.light)
        }
    }

    private struct HandIndex: Identifiable { var value: Int; var id: Int { value } }

    private var header: some View {
        HStack(spacing: pt(4)) {
            Color.clear.frame(width: firstColumn, height: 1)
            ForEach(state.players) { p in
                Text(ScoreText.name(p, mySeat: mySeat))
                    .font(Theme.label).foregroundStyle(Theme.ink)
                    .lineLimit(1).minimumScaleFactor(0.55)          // a smaller name rather than half of it
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func row(_ i: Int) -> some View {
        Button { detail = i } label: {
            HStack(spacing: pt(4)) {
                Text(L("score.hand", i + 1)).font(Theme.label).foregroundStyle(Theme.ink)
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
        .accessibilityLabel(L("score.hand", i + 1) + ": " + state.players.map {
            ScoreText.name($0, mySeat: mySeat) + " " + L("common.points", $0.handScores.indices.contains(i) ? $0.handScores[i] : 0)
        }.joined(separator: ", "))
        .accessibilityAddTraits(.isButton)
    }

    private var totalRow: some View {
        HStack(spacing: pt(4)) {
            Text(L("score.total")).font(Theme.bodyStrong).foregroundStyle(Theme.onAccent)
                .frame(width: firstColumn, alignment: .leading)
            ForEach(state.players) { p in
                Text("\(p.totalScore)").font(Theme.number.bold()).foregroundStyle(Theme.onAccent)
                    .frame(maxWidth: .infinity)
            }
        }
        .padding(.horizontal, Theme.M.s)
        .frame(minHeight: pt(64))
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.accent))
    }
}

/// One hand in detail: contract in plain words, who finished, the multiplier in words, remaining cards
/// as real pictures and the not-opened penalty on its own line.
struct HandDetailView: View {
    let state: GameState
    let index: Int
    let mySeat: Int
    @Environment(\.dismiss) private var dismiss

    private var contract: Contract { state.contracts[min(index, state.contracts.count - 1)] }
    /// Remaining cards and the multiplier are only known for the most recently finished hand.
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
        ZStack {
            Theme.canvas.ignoresSafeArea()
            VStack(alignment: .leading, spacing: Theme.M.m) {
                HStack(alignment: .top) {
                    Text(L("score.detailTitle", index + 1)).font(Theme.title).foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                    Button(L("common.close")) { dismiss() }
                        .buttonStyle(SecondaryButtonStyle()).frame(width: Theme.buttonWidth(L("common.close"), least: pt(130)))
                }
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.M.m) {
                        Text(L("game.goal", L10n.contractPhrase(contract))).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
                        if let w = winner {
                            Text(w.id == mySeat ? L("result.winnerYou") : L("result.winner", w.name))
                                .font(Theme.headline).foregroundStyle(Theme.ink)
                        }
                        if let r = result, let m = ScoreText.multiplier(state: state, result: r) {
                            chip(m)
                        }
                        ForEach(state.players) { p in playerBlock(p) }
                    }
                }
            }
            .padding(Theme.M.gutter)
        }
    }

    private func chip(_ text: String) -> some View {
        Text(text).font(Theme.bodyStrong).foregroundStyle(Theme.onAccent)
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
