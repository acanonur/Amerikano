import SwiftUI
import AmerikanoCore

/// Masaya açılmış bir grup: koyu yeşil zemin, örtüşmesi en fazla %42 olan kartlar, altında düz Türkçe başlık.
struct MeldView: View {
    let meld: Meld
    let width: CGFloat
    var highlighted = false
    var showCaption = true
    var maxWidth: CGFloat? = nil
    /// Cards that are still flying to this group (see `TableMotion`).
    var flyingIDs: Set<Int> = []

    init(_ meld: Meld, width: CGFloat, highlighted: Bool = false, showCaption: Bool = true, maxWidth: CGFloat? = nil, flyingIDs: Set<Int> = []) {
        self.meld = meld
        self.width = width
        self.highlighted = highlighted
        self.showCaption = showCaption
        self.maxWidth = maxWidth
        self.flyingIDs = flyingIDs
    }

    static func caption(for meld: Meld) -> String {
        L10n.groupName(kind: meld.kind, size: meld.cards.count)
    }

    /// Kart aralığı: örtüşme en fazla %42; dar alanda daha da sıkışır.
    private var step: CGFloat {
        let ideal = width * 0.58
        guard let maxWidth, meld.cards.count > 1 else { return ideal }
        let inner = maxWidth - 2 * pad
        return min(ideal, max(width * 0.36, (inner - width) / CGFloat(meld.cards.count - 1)))
    }
    private var pad: CGFloat { pt(8) }
    private var cardH: CGFloat { CardView.height(forWidth: width) }
    private var innerWidth: CGFloat { width + step * CGFloat(max(0, meld.cards.count - 1)) }

    var body: some View {
        VStack(alignment: .leading, spacing: pt(6)) {
            ZStack(alignment: .topLeading) {
                ForEach(Array(meld.cards.enumerated()), id: \.element.id) { i, c in
                    CardView(c, width: width)
                        .opacity(flyingIDs.contains(c.id) ? 0 : 1)
                        .offset(x: CGFloat(i) * step)
                }
            }
            .frame(width: innerWidth, height: cardH, alignment: .topLeading)
            if showCaption {
                Text(Self.caption(for: meld))
                    .font(Theme.label)
                    .foregroundStyle(Theme.onFelt)
                    .lineLimit(1)
            }
        }
        .padding(pad)
        .background(RoundedRectangle(cornerRadius: pt(16), style: .continuous).fill(Theme.feltDeep))
        .overlay {
            if highlighted {
                RoundedRectangle(cornerRadius: pt(16), style: .continuous).strokeBorder(Theme.accent, lineWidth: 5)
            }
        }
        .overlay(alignment: .topTrailing) {
            if highlighted {
                Text("+")
                    .font(.system(size: pt(28), weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.onAccent)
                    .frame(width: pt(36), height: pt(36))
                    .background(Circle().fill(Theme.accent))
                    .overlay(Circle().strokeBorder(Theme.onAccent, lineWidth: 2))
                    .offset(x: 6, y: -6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("a11y.meld", Self.caption(for: meld), meld.cards.map { L10n.cardName($0) }.joined(separator: ", ")))
        .accessibilityHint(highlighted ? L("a11y.meldHint") : "")
        .accessibilityAddTraits(highlighted ? .isButton : [])
    }
}
