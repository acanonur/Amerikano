import SwiftUI
import AmerikanoCore

// The sheets that open over the table. The table itself is in GameView.swift.

struct PendingLayOff: Identifiable {
    var card: Card
    var meld: Meld
    var options: [LayOffOption]
    var id: Int { meld.id }
}

// MARK: - Lay-off choice: two pictures first, words second

struct LayOffSheet: View {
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
                            VStack(spacing: pt(8)) {
                                MeldView(result(opt), width: pt(56), showCaption: false, maxWidth: pt(320))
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
struct ReportSheet: View {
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
