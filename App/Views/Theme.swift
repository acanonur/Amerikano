import SwiftUI
import AmerikanoCore

enum Theme {
    static let felt = LinearGradient(colors: [Color(red: 0.05, green: 0.34, blue: 0.22), Color(red: 0.02, green: 0.2, blue: 0.14)],
                                     startPoint: .top, endPoint: .bottom)
    static let gold = Color(red: 0.96, green: 0.78, blue: 0.3)
    static let panel = Color.black.opacity(0.28)
}

struct CardView: View {
    let card: Card
    var faceDown = false
    var selected = false
    var dimmed = false
    var width: CGFloat = 54

    private var color: Color { card.suit?.isRed == true ? Color(red: 0.8, green: 0.1, blue: 0.12) : .black }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: width * 0.13)
                .fill(faceDown || card.isHidden ? AnyShapeStyle(LinearGradient(colors: [.indigo, .blue.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(Color.white))
            RoundedRectangle(cornerRadius: width * 0.13)
                .stroke(selected ? Theme.gold : Color.black.opacity(0.35), lineWidth: selected ? 3 : 1)
            if faceDown || card.isHidden {
                RoundedRectangle(cornerRadius: width * 0.08).stroke(Color.white.opacity(0.5), lineWidth: 1).padding(width * 0.08)
            } else if card.isJoker {
                VStack(spacing: 0) {
                    Text("🃏").font(.system(size: width * 0.5))
                    Text("JOKER").font(.system(size: width * 0.16, weight: .heavy)).foregroundStyle(.purple)
                }
            } else {
                VStack(spacing: 0) {
                    Text(card.rankLabel).font(.system(size: width * 0.42, weight: .bold, design: .rounded))
                    Text(card.suit?.symbol ?? "").font(.system(size: width * 0.42))
                }.foregroundStyle(color)
            }
        }
        .frame(width: width, height: width * 1.42)
        .opacity(dimmed ? 0.45 : 1)
        .offset(y: selected ? -10 : 0)
        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
        .animation(.easeOut(duration: 0.12), value: selected)
    }
}

/// Basit satır-kaydıran yerleşim.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        layout(subviews, width: proposal.width ?? 300).size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = layout(subviews, width: bounds.width)
        for (i, f) in r.frames.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + f.minX, y: bounds.minY + f.minY), proposal: .unspecified)
        }
    }

    private func layout(_ subviews: Subviews, width: CGFloat) -> (size: CGSize, frames: [CGRect]) {
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxW: CGFloat = 0
        var frames: [CGRect] = []
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > width, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            frames.append(CGRect(x: x, y: y, width: s.width, height: s.height))
            x += s.width + spacing; rowH = max(rowH, s.height); maxW = max(maxW, x)
        }
        return (CGSize(width: maxW, height: y + rowH), frames)
    }
}

struct MeldView: View {
    let meld: Meld
    var highlight = false
    var body: some View {
        HStack(spacing: -16) {
            ForEach(meld.cards) { CardView(card: $0, width: 32) }
        }
        .padding(.horizontal, 6).padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 8).fill(Color.black.opacity(0.25)))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(highlight ? Theme.gold : .clear, lineWidth: 2))
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.gold
    var text: Color = .black
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline).foregroundStyle(text)
            .padding(.horizontal, 16).padding(.vertical, 10)
            .frame(maxWidth: .infinity)
            .background(RoundedRectangle(cornerRadius: 12).fill(tint.opacity(configuration.isPressed ? 0.7 : 1)))
            .opacity(1)
    }
}
