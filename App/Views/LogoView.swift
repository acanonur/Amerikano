import SwiftUI

// Self-contained (SwiftUI + Theme). Compiled for macOS by Tools/make_icon.swift.
// Geometry: docs/DESIGN.md §2.2, 1024 x 1024 grid.

private enum LogoGeo {
    static let burgundy = Color(hex: 0x8E2436)
    static let cream = Color(hex: 0xFFF6E7)
    static let petal = Color(hex: 0xB31E32)
    static let stem = Color(hex: 0x2E6B4B)

    static let cardRect = CGRect(x: 352, y: 300, width: 320, height: 460)
    static let radius: CGFloat = 40
    static let pivot = CGPoint(x: 512, y: 820)

    static func card(rotation degrees: Double) -> Path {
        let p = Path(roundedRect: cardRect, cornerRadius: radius, style: .continuous)
        guard degrees != 0 else { return p }
        let t = CGAffineTransform(translationX: pivot.x, y: pivot.y)
            .rotated(by: degrees * .pi / 180)
            .translatedBy(x: -pivot.x, y: -pivot.y)
        return p.applying(t)
    }

    static var tulip: Path {
        var p = Path()
        p.move(to: CGPoint(x: 512, y: 628))
        p.addCurve(to: CGPoint(x: 424, y: 428), control1: CGPoint(x: 444, y: 600), control2: CGPoint(x: 410, y: 510))
        p.addQuadCurve(to: CGPoint(x: 436, y: 376), control: CGPoint(x: 420, y: 402))
        p.addQuadCurve(to: CGPoint(x: 474, y: 450), control: CGPoint(x: 456, y: 428))
        p.addQuadCurve(to: CGPoint(x: 512, y: 352), control: CGPoint(x: 486, y: 380))
        p.addQuadCurve(to: CGPoint(x: 550, y: 450), control: CGPoint(x: 538, y: 380))
        p.addQuadCurve(to: CGPoint(x: 588, y: 376), control: CGPoint(x: 568, y: 428))
        p.addQuadCurve(to: CGPoint(x: 600, y: 428), control: CGPoint(x: 604, y: 402))
        p.addCurve(to: CGPoint(x: 512, y: 628), control1: CGPoint(x: 614, y: 510), control2: CGPoint(x: 580, y: 600))
        p.closeSubpath()
        return p
    }

    static var stemLine: Path {
        var p = Path()
        p.move(to: CGPoint(x: 512, y: 628))
        p.addLine(to: CGPoint(x: 512, y: 700))
        return p
    }

    static var leftLeaf: Path {
        var p = Path()
        p.move(to: CGPoint(x: 508, y: 698))
        p.addQuadCurve(to: CGPoint(x: 508, y: 654), control: CGPoint(x: 428, y: 660))
        p.addQuadCurve(to: CGPoint(x: 508, y: 698), control: CGPoint(x: 470, y: 674))
        p.closeSubpath()
        return p
    }

    static var rightLeaf: Path {
        leftLeaf.applying(CGAffineTransform(a: -1, b: 0, c: 0, d: 1, tx: 1024, ty: 0))
    }
}

private struct FixedPath: Shape {
    let source: Path
    func path(in rect: CGRect) -> Path { source }
}

struct LogoView: View {
    enum Style { case full, mono(ink: Color, paper: Color) }

    let size: CGFloat
    var style: Style = .full

    init(size: CGFloat, style: Style = .full) { self.size = size; self.style = style }

    /// Without the empty space above and below the drawing, so that a page has more room for its words.
    func tight() -> some View { padding(.top, -size * 0.24).padding(.bottom, -size * 0.18) }

    private var k: CGFloat { size / 1024 }
    private func scaled(_ p: Path) -> Path { p.applying(CGAffineTransform(scaleX: k, y: k)) }

    var body: some View {
        ZStack {
            switch style {
            case .full: full
            case .mono(let ink, let paper): mono(ink: ink, paper: paper)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    /// Fill plus an *inside* stroke of `width` units.
    @ViewBuilder
    private func card(_ path: Path, fill: Color, stroke: Color, width: CGFloat = 12) -> some View {
        let shape = FixedPath(source: scaled(path))
        ZStack {
            shape.fill(fill)
            shape.stroke(stroke, lineWidth: width * 2 * k).clipShape(shape)
        }
    }

    private var full: some View {
        ZStack {
            card(LogoGeo.card(rotation: -20), fill: LogoGeo.burgundy, stroke: LogoGeo.cream)
            card(LogoGeo.card(rotation: 20), fill: LogoGeo.burgundy, stroke: LogoGeo.cream)
            card(LogoGeo.card(rotation: 0), fill: LogoGeo.cream, stroke: LogoGeo.burgundy)
            FixedPath(source: scaled(LogoGeo.stemLine))
                .stroke(LogoGeo.stem, style: StrokeStyle(lineWidth: 16 * k, lineCap: .round))
            FixedPath(source: scaled(LogoGeo.leftLeaf)).fill(LogoGeo.stem)
            FixedPath(source: scaled(LogoGeo.rightLeaf)).fill(LogoGeo.stem)
            FixedPath(source: scaled(LogoGeo.tulip)).fill(LogoGeo.petal)
        }
    }

    private func mono(ink: Color, paper: Color) -> some View {
        let front = LogoGeo.card(rotation: 0)
        var cut = front
        cut.addPath(LogoGeo.tulip)   // even-odd: the tulip becomes a hole in the ink card
        return ZStack {
            FixedPath(source: scaled(LogoGeo.card(rotation: -20))).fill(ink)
            FixedPath(source: scaled(LogoGeo.card(rotation: 20))).fill(ink)
            FixedPath(source: scaled(front)).stroke(paper, lineWidth: 22 * k)
            FixedPath(source: scaled(front)).fill(paper)     // backs the hole so the back cards do not show through
            FixedPath(source: scaled(cut)).fill(ink, style: FillStyle(eoFill: true))
        }
    }
}

/// Logo above the game name; optional `Amerikano · Küt` line.
struct Wordmark: View {
    let size: CGFloat
    var showSubtitle = true
    init(size: CGFloat, showSubtitle: Bool = true) { self.size = size; self.showSubtitle = showSubtitle }

    var body: some View {
        VStack(spacing: Theme.M.s) {
            LogoView(size: size)
            Text("Bir El Daha")
                .font(Theme.display(40))
                .foregroundStyle(Theme.primary)
            if showSubtitle {
                Text("Amerikano · Küt")
                    .font(Theme.body)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Full-bleed 1024 icon art, used only by the generator (and previews).
struct AppIconView: View {
    let size: CGFloat
    init(size: CGFloat = 1024) { self.size = size }

    var body: some View {
        let k = size / 1024
        ZStack {
            LinearGradient(colors: [Color(hex: 0x8E2436), Color(hex: 0x5C1420)],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            // Fan bounding box is centred at y = 547; scale 1.15 about that point, then move it to y = 496.
            LogoView(size: size)
                .scaleEffect(1.15, anchor: UnitPoint(x: 0.5, y: 547.0 / 1024.0))
                .offset(y: (496 - 547) * k)
        }
        .frame(width: size, height: size)
        .clipped()
    }
}
