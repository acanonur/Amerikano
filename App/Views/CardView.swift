import SwiftUI
import AmerikanoCore

/// Kart yüzü. Büyük sol-üst köşe göstergesi, dört renkli deste, tepsi işareti, "yeni" rozeti,
/// yasal hedef çerçevesi. Kartlar hiçbir zaman soluklaştırılmaz (DESIGN.md §3.5, §6.5).
struct CardView: View {
    let card: Card
    let width: CGFloat
    var faceDown = false
    var selected = false
    var inTray = false
    var isNew = false
    var fourColor: Bool? = nil

    init(_ card: Card,
         width: CGFloat,
         faceDown: Bool = false,
         selected: Bool = false,
         inTray: Bool = false,
         isNew: Bool = false,
         fourColor: Bool? = nil) {
        self.card = card
        self.width = width
        self.faceDown = faceDown
        self.selected = selected
        self.inTray = inTray
        self.isNew = isNew
        self.fourColor = fourColor
    }

    static let aspect: CGFloat = 1.4
    static func height(forWidth w: CGFloat) -> CGFloat { (w * aspect).rounded() }

    private var height: CGFloat { Self.height(forWidth: width) }
    private var radius: CGFloat { width * 0.10 }
    private var edgeWidth: CGFloat { width >= pt(110) ? 2.5 : (width < pt(40) ? 1 : 1.5) }
    private var hidden: Bool { faceDown || card.isHidden }
    private var useFourColor: Bool { fourColor ?? AppSettings.shared.fourColorDeck }
    private var ink: Color { Theme.suitColor(card.suit?.rawValue, fourColor: useFourColor) }

    private var isTen: Bool { card.rank == 10 }
    private var rankText: String {
        switch card.rank {
        case 1: return "A"
        case 11: return "J"
        case 12: return "Q"
        case 13: return "K"
        default: return String(card.rank)
        }
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(hidden ? Theme.cardBack : Theme.cardFace)
            if hidden {
                lattice
            } else if card.isJoker {
                jokerFace
            } else {
                regularFace
            }
            if inTray && !hidden { ribbon }
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(Theme.cardEdge, lineWidth: edgeWidth)
            if selected {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Theme.accent, lineWidth: 4)
            }
        }
        .frame(width: width, height: height)
        .overlay(alignment: .bottom) {
            if isNew && !hidden {
                Text(L("hand.newBadge"))
                    .font(.system(size: max(pt(17), width * 0.18), weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, pt(8)).padding(.vertical, 2)
                    .background(Capsule().fill(Theme.accent))
                    .overlay(Capsule().strokeBorder(Theme.cardEdge, lineWidth: 1.5))
                    .offset(y: -width * 0.10)
            }
        }
        .offset(y: selected ? -HandLayout.liftRoom : 0)
        .shadow(color: .black.opacity(selected ? 0.36 : 0.18), radius: selected ? 14 : 8, y: 3)
        .animation(Theme.anim(0.15), value: selected)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(hidden ? L("a11y.faceDown") : L10n.cardName(card))
        .accessibilityValue(selected ? L("a11y.selected") : (inTray ? L("hand.inTray") : ""))
        .accessibilityHint(hidden ? "" : L("a11y.cardHint"))
    }

    // MARK: Faces

    private var regularFace: some View {
        ZStack(alignment: .topLeading) {
            VStack(alignment: .leading, spacing: -width * 0.03) {
                // The only sign with two digits is drawn narrower, as on printed cards: otherwise the next card in the hand covers its 0.
                Text(rankText)
                    .font(.system(size: width * 0.36, weight: isTen ? .heavy : .bold, design: .rounded))
                    .tracking(isTen ? -width * 0.03 : 0)
                    .lineLimit(1)
                    .fixedSize()
                    .scaleEffect(x: isTen ? 0.79 : 1, anchor: .leading)
                    .offset(x: isTen ? -width * 0.02 : 0)
                Text(card.suit?.symbol ?? "")
                    .font(.system(size: width * 0.28, weight: .regular))
            }
            .foregroundStyle(ink)
            .padding(.leading, width * 0.08)
            .padding(.top, width * 0.05)

            Text(card.suit?.symbol ?? "")
                .font(.system(size: width * 0.50))
                .foregroundStyle(ink)
                .padding(.trailing, width * 0.12)
                .padding(.bottom, height * 0.10)
                .frame(width: width, height: height, alignment: .bottomTrailing)
        }
    }

    private var jokerFace: some View {
        ZStack(alignment: .topLeading) {
            Image(systemName: "star.fill")
                .font(.system(size: width * 0.30))
                .foregroundStyle(Theme.jokerInk)
                .padding(.leading, width * 0.10).padding(.top, width * 0.10)
            VStack(spacing: width * 0.02) {
                CrownShape().fill(Theme.jokerInk)
                    .frame(width: width * 0.52, height: width * 0.36)
                Text("JOKER")
                    .font(.system(size: width * 0.15, weight: .heavy, design: .rounded))
                    .foregroundStyle(Theme.jokerInk)
            }
            .padding(.bottom, height * 0.12)
            .frame(width: width, height: height, alignment: .bottom)
        }
    }

    private var lattice: some View {
        ZStack {
            Canvas { ctx, size in
                var p = Path()
                let gap = size.width / 4
                var x = -size.height
                while x < size.width + size.height {
                    p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x + size.height, y: size.height))
                    p.move(to: CGPoint(x: x + size.height, y: 0)); p.addLine(to: CGPoint(x: x, y: size.height))
                    x += gap
                }
                ctx.stroke(p, with: .color(Theme.cardLattice), lineWidth: max(1.5, size.width * 0.02))
            }
            .clipShape(RoundedRectangle(cornerRadius: radius * 0.6, style: .continuous))
            .padding(width * 0.08)
            RoundedRectangle(cornerRadius: radius * 0.6, style: .continuous)
                .strokeBorder(Theme.cardLattice, lineWidth: max(2, width * 0.025))
                .padding(width * 0.08)
        }
    }

    /// On the tray: a gold band with a tick at the left edge, where the next card does not cover it.
    private var ribbon: some View {
        Image(systemName: "checkmark")
            .font(.system(size: width * 0.17, weight: .heavy))
            .foregroundStyle(Theme.onAccent)
            .padding(.leading, width * 0.09)
            .frame(width: width, height: width * 0.27, alignment: .leading)
            .background(Theme.accent)
            .offset(y: height * 0.42)
    }
}

private struct CrownShape: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.move(to: CGPoint(x: 0, y: h))
        p.addLine(to: CGPoint(x: 0, y: h * 0.25))
        p.addLine(to: CGPoint(x: w * 0.25, y: h * 0.6))
        p.addLine(to: CGPoint(x: w * 0.5, y: 0))
        p.addLine(to: CGPoint(x: w * 0.75, y: h * 0.6))
        p.addLine(to: CGPoint(x: w, y: h * 0.25))
        p.addLine(to: CGPoint(x: w, y: h))
        p.closeSubpath()
        return p
    }
}

/// Kesikli çizgili boş yuva ("bir kart eksik").
struct CardSlotView: View {
    let width: CGFloat
    let caption: String?

    init(width: CGFloat, caption: String?) { self.width = width; self.caption = caption }

    var body: some View {
        let h = CardView.height(forWidth: width)
        RoundedRectangle(cornerRadius: width * 0.10, style: .continuous)
            .strokeBorder(Theme.onFelt, style: StrokeStyle(lineWidth: 3, dash: [9, 6]))
            .frame(width: width, height: h)
            .overlay {
                VStack(spacing: pt(4)) {
                    Text("+").font(.system(size: width * 0.40, weight: .bold, design: .rounded))
                    if let caption {
                        Text(caption).font(Theme.label).multilineTextAlignment(.center)
                            .minimumScaleFactor(0.85).padding(.horizontal, pt(4))
                    }
                }
                .foregroundStyle(Theme.onFelt)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(caption ?? "")
    }
}
