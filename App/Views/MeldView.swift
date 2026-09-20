import SwiftUI
import AmerikanoCore

/// Masaya açılmış bir grup: koyu yeşil zemin, örtüşmesi en fazla %42 olan kartlar, altında düz Türkçe başlık.
struct MeldView: View {
    let meld: Meld
    let width: CGFloat
    var highlighted = false
    var showCaption = true
    var maxWidth: CGFloat? = nil

    init(_ meld: Meld, width: CGFloat, highlighted: Bool = false, showCaption: Bool = true, maxWidth: CGFloat? = nil) {
        self.meld = meld
        self.width = width
        self.highlighted = highlighted
        self.showCaption = showCaption
        self.maxWidth = maxWidth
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
    private var pad: CGFloat { 8 }
    private var cardH: CGFloat { CardView.height(forWidth: width) }
    private var innerWidth: CGFloat { width + step * CGFloat(max(0, meld.cards.count - 1)) }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                ForEach(Array(meld.cards.enumerated()), id: \.element.id) { i, c in
                    CardView(c, width: width)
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
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.feltDeep))
        .overlay {
            if highlighted {
                RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.success, lineWidth: 4)
            }
        }
        .overlay(alignment: .topTrailing) {
            if highlighted {
                Text("+")
                    .font(.system(size: 28, weight: .heavy, design: .rounded))
                    .foregroundStyle(.white)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Theme.success))
                    .overlay(Circle().strokeBorder(.white, lineWidth: 2))
                    .offset(x: 6, y: -6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("a11y.meld", Self.caption(for: meld), meld.cards.map { L10n.cardName($0) }.joined(separator: ", ")))
        .accessibilityHint(highlighted ? L("a11y.meldHint") : "")
        .accessibilityAddTraits(highlighted ? .isButton : [])
    }
}
