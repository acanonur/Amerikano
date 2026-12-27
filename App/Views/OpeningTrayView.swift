import SwiftUI
import AmerikanoCore

/// The tray opens over the table while groups are put together (DESIGN.md §4.5). What fits where is worked out in
/// `Tray` and `TrayRules` (AmerikanoCore); here it is only shown, with all groups in sight at once.
struct OpeningTrayView: View {
    let hand: [Card]
    let rules: TrayRules
    @Binding var tray: Tray
    let width: CGFloat
    let cardW: CGFloat
    var notice: String? = nil
    let onHelp: () -> Void
    let onOpen: (_ groups: [[Int]], _ discard: Int?) -> Void
    let onNotReady: (String) -> Void
    let onClose: () -> Void

    private let gap = Theme.M.s
    private let pad = pt(10)
    /// Two groups side by side.
    private var half: CGFloat { (width - 2 * Theme.M.m - gap) / 2 }

    var body: some View {
        let check = rules.check(tray, hand: hand)
        VStack(spacing: Theme.M.s) {
            HStack {
                VStack(alignment: .leading, spacing: 0) {
                    Text(rules.mode == .newGroups ? L("tray.titleNewGroup") : L("tray.title")).font(Theme.headline)
                        .accessibilityAddTraits(.isHeader)
                    if rules.mode == .opening { Text(L("tray.needed")).font(Theme.body) }
                }
                .foregroundStyle(Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.7)
                Spacer(minLength: Theme.M.s)
                Button(L("common.close"), action: onClose)
                    .buttonStyle(QuietButtonStyle()).frame(width: Theme.buttonWidth(L("common.close"), least: pt(120)))
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.M.m) {
                    goal(check)
                    ForEach(rows, id: \.first) { row in
                        HStack(alignment: .top, spacing: gap) {
                            ForEach(row, id: \.self) { i in plate(i, status: check.plates[i], wide: row.count == 1) }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    if rules.mode == .goOut { leftOver(check) }
                    if let notice {
                        Text(notice).font(Theme.bodyStrong).foregroundStyle(Theme.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    // The opening has a plate for every group from the start, and a card that fits nowhere opens a plate itself.
                    if rules.mode == .goOut && !tray.hasEmptyPlate { Button(L("tray.newGroup"), action: addPlate).buttonStyle(SecondaryButtonStyle()) }
                }
                .padding(.bottom, Theme.M.s)
            }
            VStack(spacing: pt(4)) {
                HStack(spacing: Theme.M.s) {
                    Button(rules.mode == .goOut ? L("tray.finishHand") : L("tray.put")) {
                        if check.ready { onOpen(tray.groups, rules.mode == .goOut ? check.left.first : nil) } else { onNotReady(reason(check)) }
                    }
                    .buttonStyle(ReadyButtonStyle())
                    // Always in sight: they never scroll away.
                    if !check.ready {
                        Button(L("tray.help"), action: onHelp).buttonStyle(QuietButtonStyle()).frame(width: Theme.buttonWidth(L("tray.help"), least: pt(138)))
                    } else if rules.mode == .newGroups && !tray.hasEmptyPlate {
                        Button(L("tray.newGroup"), action: addPlate).buttonStyle(QuietButtonStyle()).frame(width: Theme.buttonWidth(L("tray.newGroup"), least: pt(150)))
                    }
                }
                if !check.ready {
                    Text(reason(check)).font(Theme.body).foregroundStyle(Theme.warning)
                        .lineLimit(2).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(Theme.M.m)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusTray, style: .continuous).fill(Theme.surface))
    }

    private func addPlate() { withAnimation(Theme.anim(0.2)) { tray.addPlate() } }

    /// What is still missing before the tray can go to the table.
    private func reason(_ check: TrayRules.Check) -> String {
        switch rules.mode {
        case .newGroups: return L("tray.newGroupRule")
        case .goOut: return L("tray.goOutRule")
        case .opening:
            let missing = check.missing.map { L10n.groupName(kind: $0.kind, size: $0.size) }
            return missing.isEmpty ? L("tray.invalid") : L("tray.cannotYet", missing.joined(separator: ", "))
        }
    }

    // MARK: What this hand needs

    @ViewBuilder
    private func goal(_ check: TrayRules.Check) -> some View {
        if rules.mode == .opening {
            FlowLayout(spacing: pt(6)) {
                ForEach(Array(check.needs.enumerated()), id: \.offset) { _, need in chip(need) }
            }
        } else {
            Text(rules.mode == .goOut ? L("tray.goOutRule") : L("tray.newGroupRule"))
                .font(Theme.body).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// A group of the contract: with a tick when it is there, otherwise only its outline.
    private func chip(_ need: TrayRules.Need) -> some View {
        let done = !need.cards.isEmpty
        return HStack(spacing: pt(6)) {
            Image(systemName: done ? "checkmark.circle.fill" : "circle").font(.system(size: pt(20), weight: .semibold))
            Text(L10n.groupName(kind: need.kind, size: need.size)).font(Theme.label)
        }
        .foregroundStyle(done ? .white : Theme.ink)
        .padding(.horizontal, pt(12)).padding(.vertical, pt(6))
        .background(Capsule().fill(done ? Theme.success : Theme.canvas))
        .overlay(Capsule().strokeBorder(done ? Theme.success : Theme.inkSoft, lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(done ? L("tray.ok", L10n.groupName(kind: need.kind, size: need.size))
                                 : L("tray.cannotYet", L10n.groupName(kind: need.kind, size: need.size)))
    }

    // MARK: Plates

    /// Two plates in a row, as long as their cards can still be read there.
    private var rows: [[Int]] {
        var out: [[Int]] = []
        for i in tray.plates.indices {
            let narrow = tray.plates.count > 1 && fitsHalf(tray.plates[i].count)
            if narrow, let last = out.last, last.count == 1, fitsHalf(tray.plates[last[0]].count) { out[out.count - 1].append(i) }
            else { out.append([i]) }
        }
        return out
    }

    private func fitsHalf(_ cards: Int) -> Bool { cards < 2 || (half - 2 * pad - cardW) / CGFloat(cards - 1) >= 0.34 * cardW }

    private func plate(_ i: Int, status: TrayRules.Status, wide: Bool) -> some View {
        let ids = tray.plates[i]
        let room = (wide ? 2 * half + gap : half) - 2 * pad
        let step = ids.count > 1 ? min(cardW * HandLayout.widest, (room - cardW) / CGFloat(ids.count - 1)) : 0
        return VStack(alignment: .leading, spacing: pt(6)) {
            Text(L("tray.groupN", i + 1)).font(Theme.label).foregroundStyle(Theme.onFelt)
            if ids.isEmpty {
                CardSlotView(width: cardW)
            } else {
                ZStack(alignment: .topLeading) {
                    ForEach(Array(ids.enumerated()), id: \.element) { k, id in
                        if let c = hand.first(where: { $0.id == id }) {
                            CardView(c, width: cardW)
                                .offset(x: CGFloat(k) * step)
                                .onTapGesture {
                                    withAnimation(Theme.anim(0.2)) { tray.tap(id, hand: hand, rules: rules) }
                                    Feedback.tap()
                                }
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                }
                .frame(width: cardW + step * CGFloat(ids.count - 1), height: CardView.height(forWidth: cardW), alignment: .topLeading)
            }
            statusLine(status)
        }
        .padding(pad)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: pt(16), style: .continuous).fill(Theme.feltDeep))
        .overlay(RoundedRectangle(cornerRadius: pt(16), style: .continuous)
            .strokeBorder(i == tray.active && tray.plates.count > 1 ? Theme.accent : Color.clear, lineWidth: 5))
        .contentShape(Rectangle())
        .onTapGesture { tray.select(i) }
    }

    private func statusLine(_ status: TrayRules.Status) -> some View {
        Group {
            switch status {
            case .empty: Text(L("tray.tapCards"))
            case .unfinished: Text(L("tray.needMore"))
            case .complete(let kind, let size):
                HStack(spacing: pt(6)) {                          // tick and name: short enough for one line in half a tray
                    Image(systemName: "checkmark.circle.fill").accessibilityHidden(true)
                    Text(L10n.groupName(kind: kind, size: size))
                        .accessibilityLabel(L("tray.ok", L10n.groupName(kind: kind, size: size)))
                }
            case .impossible(let setLike):
                Text(L("tray.invalid") + " — " + (setLike ? L("tray.invalidSet") : L("tray.invalidRun")))
            }
        }
        .font(Theme.label)
        .foregroundStyle(Theme.onFelt)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// The one card that is thrown at the end of a hand that is played out in one go.
    private func leftOver(_ check: TrayRules.Check) -> some View {
        VStack(alignment: .leading, spacing: pt(6)) {
            Text(L("tray.discardSlot")).font(Theme.label).foregroundStyle(Theme.onFelt)
            if check.left.count == 1, let c = hand.first(where: { $0.id == check.left[0] }) {
                CardView(c, width: cardW)
            } else {
                CardSlotView(width: cardW)
            }
        }
        .padding(pad)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: pt(16), style: .continuous).fill(Theme.feltDeep))
    }
}
