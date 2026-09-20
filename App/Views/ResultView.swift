import SwiftUI
import AmerikanoCore

/// End of hand / end of game. Full-screen paper panel over the table. Nothing advances by itself.
struct ResultView: View {
    let state: GameState
    let mySeat: Int
    let isHost: Bool
    let onNext: () -> Void
    let onScoreboard: () -> Void
    let onHome: () -> Void
    var onReplay: (() -> Void)? = nil

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: Theme.M.m) {
                ScrollView {
                    VStack(alignment: .leading, spacing: Theme.M.m) {
                        if state.phase == .gameOver { gameOver } else { handOver }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                buttons
            }
            .padding(Theme.M.l)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.surface))
            .padding(Theme.M.xl)
        }
        .accessibilityAddTraits(.isModal)
    }

    // MARK: End of hand

    @ViewBuilder
    private var handOver: some View {
        Text(L("result.handOver")).font(Theme.title).foregroundStyle(Theme.ink)
            .accessibilityAddTraits(.isHeader)
        if let r = state.lastResult {
            Text(headline(r)).font(Theme.headline).foregroundStyle(Theme.ink)
            if let m = ScoreText.multiplier(state: state, result: r) {
                chip(m)
            } else if ScoreText.deckRanOut(r) {
                Text(L("result.deckEmpty")).font(Theme.body).foregroundStyle(Theme.inkSoft)
            }
            VStack(spacing: 6) {
                ForEach(state.players) { p in handRow(p, r) }
            }
        }
    }

    private func headline(_ r: HandResult) -> String {
        guard let w = r.winnerSeat else { return L("result.draw") }
        return w == mySeat ? L("result.winnerYou") : L("result.winner", state.players[w].name)
    }

    private func chip(_ text: String) -> some View {
        Text(text).font(Theme.bodyStrong).foregroundStyle(Theme.onAccent)
            .padding(.horizontal, Theme.M.m).padding(.vertical, 8)
            .background(Capsule().fill(Theme.accent))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func handRow(_ p: PlayerState, _ r: HandResult) -> some View {
        let total = r.points.indices.contains(p.id) ? r.points[p.id] : 0
        let penalty = (p.id != r.winnerSeat && !p.opened) ? state.config.notOpenedPenalty : 0
        return VStack(spacing: 2) {
            HStack {
                Text(ScoreText.name(p, mySeat: mySeat)).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
                Spacer()
                Text(L("common.points", total - penalty)).font(Theme.number).foregroundStyle(Theme.ink)
            }
            if penalty > 0 {
                HStack {
                    Spacer()
                    Text(L("result.notOpened", penalty)).font(Theme.label).foregroundStyle(Theme.warning)
                }
            }
        }
        .padding(.horizontal, Theme.M.m)
        .frame(minHeight: 60)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous)
            .fill(p.id == r.winnerSeat ? Theme.accent : Theme.canvas))
        .accessibilityElement(children: .combine)
    }

    // MARK: End of game

    @ViewBuilder
    private var gameOver: some View {
        let ranking = state.standings
        HStack(spacing: Theme.M.m) {
            Image(systemName: "trophy.fill").font(.system(size: 44)).foregroundStyle(Theme.accent)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(L("result.gameOver")).font(Theme.title).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                if let first = ranking.first {
                    Text(L("result.champion", first.id == mySeat ? L("common.you") : first.name))
                        .font(Theme.headline).foregroundStyle(Theme.ink)
                }
            }
        }
        Text(L("result.lowestWins")).font(Theme.body).foregroundStyle(Theme.inkSoft)
        VStack(spacing: 6) {
            ForEach(Array(ranking.enumerated()), id: \.element.id) { i, p in
                HStack {
                    Text("\(i + 1).").font(Theme.number).foregroundStyle(Theme.ink).frame(width: 40, alignment: .leading)
                    Text(ScoreText.name(p, mySeat: mySeat)).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
                    Spacer()
                    Text(L("common.points", p.totalScore)).font(Theme.number).foregroundStyle(Theme.ink)
                }
                .padding(.horizontal, Theme.M.m)
                .frame(minHeight: 60)
                .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous)
                    .fill(i == 0 ? Theme.accent : Theme.canvas))
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: Buttons (no auto-advance, ever)

    @ViewBuilder
    private var buttons: some View {
        VStack(spacing: Theme.M.s) {
            if state.phase == .gameOver {
                if let onReplay {
                    Button(L("result.playAgain"), action: onReplay).buttonStyle(PrimaryButtonStyle())
                    Button(L("result.home"), action: onHome).buttonStyle(SecondaryButtonStyle())
                } else {
                    Button(L("result.home"), action: onHome).buttonStyle(PrimaryButtonStyle())
                }
                Button(L("game.scoreboard"), action: onScoreboard).buttonStyle(QuietButtonStyle())
            } else {
                if isHost {
                    Button(L("result.next"), action: onNext).buttonStyle(PrimaryButtonStyle())
                } else {
                    Text(L("result.waitHost")).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity, minHeight: Theme.M.buttonPrimary)
                }
                Button(L("game.scoreboard"), action: onScoreboard).buttonStyle(SecondaryButtonStyle())
            }
        }
    }
}
