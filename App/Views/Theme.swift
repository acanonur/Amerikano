import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// NOTE: This file is compiled for macOS by Tools/make_icon.swift. It must not import
// AmerikanoCore and every UIKit-only API must live inside `#if canImport(UIKit)`.

/// A fixed size from the design (points on a phone), larger on an iPad. See `Theme.unit`.
func pt(_ v: CGFloat) -> CGFloat { v * Theme.unit }

extension Color {
    /// 0xRRGGBB literal.
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }
}

enum Theme {
    /// Everything on an iPad is drawn a third larger: the same screens, held further away. 1 on phones.
    /// Set once by `AmerikanoApp`; views multiply every fixed size with it through `pt()`.
    static var unit: CGFloat = 1

    // MARK: Paper
    static let canvas = Color(hex: 0xFFF7EC)
    static let canvasDeep = Color(hex: 0xF6E7D2)
    static let surface = Color(hex: 0xFFFFFF)
    static let ink = Color(hex: 0x1A1614)
    static let inkSoft = Color(hex: 0x4A423C)
    static let line = Color(hex: 0xDCC9AE)

    // MARK: Brand
    static let primary = Color(hex: 0x8E2436)
    static let primaryPressed = Color(hex: 0x74192B)
    static let onPrimary = Color(hex: 0xFFFFFF)
    static let accent = Color(hex: 0xE6A62C)
    static let onAccent = Color(hex: 0x1A1614)
    static let success = Color(hex: 0x10663A)
    static let warning = Color(hex: 0x8A4B00)
    static let danger = Color(hex: 0xA31220)

    // MARK: Table
    static let felt = Color(hex: 0x2A6145)
    static let feltDeep = Color(hex: 0x1F4A35)
    static let feltEdge = Color(hex: 0x17382A)
    static let onFelt = Color(hex: 0xFFFFFF)

    // MARK: Cards
    static let cardFace = Color(hex: 0xFFFFFF)
    static let cardInk = Color(hex: 0x111111)
    static let cardBack = Color(hex: 0x8E2436)
    static let cardEdge = Color(hex: 0x3A2E24)
    static let cardLattice = Color(hex: 0xFFF6E7)
    static let jokerInk = Color(hex: 0x6A2E86)

    /// Suit.rawValue: 0 spades, 1 hearts, 2 diamonds, 3 clubs. nil = joker.
    static func suitColor(_ suitRawValue: Int?, fourColor: Bool) -> Color {
        guard let s = suitRawValue else { return jokerInk }
        let red = Color(hex: 0xA80D26), green = Color(hex: 0x10663A), blue = Color(hex: 0x0B4FA8)
        switch s {
        case 0: return cardInk
        case 1: return red
        case 2: return fourColor ? blue : red
        case 3: return fourColor ? green : cardInk
        default: return cardInk
        }
    }

    // MARK: Type (SF Rounded, Dynamic Type clamped to x1.35)
    private static func scaled(_ size: CGFloat) -> CGFloat {
        #if canImport(UIKit)
        return min(UIFontMetrics(forTextStyle: .body).scaledValue(for: size), size * 1.35)
        #else
        return size
        #endif
    }
    /// How much larger than normal the letters are on this phone: 1 to 1.35. Lines of text have to be that much higher.
    static var letters: CGFloat { max(1, scaled(100) / 100) }
    private static func font(_ size: CGFloat, _ weight: Font.Weight) -> Font {
        .system(size: scaled(size) * unit, weight: weight, design: .rounded)
    }
    #if canImport(UIKit)
    /// How wide a quiet button has to be for the longest word on it. SwiftUI breaks a word that is too long in two.
    static func buttonWidth(_ text: String, least: CGFloat) -> CGFloat {
        let font = UIFont.systemFont(ofSize: scaled(22) * unit, weight: .semibold)
        let longest = text.split(separator: " ").map { (String($0) as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        return max(least, longest.rounded(.up) + 2 * M.l + pt(4))
    }
    /// How wide a text is in the letters of `label`.
    static func labelWidth(_ text: String) -> CGFloat {
        let plain = UIFont.systemFont(ofSize: scaled(18) * unit, weight: .semibold)
        let font = plain.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 0) } ?? plain
        return (text as NSString).size(withAttributes: [.font: font]).width
    }
    #endif
    static func display(_ s: CGFloat = 40) -> Font { font(s, .bold) }
    static var title: Font { font(30, .bold) }
    static var headline: Font { font(26, .semibold) }
    static var body: Font { font(20, .regular) }
    static var bodyStrong: Font { font(20, .semibold) }
    static var button: Font { font(22, .semibold) }
    static var buttonLarge: Font { font(24, .semibold) }
    /// The phone's own letters, as on Apple's button.
    static var buttonPlain: Font { .system(size: scaled(22) * unit, weight: .medium) }
    static var label: Font { font(18, .semibold) }
    /// The same in its normal size, also on a phone with large letters.
    static var labelPlain: Font { .system(size: 18 * unit, weight: .semibold, design: .rounded) }
    static var number: Font { font(22, .semibold).monospacedDigit() }
    static var small: Font { font(17, .regular) }

    // MARK: Metrics
    enum M {
        static var xs: CGFloat { pt(4) }
        static var s: CGFloat { pt(8) }
        static var m: CGFloat { pt(12) }
        static var l: CGFloat { pt(16) }
        static var xl: CGFloat { pt(24) }
        static var gutter: CGFloat { pt(16) }
        static var minTap: CGFloat { pt(56) }
        /// The least height of a button on the glass, however small the table is drawn.
        static let finger: CGFloat = 48
        static var buttonPrimary: CGFloat { pt(68) }
        static var buttonSecondary: CGFloat { pt(60) }
        static var buttonQuiet: CGFloat { pt(56) }
        static var coachBanner: CGFloat { pt(88) }
        static var radiusChip: CGFloat { pt(14) }
        static var radiusButton: CGFloat { pt(18) }
        static var radiusPanel: CGFloat { pt(20) }
        static var radiusTray: CGFloat { pt(24) }
    }

    // MARK: Motion
    /// Hook set by AppSettings so this file needs no dependency on it. Returns the game-speed multiplier.
    static var animationScale: () -> Double = { 1 }

    static var reduceMotionEnabled: Bool {
        #if canImport(UIKit)
        return UIAccessibility.isReduceMotionEnabled
        #else
        return false
        #endif
    }

    /// Base duration multiplied by the game speed; `.linear(duration: 0)` under Reduce Motion.
    static func anim(_ base: Double = 0.3) -> Animation {
        if reduceMotionEnabled { return .linear(duration: 0) }
        return .easeInOut(duration: base * animationScale())
    }

    // MARK: People at the table (white text on each has at least 4.5 : 1)
    static let people: [Color] = [Color(hex: 0x8E2436), Color(hex: 0x0B4FA8), Color(hex: 0x6A2E86), Color(hex: 0x8A4B00), Color(hex: 0x0F6B6B)]
    static func person(_ seat: Int) -> Color { people[((seat % people.count) + people.count) % people.count] }
}

extension View {
    /// For the pages with the green table: the clock and the battery at the top are white there. Everything the app draws keeps
    /// its colours. A sheet above such a page says `.preferredColorScheme(.light)`.
    func whiteClock(_ white: Bool = true) -> some View { environment(\.colorScheme, .light).preferredColorScheme(white ? .dark : .light) }
}

// MARK: - Button styles

/// 48 pt on the glass, measured in the points of the place where it is used. The card table is drawn smaller on a small
/// phone (`GameScreen.tableScale`); a finger stays as big as it is, so buttons there have to be higher.
private struct FingerHeightKey: EnvironmentKey { static let defaultValue: CGFloat = 0 }
extension EnvironmentValues {
    var fingerHeight: CGFloat {
        get { self[FingerHeightKey.self] }
        set { self[FingerHeightKey.self] = newValue }
    }
}

private struct ButtonBody: View {
    @Environment(\.fingerHeight) private var finger
    let configuration: ButtonStyleConfiguration
    var fill: Color
    var text: Color
    var border: Color? = nil
    var borderWidth: CGFloat = 0
    var font: Font
    var height: CGFloat
    var scaleOnPress = false
    /// As high as the place it is put in, so that two buttons next to each other look like a pair.
    var fills = false
    var side: CGFloat = Theme.M.l

    var body: some View {
        configuration.label
            .font(font)
            .foregroundStyle(text)
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.85)
            .padding(.horizontal, side)
            .padding(.vertical, Theme.M.xs)          // two lines keep a little distance from the edge
            .frame(maxWidth: .infinity, minHeight: max(height, finger), maxHeight: fills ? .infinity : nil)
            .background(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous).fill(fill))
            .overlay {
                if let border {
                    RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous)
                        .strokeBorder(border, lineWidth: borderWidth)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous))
            .scaleEffect(scaleOnPress && configuration.isPressed ? 0.92 : 1)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var tint: Color = Theme.primary
    var text: Color = Theme.onPrimary
    var fills = false
    var side: CGFloat = Theme.M.l
    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let fill: Color = tint == Theme.primary ? (pressed ? Theme.primaryPressed : Theme.primary) : tint
        ButtonBody(configuration: configuration, fill: fill, text: text,
                   font: Theme.buttonLarge, height: Theme.M.buttonPrimary, fills: fills, side: side)
            .brightness(pressed && tint != Theme.primary ? -0.12 : 0)
    }
}

struct ReadyButtonStyle: ButtonStyle {
    var fills = false
    /// In the place of a quiet button.
    var low = false
    var side: CGFloat = Theme.M.l
    func makeBody(configuration: Configuration) -> some View {
        ButtonBody(configuration: configuration, fill: Theme.accent, text: Theme.onAccent,
                   font: low ? Theme.button : Theme.buttonLarge, height: low ? Theme.M.buttonQuiet : Theme.M.buttonPrimary, fills: fills, side: side)
            .brightness(configuration.isPressed ? -0.1 : 0)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var fills = false
    var side: CGFloat = Theme.M.l
    func makeBody(configuration: Configuration) -> some View {
        ButtonBody(configuration: configuration,
                   fill: configuration.isPressed ? Theme.canvasDeep : Theme.surface,
                   text: Theme.primary, border: Theme.primary, borderWidth: 2.5,
                   font: Theme.button, height: Theme.M.buttonSecondary, fills: fills, side: side)
    }
}

/// Google's button has to look as Google asks (https://developers.google.com/identity/branding-guidelines): the "G" in its own colours
/// on white, a grey frame, dark letters.
struct GoogleButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ButtonBody(configuration: configuration,
                   fill: configuration.isPressed ? Color(hex: 0xF2F2F2) : Color.white,
                   text: Color(hex: 0x1F1F1F), border: Color(hex: 0x747775), borderWidth: 1.5,
                   font: Theme.buttonPlain, height: Theme.M.buttonSecondary)
    }
}

struct QuietButtonStyle: ButtonStyle {
    var fills = false
    var side: CGFloat = Theme.M.l
    func makeBody(configuration: Configuration) -> some View {
        ButtonBody(configuration: configuration, fill: Theme.canvasDeep, text: Theme.ink,
                   font: Theme.button, height: Theme.M.buttonQuiet, scaleOnPress: true, fills: fills, side: side)
    }
}

struct OnFeltButtonStyle: ButtonStyle {
    var fills = false
    func makeBody(configuration: Configuration) -> some View {
        ButtonBody(configuration: configuration, fill: Color.white, text: Theme.ink,
                   font: Theme.button, height: Theme.M.buttonSecondary, scaleOnPress: true, fills: fills)
            .brightness(configuration.isPressed ? -0.06 : 0)
    }
}

struct DestructiveTextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ButtonBody(configuration: configuration,
                   fill: configuration.isPressed ? Theme.canvasDeep : Color.clear,
                   text: Theme.danger, border: Theme.danger, borderWidth: 2,
                   font: Theme.button, height: Theme.M.buttonQuiet)
    }
}

/// surface + radiusPanel + shadow. The shadow belongs to the panel alone: on the whole view it would also lie around every
/// word and button inside of it.
struct PanelBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: Theme.M.radiusPanel, style: .continuous).fill(Theme.surface)
                .shadow(color: .black.opacity(0.12), radius: 6, y: 2))
    }
}

extension View {
    func panelBackground() -> some View { modifier(PanelBackground()) }
}

/// Basit satır-kaydıran yerleşim.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    /// A row that is not full stands in the middle.
    var centered = false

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
        if centered {
            for row in Dictionary(grouping: frames.indices, by: { frames[$0].minY }).values {
                let free = maxW - spacing - (row.map { frames[$0].maxX }.max() ?? 0)
                for i in row { frames[i].origin.x += free / 2 }
            }
        }
        return (CGSize(width: maxW, height: y + rowH), frames)
    }
}
