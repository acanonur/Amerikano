import SwiftUI
import AmerikanoCore

// The panels that open over the table. The table itself is in GameView.swift.

struct PendingLayOff {
    var card: Card
    var meld: Meld
    var options: [LayOffOption]
}

// MARK: - The card fits in more than one way: two pictures first, words second

struct LayOffPanel: View {
    let pending: PendingLayOff
    let onPick: (LayOffOption) -> Void
    let onClose: () -> Void

    var body: some View {
        SheetPanel(L("table.frontOrBack"), dark: true, onClose: onClose) {
            ForEach(Array(pending.options.enumerated()), id: \.offset) { _, opt in
                Button { onPick(opt) } label: {
                    VStack(spacing: pt(8)) {
                        MeldView(result(opt), width: pt(56), showCaption: false, maxWidth: pt(300))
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

// MARK: - What this hand asks for, and what she has of it

struct GoalPanel: View {
    let state: GameState
    let mySeat: Int
    let onClose: () -> Void

    var body: some View {
        let hand = Dictionary(state.players[mySeat].hand.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        SheetPanel(L("game.helpThisHand"), onClose: onClose) {
            Text(L("game.goal", L10n.contractPhrase(state.contract))).font(Theme.headline).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if let rule = L10n.contractRule(state.contract) {
                Text(rule).font(Theme.body).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(Advisor.contractProgress(state: state, seat: mySeat).enumerated()), id: \.offset) { _, it in
                row(it, cards: it.cardIDs.compactMap { hand[$0] })
            }
        }
    }

    private func row(_ it: ContractItem, cards: [Card]) -> some View {
        let color = it.satisfied ? Theme.success : Theme.warning
        let name = L10n.groupName(kind: it.kind, size: it.size)
        return HStack(spacing: Theme.M.m) {
            Image(systemName: it.satisfied ? "checkmark.circle.fill" : "xmark.circle.fill")
                .font(.system(size: pt(30))).foregroundStyle(color)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: pt(4)) {
                Text(it.satisfied ? L("tray.ok", name) : name).font(Theme.bodyStrong).foregroundStyle(color)
                if it.satisfied {
                    FlowLayout(spacing: pt(4)) { ForEach(cards) { CardChip(card: $0) } }
                } else if it.size - it.have == 1 {
                    Text(L("group.missingOne")).font(Theme.body).foregroundStyle(Theme.warning)
                }
            }
        }
    }
}

// MARK: - Reporting a player

/// "Bir oyuncuyu bildir": asks once before anything is sent, and says thank you afterwards (App Store guideline 1.2).
struct ReportFlow: View {
    let players: [PlayerState]
    let onReport: (PlayerState) -> Void
    let onClose: () -> Void

    @State private var target: PlayerState?
    @State private var thanks = false

    var body: some View {
        if thanks {
            AppDialog(title: L("report.thanksTitle"), text: L("report.thanksBody"), onDismiss: onClose) {
                Button(L("common.ok"), action: onClose).buttonStyle(PrimaryButtonStyle())
            }
        } else if let who = target ?? (players.count == 1 ? players.first : nil) {
            AppDialog(title: L("report.title"), text: L("report.body", who.name), onDismiss: onClose) {
                Button(L("report.confirm")) { onReport(who); thanks = true }.buttonStyle(PrimaryButtonStyle(tint: Theme.danger))
                Button(L("common.cancel"), action: onClose).buttonStyle(QuietButtonStyle())
            }
        } else {
            AppDialog(title: L("game.reportPlayer"), text: L(players.isEmpty ? "game.reportNobody" : "game.reportWho"), onDismiss: onClose) {
                ForEach(players) { p in Button { target = p } label: { Text(p.name).lineLimit(1) }.buttonStyle(SecondaryButtonStyle()) }
                Button(L("common.close"), action: onClose).buttonStyle(QuietButtonStyle())
            }
        }
    }
}
