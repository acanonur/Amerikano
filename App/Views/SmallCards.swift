import SwiftUI
import AmerikanoCore

/// All groups on the table as small cards with large numbers, once there is no room for whole cards. A group that takes the card
/// she has picked is a button; a tap anywhere else is for what lies below.
struct SmallCards: View {
    let shown: SmallLayout.Shown
    /// The groups that take the card she has picked.
    let targetIDs: Set<Int>
    /// Cards that are still flying to a group (see `TableMotion`).
    let flyingIDs: Set<Int>
    let onTap: (Meld) -> Void
    @ObservedObject private var settings = AppSettings.shared
    @Environment(\.fingerHeight) private var finger

    private var gap: CGFloat { pt(SmallLayout.gap) }
    /// The space between two groups belongs to them as well. On a small phone that is too low for a finger, so a tap a little
    /// above or below a marked group counts too. Nothing moves for it.
    private var more: CGFloat { max(0, (finger - pt(SmallLayout.height * shown.scale) - gap) / 2) }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(shown.rows.indices, id: \.self) { i in
                HStack(spacing: 0) {
                    ForEach(shown.rows[i]) { m in
                        let marked = targetIDs.contains(m.id)
                        group(m, marked: marked, whole: shown.whole.contains(m.id))
                            .spot(.meld(m.id))
                            .padding(gap / 2)
                            .padding(.vertical, marked ? more : 0)
                            .contentShape(Rectangle())
                            .onTapGesture { onTap(m) }
                            .allowsHitTesting(marked)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel(MeldView.spoken(m))
                            .accessibilityHint(marked ? L("a11y.meldHint") : "")
                            .accessibilityAddTraits(marked ? .isButton : [])
                            .padding(.vertical, marked ? -more : 0)
                            .zIndex(marked ? 1 : 0)                 // its plus lies over the group beside it
                    }
                }
                .zIndex(shown.rows[i].contains { targetIDs.contains($0.id) } ? 1 : 0)
            }
        }
        .padding(-gap / 2)
    }

    private func group(_ m: Meld, marked: Bool, whole: Bool) -> some View {
        let k = shown.scale
        return ZStack(alignment: .topLeading) {
            ForEach(Array(zip(m.cards, SmallLayout.places(m, whole: whole))), id: \.0.id) { c, place in
                card(c, readable: place.readable, k)
                    .opacity(flyingIDs.contains(c.id) ? 0 : 1)
                    .offset(x: pt(place.x * k))
            }
        }
        .frame(width: pt(SmallLayout.width(m, whole: whole) * k), height: pt(SmallLayout.height * k), alignment: .topLeading)
        .overlay {
            if marked {
                RoundedRectangle(cornerRadius: pt(4 * k) + 4, style: .continuous).strokeBorder(Theme.accent, lineWidth: 5).padding(-4)
            }
        }
        .overlay(alignment: .topTrailing) {
            if marked {
                Text("+").font(.system(size: pt(24), weight: .heavy, design: .rounded)).foregroundStyle(Theme.onAccent)
                    .frame(width: pt(30), height: pt(30))
                    .background(Circle().fill(Theme.accent))
                    .overlay(Circle().strokeBorder(Theme.onAccent, lineWidth: 2))
                    .offset(x: pt(12), y: pt(-12))
            }
        }
    }

    private func card(_ c: Card, readable: Bool, _ k: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: pt(4 * k), style: .continuous)
        return shape.fill(Theme.cardFace)
            .overlay { shape.strokeBorder(Theme.cardEdge, lineWidth: 1) }
            .overlay(alignment: .topLeading) { if readable { sign(c, k) } }
            .frame(width: pt(SmallLayout.card * k), height: pt(SmallLayout.height * k))
    }

    /// The number over the suit. A joker only has its star.
    private func sign(_ c: Card, _ k: CGFloat) -> some View {
        VStack(spacing: 0) {
            if c.isJoker {
                Image(systemName: "star.fill").font(.system(size: pt(14 * k))).foregroundStyle(Theme.jokerInk)
                    .frame(width: pt(20 * k), height: pt(21 * k))
            } else {
                Text(c.rankLabel).font(.system(size: pt(17 * k), weight: .bold, design: .rounded))
                    .tracking(c.rank == 10 ? pt(-1.5 * k) : 0)          // or its 1 lies on the edge of the card
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: pt(20 * k), height: pt(20 * k))
                Text(c.suit?.symbol ?? "").font(.system(size: pt(14 * k)))
                    .frame(width: pt(20 * k), height: pt(16 * k))
            }
        }
        .foregroundStyle(Theme.suitColor(c.suit?.rawValue, fourColor: settings.fourColorDeck))
        .padding(.top, pt(k))
    }
}

/// Where the groups lie on the table, in points of a phone. The Android app has the same (SmallCards.kt).
enum SmallLayout {
    static let card: CGFloat = 28, height: CGFloat = 39, step: CGFloat = 21, edge: CGFloat = 6, gap: CGFloat = 10
    /// From numbers as large as on the cards in her hand down to the smallest that are easy to read.
    private static let scales: [CGFloat] = [2, 1.75, 1.5, 1.25]

    struct Shown {
        var rows: [[Meld]]
        var scale: CGFloat
        /// The long runs that show all their cards.
        var whole: Set<Int> = []
    }

    /// Where the cards of a group lie. In a long run the ones in the middle only show their edge, unless there is room for the
    /// `whole` run. Its ends, where cards can be added, and its jokers stay readable.
    static func places(_ m: Meld, whole: Bool = false) -> [(x: CGFloat, readable: Bool)] {
        let first = m.cards.firstIndex { !$0.isJoker } ?? 0, last = m.cards.lastIndex { !$0.isJoker } ?? 0
        let long = !whole && m.kind == .run && last - first > 3
        var x: CGFloat = 0
        return m.cards.indices.map { i in
            let readable = !long || i <= first || i >= last || m.cards[i].isJoker
            defer { x += readable ? step : edge }
            return (x, readable)
        }
    }

    static func width(_ m: Meld, whole: Bool = false) -> CGFloat { (places(m, whole: whole).last?.x ?? 0) + card }

    /// The largest cards with which all groups are in sight, and then as many long runs with all their cards as there is room for.
    /// Nil: the cards would be too small to read.
    static func arrange(_ melds: [Meld], width: CGFloat, height: CGFloat) -> Shown? {
        for scale in scales {
            guard var shown = fill(melds, whole: [], scale, width: width, height: height) else { continue }
            for m in melds where Self.width(m, whole: true) > Self.width(m) {
                if let more = fill(melds, whole: shown.whole.union([m.id]), scale, width: width, height: height) { shown = more }
            }
            return shown
        }
        return nil
    }

    /// One row after the other. Nil: a group is wider than a row, or there are too many rows.
    private static func fill(_ melds: [Meld], whole: Set<Int>, _ scale: CGFloat, width: CGFloat, height: CGFloat) -> Shown? {
        var rows: [[Meld]] = [[]], x: CGFloat = 0
        for m in melds {
            let w = Self.width(m, whole: whole.contains(m.id)) * scale
            if w > width { return nil }
            if x > 0, x + w > width { rows.append([]); x = 0 }
            rows[rows.count - 1].append(m)
            x += w + gap
        }
        return CGFloat(rows.count) * (Self.height * scale + gap) - gap <= height ? Shown(rows: rows, scale: scale, whole: whole) : nil
    }

    /// How high all groups are with whole cards: for every player a line with the name and the groups in rows, each with its name in
    /// a line below. `line`: the height of such a line; `card`: how wide the cards are. Infinite: one group is wider than the table.
    static func wholeHeight(_ owners: [[Meld]], card: CGFloat, width: CGFloat, line: CGFloat) -> CGFloat {
        let group = CardView.height(forWidth: card) + 22 + line, inner = width - 16
        let players = owners.map { melds -> CGFloat in
            var rows: CGFloat = 1, x: CGFloat = 0
            for m in melds {
                let w = MeldView.width(m, card: card, pad: 8, maxWidth: inner)
                if w > inner { return .infinity }
                if x > 0, x + w > inner { rows += 1; x = 0 }
                x += w + 8
            }
            return line + rows * (8 + group)
        }
        return 16 + players.reduce(0, +) + 8 * CGFloat(max(0, players.count - 1))
    }
}
