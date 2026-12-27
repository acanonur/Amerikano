import SwiftUI
import AmerikanoCore

/// All groups on the table in short, for the moments in which there is no room for whole cards: on a phone that is while the
/// others play and while she draws. "7 ♠♥♦" is a set, "3 4 5 ♠" a run. The letters are as large as the room allows.
struct MiniGroups: View {
    let melds: [Meld]
    /// The groups that take the card she has picked.
    let targetIDs: Set<Int>
    /// Cards that are still flying to a group (see `TableMotion`).
    let flyingIDs: Set<Int>
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        GeometryReader { geo in
            let shown = MiniLayout.arrange(melds, targets: targetIDs, width: geo.size.width / Theme.unit, height: geo.size.height / Theme.unit)
            VStack(alignment: .leading, spacing: pt(MiniLayout.gap)) {
                ForEach(shown.rows.indices, id: \.self) { i in
                    HStack(spacing: pt(MiniLayout.gap)) {
                        ForEach(shown.rows[i]) { group($0, shown.scale).spot(.meld($0.id)) }
                        if shown.more > 0, i == shown.rows.count - 1 {
                            Text(L("table.more", shown.more))
                                .font(letters(shown.scale, .semibold)).foregroundStyle(Theme.onFelt)
                                .lineLimit(1).minimumScaleFactor(0.6)
                                .frame(width: pt(MiniLayout.more * shown.scale), height: pt(MiniLayout.line * shown.scale), alignment: .leading)
                        }
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .leading)
        }
    }

    private func letters(_ scale: CGFloat, _ weight: Font.Weight) -> Font { .system(size: pt(17 * scale), weight: weight, design: .rounded) }

    private func color(_ sign: MiniLayout.Sign) -> Color {
        if sign.text == MiniLayout.star { return Theme.jokerInk }
        return sign.suit.map { Theme.suitColor($0.rawValue, fourColor: settings.fourColorDeck) } ?? Theme.ink
    }

    private func group(_ m: Meld, _ scale: CGFloat) -> some View {
        let coming = m.cards.allSatisfy { flyingIDs.contains($0.id) }
        return HStack(spacing: 0) {
            if targetIDs.contains(m.id) {
                Text("+").font(letters(scale, .heavy)).foregroundStyle(Theme.onAccent)
                    .frame(width: pt(MiniLayout.plus * scale), height: pt(MiniLayout.line * scale))
                    .background(Theme.accent)
            }
            HStack(spacing: 0) {
                ForEach(Array(MiniLayout.signs(m).enumerated()), id: \.offset) { _, sign in
                    Text(sign.text)
                        .font(letters(scale, .bold))
                        .foregroundStyle(color(sign))
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .opacity(coming || sign.card.map(flyingIDs.contains) == true ? 0 : 1)
                        .frame(width: pt(sign.width * scale))
                }
            }
            .padding(.horizontal, pt(MiniLayout.side * scale))
        }
        .frame(height: pt(MiniLayout.line * scale))
        .background(coming ? Theme.feltEdge : .white)
        .clipShape(RoundedRectangle(cornerRadius: pt(6), style: .continuous))
    }
}

/// What the short groups say and where they stand, in points of a phone. The Android app has the same (MiniGroups.kt).
enum MiniLayout {
    static let star = "★"
    static let line: CGFloat = 22, gap: CGFloat = 4, side: CGFloat = 3, plus: CGFloat = 18, more: CGFloat = 104
    private static let scales: [CGFloat] = [1.75, 1.5, 1.25, 1]

    /// `card`: the card a sign stands for, which may still be on its way. Nil: it stands for the whole group.
    struct Sign {
        var text: String
        var suit: Suit?
        var card: Int?
        var width: CGFloat
    }

    struct Shown {
        /// The last row also has the note about the groups there is no room for.
        var rows: [[Meld]]
        var scale: CGFloat
        var more: Int
    }

    /// A set names its number once, a run its suit. A long run only says where it begins and where it ends.
    static func signs(_ m: Meld) -> [Sign] {
        func number(_ rank: Int, _ suit: Suit?, _ card: Int?) -> Sign {
            Sign(text: Card(id: -1, suit: suit, rank: rank).rankLabel, suit: suit, card: card, width: rank == 10 ? 24 : 16)
        }
        func symbol(_ suit: Suit?, _ card: Int?) -> Sign { Sign(text: suit?.symbol ?? star, suit: suit, card: card, width: suit == nil ? 16 : 14) }

        guard m.kind == .run, let first = m.cards.firstIndex(where: { !$0.isJoker }), let last = m.cards.lastIndex(where: { !$0.isJoker }) else {
            return [number(m.rank, nil, nil)] + m.cards.map { symbol($0.suit, $0.id) }
        }
        let suit = m.cards[first].suit
        let all = m.cards.map { $0.isJoker ? symbol(nil, $0.id) : number($0.rank, suit, $0.id) }
        let dots = Sign(text: "…", suit: suit, card: nil, width: 14)
        return (last - first > 3 ? all[...first] + [dots] + all[last...] : all[...]) + [symbol(suit, nil)]
    }

    static func width(_ m: Meld, marked: Bool) -> CGFloat { signs(m).reduce(2 * side + (marked ? plus : 0)) { $0 + $1.width } }

    /// The largest letters with which all groups fit. If they never do, some are only counted, but none that takes her card.
    static func arrange(_ melds: [Meld], targets: Set<Int>, width: CGFloat, height: CGFloat) -> Shown {
        func place(_ groups: [Meld]) -> Shown {
            /// The first `count` groups, and the note if these are not all. Nil: there is no room for that.
            func rows(_ count: Int, _ scale: CGFloat) -> [[Meld]]? {
                var out: [[Meld]] = [[]], x: CGFloat = 0
                for i in 0..<min(count + 1, groups.count) {
                    let w = scale * (i < count ? Self.width(groups[i], marked: targets.contains(groups[i].id)) : more)
                    if x > 0, x + w > width - 2 { out.append([]); x = 0 }
                    if w > width - 2 { return nil }
                    if i < count { out[out.count - 1].append(groups[i]) }
                    x += w + gap
                }
                return CGFloat(out.count) * (line * scale + gap) - gap <= height ? out : nil
            }
            for scale in scales { if let all = rows(groups.count, scale) { return Shown(rows: all, scale: scale, more: 0) } }
            let count = groups.indices.last { rows($0, 1) != nil } ?? 0
            return Shown(rows: rows(count, 1) ?? [[]], scale: 1, more: groups.count - count)
        }
        let shown = place(melds)
        guard melds.suffix(shown.more).contains(where: { targets.contains($0.id) }) else { return shown }
        return place(melds.filter { targets.contains($0.id) } + melds.filter { !targets.contains($0.id) })
    }
}
