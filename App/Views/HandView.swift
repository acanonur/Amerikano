import SwiftUI
import AmerikanoCore

// MARK: - Layout (DESIGN.md §5.1, §5.5)

/// Pure geometry for the hand. Coordinates are relative to the card area; cards start 24 pt from the top
/// so a selected (lifted) card has room.
struct HandLayout {
    struct GroupSpec {
        var ids: [Int]                // `free` holds a place for a card that is still to come
        var caption: String?
        var missing = false           // one card is missing: a dashed place after the others
    }
    struct Caption { var text: String; var frame: CGRect }

    var frames: [Int: CGRect] = [:]
    var captions: [Caption] = []
    var gaps: [CGRect] = []
    var size: CGSize = .zero
    var step: CGFloat = 0
    var rowStepY: CGFloat = 0
    var cardW: CGFloat = 0
    var cardH: CGFloat = 0

    static var liftRoom: CGFloat { pt(24) }
    static var captionBand: CGFloat { pt(30) }

    /// Where "yeni" stands on a card: at the bottom in the middle, or at the left when the next card lies on top of it. Nil when the
    /// next row or the name of a group hides the bottom.
    func badge(on id: Int) -> Alignment? {
        guard let f = frames[id] else { return nil }
        let near = frames.values.filter { $0.intersects(f) }
        if near.contains(where: { $0.minY > f.minY }) || captions.contains(where: { $0.frame.intersects(f) }) { return nil }
        return near.contains { $0.minX > f.minX } ? .bottomLeading : .bottom
    }

    /// The next card lies at most this far away (in card widths): the wider the better to tap, but it stays one hand of cards.
    static let widest: CGFloat = 0.86
    static let free = -1

    /// One free-standing hand: balanced rows, top row first. `room`: the most cards she holds during this turn. The rows are
    /// made for that many, so the drawn card takes a free place and no other card moves.
    static func plain(ids: [Int], room: Int = 0, width W: CGFloat, cardW: CGFloat) -> HandLayout {
        let cardH = CardView.height(forWidth: cardW)
        var out = HandLayout(cardW: cardW, cardH: cardH)
        let n = max(ids.count, room)
        guard n > 0 else { out.size = CGSize(width: W, height: cardH + liftRoom); return out }
        let minStep = max(pt(34), 0.36 * cardW)
        let maxPerRow = max(1, Int(floor((W - cardW) / minStep)) + 1)
        var rows = max(1, min(3, Int(ceil(Double(n) / Double(maxPerRow)))))
        let stepFloor = 0.32 * cardW
        var perRow = n, step = widest * cardW
        while true {
            perRow = Int(ceil(Double(n) / Double(rows)))
            step = perRow > 1 ? min(widest * cardW, (W - cardW) / CGFloat(perRow - 1)) : widest * cardW
            if step >= stepFloor || rows >= n { break }
            rows += 1
        }
        step = max(step, 1)
        let rowStepY = 0.62 * cardH
        for (i, id) in ids.enumerated() {
            let r = i / perRow, c = i % perRow
            out.frames[id] = CGRect(x: CGFloat(c) * step, y: liftRoom + CGFloat(r) * rowStepY, width: cardW, height: cardH)
        }
        let usedRows = Int(ceil(Double(n) / Double(perRow)))
        out.step = step
        out.rowStepY = rowStepY
        out.size = CGSize(width: W, height: CGFloat(usedRows - 1) * rowStepY + cardH + liftRoom)
        return out
    }

    /// Groups with visible gaps and a caption under each (Otomatik Diz). As few rows as possible while nearly half of every card
    /// shows, because each row takes room from the table. Then the cards lie as far apart as these rows allow.
    static func grouped(groups: [GroupSpec], width W: CGFloat, cardW: CGFloat) -> HandLayout {
        let cardH = CardView.height(forWidth: cardW)
        /// From -8 (0.30 of a card) over 0 (0.62) to 6 (`widest`).
        func packed(_ notch: Int) -> (layout: HandLayout, rows: Int) {
            pack(groups: groups, W: W, cardW: cardW, cardH: cardH, step: (0.62 + 0.04 * CGFloat(notch)) * cardW,
                 gap: max(pt(14), 0.24 * cardW), rowStepY: 0.62 * cardH + captionBand)
        }
        var notch = -4
        var best = packed(notch)
        while best.rows > 3 && notch > -8 { notch -= 1; best = packed(notch) }
        while notch < 6 {
            let wider = packed(notch + 1)
            if wider.rows > best.rows { break }
            notch += 1
            best = wider
        }
        return best.layout
    }

    private static func pack(groups: [GroupSpec], W: CGFloat, cardW: CGFloat, cardH: CGFloat,
                             step: CGFloat, gap: CGFloat, rowStepY: CGFloat) -> (layout: HandLayout, rows: Int) {
        var out = HandLayout(cardW: cardW, cardH: cardH)
        out.step = step
        out.rowStepY = rowStepY
        var x: CGFloat = 0
        var row = 0
        for g in groups {
            let k = g.ids.count + (g.missing ? 1 : 0)
            guard k > 0 else { continue }
            let gw = CGFloat(k - 1) * step + cardW
            if x > 0 && (x + gw > W + 0.5 && gw <= W + 0.5 || x + cardW > W + 0.5) { row += 1; x = 0 }
            var segStartX = x
            var segCount = 0
            // A group that goes on in the next row has its name there too: the name above it belongs to other cards.
            func closeSegment() {
                guard segCount > 0, let cap = g.caption else { return }
                let w = CGFloat(segCount - 1) * step + cardW
                out.captions.append(Caption(text: cap, frame: CGRect(
                    x: segStartX, y: liftRoom + CGFloat(row) * rowStepY + 0.62 * cardH + 1, width: w, height: captionBand - 4)))
            }
            for i in 0..<k {
                if x > 0 && x + cardW > W + 0.5 && segCount > 0 {
                    closeSegment()
                    row += 1; x = 0; segStartX = 0; segCount = 0
                }
                let y = liftRoom + CGFloat(row) * rowStepY
                let f = CGRect(x: x, y: y, width: cardW, height: cardH)
                x += step
                if i < g.ids.count {
                    if g.ids[i] == Self.free { continue }
                    out.frames[g.ids[i]] = f
                } else { out.gaps.append(f) }
                segCount += 1
            }
            closeSegment()
            x = x - step + cardW + gap
        }
        let rows = row + 1
        out.size = CGSize(width: W, height: CGFloat(rows - 1) * rowStepY + cardH + liftRoom)
        return (out, rows)
    }
}

// MARK: - Arrangement state (view-local order + undo stack, DESIGN.md §5.6)

@MainActor
final class HandArrangeState: ObservableObject {
    /// The group of the cards that came after she had arranged her hand.
    nonisolated static let later = 9_000
    private struct Snap { var order: [Int]; var groups: [HandGroup]? }

    @Published private(set) var order: [Int] = []
    @Published private(set) var groups: [HandGroup]?
    @Published private(set) var newIDs: Set<Int> = []
    @Published private(set) var staggering = false
    private var stack: [Snap] = []
    private let depth = 20

    var canUndo: Bool { !stack.isEmpty }
    var isArranged: Bool { groups != nil }

    /// Display order: her own order first; unknown cards (drawn or claimed) go to the END.
    func ordered(_ hand: [Card]) -> [Card] {
        let byID = Dictionary(hand.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var out = order.compactMap { byID[$0] }
        let seen = Set(out.map { $0.id })
        out += hand.filter { !seen.contains($0.id) }
        return out
    }

    /// Displayed groups after filtering out cards that have left the hand; unknown cards trail as one group.
    func displayGroups(_ hand: [Card]) -> [HandGroup]? {
        guard let groups else { return nil }
        let inHand = Set(hand.map { $0.id })
        var used = Set<Int>()
        var out: [HandGroup] = []
        for g in groups {
            var ids = g.cardIDs.filter { inHand.contains($0) }
            ids = ids.filter { used.insert($0).inserted }
            guard !ids.isEmpty else { continue }
            var copy = g
            copy.cardIDs = ids
            out.append(copy)
        }
        let rest = ordered(hand).map { $0.id }.filter { !used.contains($0) }
        if !rest.isEmpty {
            out.append(HandGroup(id: Self.later, kind: nil, cardIDs: rest, complete: false, missing: 0, contractRelevant: false))
        }
        return out
    }

    /// A new deal: sorted once by suit, the expected starting state. Nothing else ever sorts by itself.
    func reset(hand: [Card]) {
        order = Solver.sortedBySuit(hand)
        groups = nil
        stack = []
        newIDs = []
    }

    /// Register newly arrived cards (appended at the end with a "yeni" badge for 3 s).
    func sync(hand: [Card]) {
        if order.isEmpty && !hand.isEmpty { reset(hand: hand); return }
        let known = Set(order)
        let added = hand.filter { !known.contains($0.id) }.map { $0.id }
        guard !added.isEmpty else { return }
        order += added
        newIDs.formUnion(added)
        let set = Set(added)
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            self?.newIDs.subtract(set)
        }
    }

    /// Restore a saved arrangement (autosave); cards not in it are appended by `ordered`.
    func restore(order saved: [Int]) {
        guard order.isEmpty || !saved.isEmpty else { return }
        order = saved
        groups = nil
        stack = []
    }

    private func push() {
        stack.append(Snap(order: order, groups: groups))
        if stack.count > depth { stack.removeFirst(stack.count - depth) }
    }

    @discardableResult
    func undo(hand: [Card]) -> Bool {
        guard let s = stack.popLast() else { return false }
        staggering = true
        // The hand may have changed since the snapshot (drew, discarded, laid off). Snapshot order is
        // de-duplicated, cards that left stay harmlessly stale (never shown, see `ordered`), and cards that
        // arrived since are appended, so undo can neither resurrect nor duplicate a card.
        var seen = Set<Int>()
        var restored = s.order.filter { seen.insert($0).inserted }
        restored += hand.map { $0.id }.filter { seen.insert($0).inserted }
        order = restored
        groups = s.groups
        endStagger()
        return true
    }

    private func stale(_ visible: [Int]) -> [Int] {
        let v = Set(visible)
        return order.filter { !v.contains($0) }
    }

    func move(_ id: Int, toIndex k: Int, hand: [Card]) {
        let vis = ordered(hand).map { $0.id }
        guard let from = vis.firstIndex(of: id) else { return }
        var v = vis
        v.remove(at: from)
        v.insert(id, at: max(0, min(k, v.count)))
        guard v != vis else { return }
        push()
        order = v + stale(vis)
        groups = nil
    }

    func nudge(_ id: Int, by delta: Int, hand: [Card]) {
        let vis = ordered(hand).map { $0.id }
        guard let from = vis.firstIndex(of: id) else { return }
        let to = from + delta
        guard to >= 0, to < vis.count else { return }
        move(id, toIndex: to, hand: hand)
    }

    func sortByRank(hand: [Card]) { applySort(Solver.sortedByRank(ordered(hand)), hand: hand) }
    func sortBySuit(hand: [Card]) { applySort(Solver.sortedBySuit(ordered(hand)), hand: hand) }

    private func applySort(_ ids: [Int], hand: [Card]) {
        let vis = ordered(hand).map { $0.id }
        push()
        staggering = true
        order = ids + stale(vis)
        groups = nil
        endStagger()
    }

    func autoArrange(hand: [Card], contract: Contract, config: RuleConfig) {
        let cards = ordered(hand)
        let arrangement = Solver.arrangeHand(hand: cards, contract: contract, config: config)
        let vis = cards.map { $0.id }
        push()
        staggering = true
        let covered = Set(arrangement.order)
        order = arrangement.order + vis.filter { !covered.contains($0) } + stale(vis)
        groups = arrangement.groups
        endStagger()
    }

    private func endStagger() {
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 900_000_000)
            self?.staggering = false
        }
    }
}

// MARK: - Hand

struct HandView: View {
    let hand: [Card]
    @ObservedObject var arrange: HandArrangeState
    /// The most cards she holds during this turn (see `HandLayout.plain`).
    let room: Int
    let containerWidth: CGFloat
    let cardW: CGFloat
    var selectedID: Int?
    var trayIDs: Set<Int> = []
    var hintIDs: Set<Int> = []
    /// Cards that are still on their way to the hand (see `TableMotion`): their place is kept free.
    var flyingIDs: Set<Int> = []
    let onTap: (Int) -> Void

    private static var railPad: CGFloat { pt(8) }
    static var headerHeight: CGFloat { pt(28 * Theme.letters) }

    // Drag state (a drag can never lose, play or discard a card).
    @State private var dragID: Int?
    @State private var dragStart: CGPoint = .zero
    @State private var grab: CGSize = .zero
    @State private var dragPoint: CGPoint = .zero
    @State private var hover: Int?
    /// The card of the last tap, and when it was.
    @State private var tapped: (id: Int, at: Date)?

    // MARK: Metrics shared with GameView

    static func layout(hand: [Card], room: Int, arrange: HandArrangeState, containerWidth: CGFloat, cardW: CGFloat) -> HandLayout {
        let inner = containerWidth - 2 * railPad
        guard let groups = arrange.displayGroups(hand) else {
            return HandLayout.plain(ids: arrange.ordered(hand).map { $0.id }, room: room, width: inner, cardW: cardW)
        }
        var specs = groups.map { g in
            HandLayout.GroupSpec(ids: g.cardIDs, caption: caption(for: g, cards: hand), missing: isOneShort(g))
        }
        // A card that is still to come goes to the loose cards at the end. Its place is kept free, so it moves no other card.
        let free = Array(repeating: HandLayout.free, count: max(0, room - hand.count))
        if groups.last?.id == HandArrangeState.later { specs[specs.count - 1].ids += free } else { specs.append(HandLayout.GroupSpec(ids: free)) }
        return HandLayout.grouped(groups: specs, width: inner, cardW: cardW)
    }

    /// Height of the hand once it holds `room` cards, whether they are arranged in groups or not.
    static func totalHeight(hand: [Card], room: Int, arrange: HandArrangeState, containerWidth: CGFloat, cardW: CGFloat) -> CGFloat {
        layout(hand: hand, room: room, arrange: arrange, containerWidth: containerWidth, cardW: cardW).size.height
            + headerHeight + 2 * railPad
    }

    /// Height of an unarranged hand of `n` cards. `GameScreen.tableScale` uses it to size the table for the worst case.
    static func estimatedHeight(cards n: Int, containerWidth: CGFloat, cardW: CGFloat) -> CGFloat {
        HandLayout.plain(ids: Array(0..<n), width: containerWidth - 2 * railPad, cardW: cardW).size.height
            + headerHeight + 2 * railPad
    }

    private static func isOneShort(_ g: HandGroup) -> Bool { !g.complete && g.missing == 1 && g.kind != nil }

    private static func caption(for g: HandGroup, cards: [Card]) -> String? {
        if isOneShort(g) { return L("group.missingOne") }
        if g.kind == nil {
            if g.cardIDs.count == 1, cards.first(where: { $0.id == g.cardIDs[0] })?.isJoker == true { return L("group.joker") }
            return g.id == HandArrangeState.later && g.cardIDs.count == 1 ? nil : L("group.loose")
        }
        guard let kind = g.kind else { return nil }
        let size = g.complete ? g.cardIDs.count : g.cardIDs.count + max(g.missing, 0)
        return L10n.groupName(kind: kind, size: kind == .pair ? 2 : size)
    }

    // MARK: Body

    var body: some View {
        let cards = arrange.ordered(hand)
        let ids = cards.map { $0.id }
        let base = Self.layout(hand: hand, room: room, arrange: arrange, containerWidth: containerWidth, cardW: cardW)
        let display = displayLayout(ids: ids, base: base)
        VStack(alignment: .leading, spacing: pt(4)) {
            Text(L("hand.title", hand.count))
                .font(Theme.label)
                .foregroundStyle(Theme.onFelt)
                .frame(height: Self.headerHeight - 4, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            ZStack(alignment: .topLeading) {
                ForEach(Array(display.gaps.enumerated()), id: \.offset) { _, f in
                    CardSlotView(width: cardW, plus: false)
                        .position(x: f.midX, y: f.midY)
                        .allowsHitTesting(false)
                }
                ForEach(Array(cards.enumerated()), id: \.element.id) { i, c in
                    cardView(c, index: i, layout: display)
                }
                ForEach(newCards(ids), id: \.self) { newBadge(on: $0, layout: display) }
                ForEach(Array(display.captions.enumerated()), id: \.offset) { _, cap in
                    Text(cap.text)
                        .font(Theme.label)
                        .foregroundStyle(Theme.onFelt)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .padding(.horizontal, pt(6))
                        .frame(width: cap.frame.width, height: cap.frame.height)
                        .background(Capsule().fill(Theme.feltEdge))
                        .position(x: cap.frame.midX, y: cap.frame.midY)
                        .allowsHitTesting(false)
                        .zIndex(2000)
                }
                if dragID != nil, hover != nil, let id = dragID, let f = display.frames[id], !arrange.isArranged {
                    insertionBar(at: f)
                } else if dragID != nil, let h = hover, arrange.isArranged, h < ids.count, let f = base.frames[ids[h]] {
                    insertionBar(at: f)
                }
            }
            .frame(width: containerWidth - 2 * Self.railPad, height: base.size.height, alignment: .topLeading)
            .coordinateSpace(name: "handArea")
        }
        .padding(Self.railPad)
        .frame(width: containerWidth, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: pt(20), style: .continuous).fill(Theme.feltDeep))
        .onNewValue(of: ids) { newIDs in
            if let d = dragID, !newIDs.contains(d) { cancelDrag() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(L("a11y.hand", hand.count))
    }

    private func displayLayout(ids: [Int], base: HandLayout) -> HandLayout {
        guard let d = dragID, let h = hover, !arrange.isArranged, ids.contains(d) else { return base }
        var order = ids.filter { $0 != d }
        order.insert(d, at: max(0, min(h, order.count)))
        return HandLayout.plain(ids: order, room: room, width: containerWidth - 2 * Self.railPad, cardW: cardW)
    }

    private func insertionBar(at f: CGRect) -> some View {
        VStack(spacing: 0) {
            Image(systemName: "arrowtriangle.down.fill")
                .font(.system(size: pt(16)))
                .foregroundStyle(Theme.accent)
            Rectangle().fill(Theme.accent).frame(width: pt(6), height: f.height)
        }
        .position(x: f.minX, y: f.minY + f.height / 2 - 8)
        .allowsHitTesting(false)
        .zIndex(3000)
    }

    private func newCards(_ ids: [Int]) -> [Int] {
        ids.filter { arrange.newIDs.contains($0) && !flyingIDs.contains($0) && $0 != dragID && $0 != selectedID }
    }

    /// It lies above all cards: when two have come at once, the second would cut the word on the first.
    @ViewBuilder
    private func newBadge(on id: Int, layout: HandLayout) -> some View {
        if let f = layout.frames[id], let place = layout.badge(on: id) {
            NewBadge(cardW: cardW)
                .frame(width: f.width, height: f.height, alignment: place)
                .position(x: f.midX, y: f.midY)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
                .zIndex(1000)
        }
    }

    @ViewBuilder
    private func cardView(_ c: Card, index i: Int, layout: HandLayout) -> some View {
        let f = layout.frames[c.id] ?? .zero
        let dragging = dragID == c.id
        let center = dragging ? CGPoint(x: dragPoint.x - grab.width, y: dragPoint.y - grab.height)
                              : CGPoint(x: f.midX, y: f.midY)
        let anim: Animation? = dragging ? nil
            : (arrange.staggering ? Theme.anim(0.3).delay(Double(i) * 0.03) : Theme.anim(0.2))
        CardView(c, width: cardW,
                 selected: selectedID == c.id,
                 inTray: trayIDs.contains(c.id),
                 raised: dragging)
            .overlay {
                if hintIDs.contains(c.id), selectedID != c.id {              // the picked card has moved up and has its own frame
                    RoundedRectangle(cornerRadius: cardW * 0.10, style: .continuous)
                        .strokeBorder(Theme.accent, lineWidth: 6)
                }
            }
            .spot(.card(c.id))
            .opacity(flyingIDs.contains(c.id) ? 0 : 1)
            .scaleEffect(dragging ? 1.08 : 1)
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { onTap(c.id) }
            // The gesture sits BEFORE .position so its hit area is the card, not the whole hand.
            .gesture(dragGesture(for: c.id, layout: layout))
            .position(x: center.x, y: center.y)
            .animation(anim, value: center)
            // The card she holds or has picked lies on top of everything, also of the names of the groups (2000).
            .zIndex(dragging ? 2600 : (selectedID == c.id ? 2500 : Double(i)))
    }

    // MARK: Drag (no long press: a 12 pt move starts the reorder, less is a tap)

    private func dragGesture(for id: Int, layout: HandLayout) -> some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named("handArea"))
            .onChanged { v in
                if let d = dragID, d != id { return }   // a second finger is ignored
                let dist = hypot(v.translation.width, v.translation.height)
                if dragID == nil {
                    guard dist >= 12 else { return }
                    let ids = arrange.ordered(hand).map { $0.id }
                    let base = Self.layout(hand: hand, room: room, arrange: arrange, containerWidth: containerWidth, cardW: cardW)
                    guard let f = base.frames[id], ids.contains(id) else { return }
                    dragID = id
                    dragStart = v.startLocation
                    grab = CGSize(width: v.startLocation.x - f.midX, height: v.startLocation.y - f.midY)
                    hover = ids.firstIndex(of: id)
                }
                dragPoint = v.location
                hover = nearestSlot(to: v.location, dragged: id)
            }
            .onEnded { v in
                let dist = hypot(v.translation.width, v.translation.height)
                if dragID == id {
                    let target = nearestSlot(to: v.location, dragged: id)
                    withAnimation(Theme.anim(0.2)) {
                        if let t = target { arrange.move(id, toIndex: t, hand: hand); Feedback.tap() }
                        cancelDrag()
                    }
                } else if dragID == nil, dist < 12 {
                    let twice = tapped.map { $0.id == id && v.time.timeIntervalSince($0.at) < SecondTap.moment + 0.1 } ?? false
                    tapped = (id, v.time)
                    SecondTap.isWelcome()                       // on the card beside it
                    if !twice { onTap(id) }
                }
            }
    }

    private func cancelDrag() { dragID = nil; hover = nil }

    /// Nearest gap wins, so there is no "missed" drop; far outside the rail the card springs home.
    private func nearestSlot(to p: CGPoint, dragged: Int) -> Int? {
        let ids = arrange.ordered(hand).map { $0.id }
        let base = Self.layout(hand: hand, room: room, arrange: arrange, containerWidth: containerWidth, cardW: cardW)
        let area = CGRect(x: 0, y: 0, width: containerWidth - 2 * Self.railPad, height: base.size.height)
        guard area.insetBy(dx: -60, dy: -60).contains(p) else { return nil }
        var best: (Int, CGFloat)?
        for (k, id) in ids.enumerated() {
            guard let f = base.frames[id] else { continue }
            let next = k + 1 < ids.count ? base.frames[ids[k + 1]] : nil
            let lastInRow = next == nil || abs((next?.minY ?? 0) - f.minY) > 1 || (next?.minX ?? 0) < f.minX
            let vw = lastInRow ? f.width : max(base.step, 1)
            let vh = f.height
            let cx = f.minX + vw / 2
            let cy = f.minY + min(vh, max(base.rowStepY, 1)) / 2
            let d = hypot(p.x - cx, (p.y - cy) * 0.8)
            if best == nil || d < best!.1 { best = (k, d) }
        }
        return best?.0
    }
}

/// "yeni" on a card that has just come.
private struct NewBadge: View {
    let cardW: CGFloat

    var body: some View {
        Text(L("hand.newBadge"))
            .font(.system(size: max(pt(17), cardW * 0.18), weight: .heavy, design: .rounded))
            .foregroundStyle(Theme.onAccent)
            .padding(.horizontal, pt(8)).padding(.vertical, 2)
            .background(Capsule().fill(Theme.accent))
            .overlay(Capsule().strokeBorder(Theme.cardEdge, lineWidth: 1.5))
            .fixedSize()
            .padding(.horizontal, pt(3))
            .offset(y: -cardW * 0.10)
    }
}

// MARK: - Toolbar

private struct ToolbarButtonStyle: ButtonStyle {
    var wide: Bool
    var height: CGFloat
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(wide ? Theme.button : Theme.label)
            .foregroundStyle(Theme.ink)
            .multilineTextAlignment(.center)
            .lineLimit(2)
            .minimumScaleFactor(0.9)
            .padding(.horizontal, pt(4))
            .frame(maxWidth: .infinity, minHeight: height)
            .background(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous)
                .fill(configuration.isPressed ? Theme.line : Theme.canvasDeep))
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
    }
}

/// Sırala · Otomatik Diz · Geri Al · İpucu, all with words. With a card selected the first two become
/// Sola taşı / Sağa taşı (the tap alternative to dragging).
struct HandToolbar: View {
    let hasSelection: Bool
    let wide: Bool
    /// Narrow phones (375 pt): two rows of two, so every label keeps a full-size button.
    var twoRows = false
    /// Height of one button.
    let button: CGFloat
    let onSort: () -> Void
    let onAuto: () -> Void
    let onLeft: () -> Void
    let onRight: () -> Void
    let onUndo: () -> Void
    let onHint: () -> Void

    /// Height of the toolbar; `GameScreen.metrics` uses it so the space cascade stays correct.
    static func height(twoRows: Bool, button: CGFloat) -> CGFloat { twoRows ? 2 * button + Theme.M.s : button }

    var body: some View {
        if twoRows {
            VStack(spacing: Theme.M.s) {
                HStack(spacing: Theme.M.s) { first; second }
                HStack(spacing: Theme.M.s) { third; fourth }
            }
        } else {
            HStack(spacing: Theme.M.s) { first; second; third; fourth }
        }
    }

    @ViewBuilder private var first: some View {
        if hasSelection { item(L("hand.moveLeft"), onLeft) } else { item(L("hand.sort"), menu: true, onSort) }
    }
    @ViewBuilder private var second: some View {
        if hasSelection { item(L("hand.moveRight"), onRight) } else { item(L("hand.autoArrange"), onAuto) }
    }
    private var third: some View { item(L("common.undo"), onUndo) }
    private var fourth: some View { item(L("hand.hint"), onHint) }

    /// `menu`: opens a choice, shown by a small arrow.
    private func item(_ text: String, menu: Bool = false, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: pt(5)) {
                Text(text)
                if menu { Image(systemName: "chevron.down").font(.system(size: pt(14), weight: .bold)) }
            }
        }
        .buttonStyle(ToolbarButtonStyle(wide: wide, height: button))
        .accessibilityLabel(text)
    }
}
