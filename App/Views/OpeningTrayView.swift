import SwiftUI
import AmerikanoCore

/// The plates of the opening tray (card ids per plate) and the plate that receives the next tapped card.
struct TrayState: Equatable {
    var plates: [[Int]] = [[]]
    var active = 0

    var allIDs: Set<Int> { Set(plates.flatMap { $0 }) }
    func contains(_ id: Int) -> Bool { plates.contains { $0.contains(id) } }

    mutating func toggle(_ id: Int) {
        if let p = plates.firstIndex(where: { $0.contains(id) }) {
            plates[p].removeAll { $0 == id }
            return
        }
        if !plates.indices.contains(active) { active = max(0, plates.count - 1) }
        if plates.isEmpty { plates = [[]]; active = 0 }
        plates[active].append(id)
    }

    mutating func newPlate() {
        if let last = plates.indices.last, plates[last].isEmpty { active = last; return }
        plates.append([])
        active = plates.count - 1
    }

    mutating func fill(_ groups: [[Int]]) {
        plates = groups.isEmpty ? [[]] : groups
        active = 0
    }

    mutating func pruneMissing(from hand: [Card]) {
        let ids = Set(hand.map { $0.id })
        for i in plates.indices { plates[i].removeAll { !ids.contains($0) } }
    }
}

/// What the tray is for: the first opening of the hand, or (after it) one more set or run.
enum TrayMode { case opening, newGroups }

/// Live validation of the tray against the contract, in words.
struct TrayCheck {
    enum PlateStatus: Equatable {
        case empty
        case ok(kind: GroupKind, size: Int)
        case needMore
        case invalid(setLike: Bool)
    }
    struct Row { var kind: GroupKind; var size: Int; var satisfied: Bool; var cardIDs: [Int] }

    var status: [PlateStatus]
    var rows: [Row]
    var leftover: [Int]
    var ready: Bool
    var reason: String?

    static func evaluate(tray: TrayState, state: GameState, seat: Int, mode: TrayMode = .opening) -> TrayCheck {
        let hand = state.players[seat].hand
        let byID = Dictionary(hand.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let contract = state.contract
        let config = state.config
        let extra = mode == .newGroups
        let goOut = contract.goOutFromHand && !extra
        // Jokers have to wait until after the opening; from then on they fit every group.
        let allowJokers = extra || (goOut ? config.jokerInGoOut : config.jokerInFirstMeld)

        var status: [PlateStatus] = []
        var valid: [(kind: GroupKind, size: Int, ids: [Int])] = []
        for ids in tray.plates {
            let cards = ids.compactMap { byID[$0] }
            if cards.isEmpty { status.append(.empty); continue }
            let ok = Meld.make(from: cards, allowJokers: allowJokers || (config.jokerInPairs && cards.count == 2), config: config)
            if let m = ok, !((goOut || extra) && m.kind == .pair) {
                status.append(.ok(kind: m.kind, size: m.cards.count))
                valid.append((m.kind, m.cards.count, ids))
            } else if couldGrow(cards, allowJokers: allowJokers) {
                status.append(.needMore)
            } else {
                let naturals = cards.filter { !$0.isJoker }
                let sameRank = naturals.dropFirst().allSatisfy { $0.rank == naturals.first?.rank }
                status.append(.invalid(setLike: sameRank))
            }
        }

        let used = tray.allIDs
        let leftover = hand.filter { !used.contains($0.id) }.map { $0.id }
        var rows: [Row] = []
        var ready = false
        var reason: String?

        if extra {
            let nonEmpty = status.filter { $0 != .empty }
            ready = !valid.isEmpty && nonEmpty.count == valid.count
            if !ready { reason = L("tray.newGroupRule") }
        } else if goOut {
            let allValid = !valid.isEmpty && status.filter { $0 != .empty }.allSatisfy { if case .ok = $0 { return true } else { return false } }
            ready = allValid && leftover.count <= 1
            if !ready { reason = L("tray.goOutRule") }
        } else {
            var pool = valid
            for need in contract.expanded {
                let size = need.kind == .pair ? 2 : need.size
                if let i = pool.firstIndex(where: { $0.kind == need.kind && $0.size == size }) {
                    rows.append(Row(kind: need.kind, size: size, satisfied: true, cardIDs: pool[i].ids))
                    pool.remove(at: i)
                } else {
                    rows.append(Row(kind: need.kind, size: size, satisfied: false, cardIDs: []))
                }
            }
            let nonEmpty = status.filter { $0 != .empty }
            let allOK = nonEmpty.allSatisfy { if case .ok = $0 { return true } else { return false } }
            ready = allOK && rows.allSatisfy { $0.satisfied } && pool.isEmpty
            if !ready {
                let missing = rows.filter { !$0.satisfied }.map { L10n.groupName(kind: $0.kind, size: $0.size) }
                reason = missing.isEmpty ? L("tray.invalid") : L("tray.cannotYet", missing.joined(separator: ", "))
            }
        }
        return TrayCheck(status: status, rows: rows, leftover: leftover, ready: ready, reason: reason)
    }

    /// Could adding cards still make this a group?
    private static func couldGrow(_ cards: [Card], allowJokers: Bool) -> Bool {
        if cards.count >= 3 { return false }
        let naturals = cards.filter { !$0.isJoker }
        if cards.contains(where: { $0.isJoker }) && !allowJokers { return false }
        if naturals.count < 2 { return true }
        let a = naturals[0], b = naturals[1]
        if a.rank == b.rank { return a.suit != b.suit }
        guard a.suit == b.suit else { return false }
        let d = abs(a.rank - b.rank)
        return d <= 2 || d >= 11   // adjacent, one gap, or ace wrap
    }
}

struct OpeningTrayView: View {
    let state: GameState
    let seat: Int
    @Binding var tray: TrayState
    var mode: TrayMode = .opening
    let cardW: CGFloat
    var notice: String? = nil
    let onHelp: () -> Void
    let onOpen: (_ groups: [[Int]], _ discard: Int?) -> Void
    let onNotReady: (String) -> Void
    let onClose: () -> Void

    var body: some View {
        let check = TrayCheck.evaluate(tray: tray, state: state, seat: seat, mode: mode)
        let goOut = state.contract.goOutFromHand && mode == .opening
        VStack(spacing: Theme.M.s) {
            HStack {
                Text(mode == .opening ? L("tray.title") : L("tray.titleNewGroup")).font(Theme.headline).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button(L("common.close"), action: onClose)
                    .buttonStyle(QuietButtonStyle()).frame(width: pt(120))
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Theme.M.m) {
                    checklist(check, goOut: goOut)
                    ForEach(Array(tray.plates.enumerated()), id: \.offset) { i, ids in
                        plate(i, ids: ids, status: check.status.indices.contains(i) ? check.status[i] : .empty)
                    }
                    if goOut { leftoverSlot(check) }
                    if let notice {
                        Text(notice).font(Theme.bodyStrong).foregroundStyle(Theme.warning)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    HStack(spacing: Theme.M.s) {
                        Button(L("tray.newGroup")) { withAnimation(Theme.anim(0.2)) { tray.newPlate() } }
                            .buttonStyle(SecondaryButtonStyle())
                        Button(L("tray.help"), action: onHelp)
                            .buttonStyle(SecondaryButtonStyle())
                    }
                }
                .padding(.bottom, Theme.M.s)
            }
            VStack(spacing: pt(4)) {
                Button(goOut ? L("tray.finishHand") : L("tray.put")) {
                    if check.ready {
                        onOpen(tray.plates.filter { !$0.isEmpty }, goOut ? check.leftover.first : nil)
                    } else {
                        onNotReady(check.reason ?? L("tray.invalid"))
                    }
                }
                .buttonStyle(ReadyButtonStyle())
                if let reason = check.reason, !check.ready {
                    Text(reason).font(Theme.body).foregroundStyle(Theme.warning)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(Theme.M.m)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusTray, style: .continuous).fill(Theme.surface))
    }

    // MARK: Checklist

    @ViewBuilder
    private func checklist(_ check: TrayCheck, goOut: Bool) -> some View {
        VStack(alignment: .leading, spacing: pt(6)) {
            Text(mode == .newGroups ? L("tray.newGroupRule") : (goOut ? L("tray.goOutRule") : L("tray.needed")))
                .font(Theme.body).foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if !goOut && mode == .opening {
                let byID = Dictionary(state.players[seat].hand.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
                ForEach(Array(check.rows.enumerated()), id: \.offset) { _, r in
                    HStack(spacing: pt(8)) {
                        Image(systemName: r.satisfied ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(.system(size: pt(26)))
                            .foregroundStyle(r.satisfied ? Theme.success : Theme.warning)
                            .accessibilityHidden(true)
                        Text(L10n.groupName(kind: r.kind, size: r.size))
                            .font(Theme.bodyStrong)
                            .foregroundStyle(r.satisfied ? Theme.success : Theme.warning)
                        if r.satisfied {
                            Text(r.cardIDs.compactMap { byID[$0]?.label }.joined(separator: " "))
                                .font(Theme.body).foregroundStyle(Theme.ink)
                        } else {
                            Text(L("tray.needMore")).font(Theme.body).foregroundStyle(Theme.warning)
                        }
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    // MARK: Plates

    private func plate(_ i: Int, ids: [Int], status: TrayCheck.PlateStatus) -> some View {
        let hand = state.players[seat].hand
        let byID = Dictionary(hand.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let isActive = i == tray.active
        let step = cardW * 0.62
        return VStack(alignment: .leading, spacing: pt(6)) {
            Text(L("tray.groupN", i + 1)).font(Theme.label).foregroundStyle(Theme.onFelt)
            if ids.isEmpty {
                CardSlotView(width: cardW * 0.8, caption: nil)
            } else {
                ZStack(alignment: .topLeading) {
                    ForEach(Array(ids.enumerated()), id: \.element) { k, id in
                        if let c = byID[id] {
                            CardView(c, width: cardW)
                                .offset(x: CGFloat(k) * step)
                                .onTapGesture {
                                    withAnimation(Theme.anim(0.2)) { tray.toggle(id) }
                                    Feedback.tap()
                                }
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                }
                .frame(width: cardW + step * CGFloat(max(0, ids.count - 1)),
                       height: CardView.height(forWidth: cardW), alignment: .topLeading)
            }
            statusLine(status)
        }
        .padding(Theme.M.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: pt(16), style: .continuous).fill(Theme.feltDeep))
        .overlay(RoundedRectangle(cornerRadius: pt(16), style: .continuous)
            .strokeBorder(isActive ? Theme.accent : Color.clear, lineWidth: 5))
        .contentShape(Rectangle())
        .onTapGesture { tray.active = i }
    }

    private func statusLine(_ status: TrayCheck.PlateStatus) -> some View {
        Group {
            switch status {
            case .empty, .needMore:
                Text(L("tray.needMore"))
            case .ok(let kind, let size):
                HStack(spacing: pt(6)) {
                    Image(systemName: "checkmark.circle.fill").accessibilityHidden(true)
                    Text(L("tray.ok", L10n.groupName(kind: kind, size: size)))
                }
            case .invalid(let setLike):
                Text(L("tray.invalid") + " — " + (setLike ? L("tray.invalidSet") : L("tray.invalidRun")))
            }
        }
        .font(Theme.label)
        .foregroundStyle(Theme.onFelt)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func leftoverSlot(_ check: TrayCheck) -> some View {
        let byID = Dictionary(state.players[seat].hand.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return VStack(alignment: .leading, spacing: pt(6)) {
            Text(L("tray.discardSlot")).font(Theme.label).foregroundStyle(Theme.onFelt)
            if check.leftover.count == 1, let c = byID[check.leftover[0]] {
                CardView(c, width: cardW)
            } else {
                CardSlotView(width: cardW * 0.8, caption: nil)
            }
        }
        .padding(Theme.M.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: pt(16), style: .continuous).fill(Theme.feltDeep))
    }
}
