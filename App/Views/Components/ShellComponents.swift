import SwiftUI

// Shared building blocks for the paper screens (Login, Home, New game, Settings, Rules, Online).
// Owned by SHELL. Everything here is big, labelled with words and high contrast.

/// Back button + big title, used at the top of every paper screen that is not Home/Login.
struct ShellHeader: View {
    let title: String
    var onBack: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.M.m) {
            if let onBack {
                Button(action: onBack) {
                    HStack(spacing: Theme.M.s) {
                        Image(systemName: "chevron.left").font(.system(size: pt(20), weight: .bold))
                        Text(L("common.back"))
                    }
                }
                .buttonStyle(QuietButtonStyle())
                .frame(width: pt(160))
            }
            Text(title)
                .font(Theme.title)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
        }
    }
}

private struct RollKey: EnvironmentKey { static let defaultValue: (String, UnitPoint?) -> Void = { _, _ in } }
extension EnvironmentValues {
    /// Rolls the page until the part with this id is at the top (for what is unfolded below the edge of the screen), or, without a
    /// place, just so far that the whole part is in sight.
    var roll: (String, UnitPoint?) -> Void {
        get { self[RollKey.self] }
        set { self[RollKey.self] = newValue }
    }
}

/// A page longer than the screen. Its parts can ask it to `roll`.
struct RollingPage<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollViewReader { reader in
            ScrollView { content }
                // What rolls up does not run into the clock and the battery sign.
                .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 0).background(Theme.canvas, ignoresSafeAreaEdges: .top) }
                .environment(\.roll, { id, place in withAnimation(Theme.anim(0.3)) { reader.scrollTo(id, anchor: place) } })
        }
    }
}

/// What she fills in and the button that goes with it: both stay in sight while the keyboard is open. (The phone itself only takes
/// care of the line she types in.) `more`: changes when something is added.
struct AboveKeyboard<Content: View>: View {
    var more = false
    @ViewBuilder var content: Content
    @Environment(\.roll) private var roll
    @State private var typing = false

    var body: some View {
        VStack(spacing: Theme.M.m) { content }
            .id("aboveKeyboard")
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in typing = true; show() }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in typing = false }
            .onNewValue(of: more) { _ in if typing { show() } }
    }

    private func show() { DispatchQueue.main.async { roll("aboveKeyboard", nil) } }
}

extension View {
    /// For what a sheet shows: as large as a page on an iPad. Since iOS 18 it would otherwise be small there and hide half of its
    /// questions. (On an iPhone a sheet always fills the screen.)
    @ViewBuilder func asLargePage() -> some View {
        if #available(iOS 18.0, *) { presentationSizing(.page) } else { self }
    }
}

/// Paper screen: canvas background, scrolling content, optional pinned footer (the one big action).
struct ShellScreen<Content: View, Footer: View>: View {
    let title: String
    var onBack: (() -> Void)?
    let content: Content
    let footer: Footer
    private let hasFooter: Bool

    init(title: String, onBack: (() -> Void)? = nil,
         @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.title = title
        self.onBack = onBack
        self.content = content()
        self.footer = footer()
        self.hasFooter = Footer.self != EmptyView.self
    }

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            RollingPage {
                VStack(alignment: .leading, spacing: Theme.M.l) {
                    ShellHeader(title: title, onBack: onBack)
                    content
                }
                .padding(.horizontal, Theme.M.gutter)
                .padding(.vertical, Theme.M.l)
                .frame(maxWidth: pt(620), alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if hasFooter {
                    footer
                        .padding(.horizontal, Theme.M.gutter)
                        .padding(.vertical, Theme.M.m)
                        .frame(maxWidth: pt(620))
                        .frame(maxWidth: .infinity)
                        .background(Theme.canvas)
                }
            }
        }
    }
}

extension ShellScreen where Footer == EmptyView {
    init(title: String, onBack: (() -> Void)? = nil, @ViewBuilder content: () -> Content) {
        self.init(title: title, onBack: onBack, content: content, footer: { EmptyView() })
    }
}

/// A titled white panel that groups one question and its answers.
struct ShellSection<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.M.m) {
            Text(title)
                .font(Theme.headline)
                .foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(Theme.M.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelBackground()
    }
}

/// A question or a message in the middle of the screen, with its buttons below each other. The system's own boxes are not used:
/// their letters are small, and in some places they leave out the button for "no". A tap beside a question means "no" as well; a
/// message (`byItself`) can come while she is touching something else, and only its button closes it.
struct AppDialog<Buttons: View>: View {
    let title: String
    var text: String?
    var byItself = false
    let onDismiss: () -> Void
    @ViewBuilder let buttons: Buttons

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture { if !byItself { onDismiss() } }
                .accessibilityHidden(true)
            HuggingScroll {
                VStack(alignment: .leading, spacing: Theme.M.m) {
                    Text(title).font(Theme.headline)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    if let text {
                        Text(text).font(Theme.body).fixedSize(horizontal: false, vertical: true)
                    }
                    buttons
                }
                .foregroundStyle(Theme.ink)
                .padding(Theme.M.xl)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .panelBackground()
            .frame(maxWidth: pt(480))
            .padding(Theme.M.gutter)
        }
        .accessibilityAction(.escape, onDismiss)
        .readFirst()
    }
}

/// Something on the table behind a page cannot wait: what the button in the place of the title says, and what it does.
struct Hurry {
    let text: String
    let onBack: () -> Void
}
private struct HurryKey: EnvironmentKey { static let defaultValue: Hurry? = nil }
extension EnvironmentValues {
    var hurry: Hurry? {
        get { self[HurryKey.self] }
        set { self[HurryKey.self] = newValue }
    }
}

/// A page over the table, as in the Android app: title and "close" stay in place, the rest scrolls when there is a lot of it.
/// Not a system sheet: over the table, which fills the screen, the script that plays the app could not read what was in one, and it
/// reads what VoiceOver reads.
struct SheetPanel<Content: View, Footer: View>: View {
    let title: String
    var dark = false
    let onClose: () -> Void
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer
    @Environment(\.hurry) private var hurry

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
                .onTapGesture(perform: onClose)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: Theme.M.m) {
                HStack(spacing: Theme.M.s) {
                    Text(title).font(Theme.title)
                        .foregroundStyle(dark ? Theme.onFelt : Theme.ink)
                        .lineLimit(2).minimumScaleFactor(0.7)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityAddTraits(.isHeader)
                    Button(L("common.close"), action: onClose).buttonStyle(QuietButtonStyle())
                        .frame(width: Theme.buttonWidth(L("common.close"), least: pt(120)))
                }
                // The button takes the place of the title and "close", so nothing below it moves.
                .opacity(hurry == nil ? 1 : 0)
                .notRead(when: hurry != nil)
                .overlay {
                    if let hurry {
                        // With large letters it has room for one line only, and those may get smaller than on other buttons.
                        Button(action: hurry.onBack) { Text(hurry.text).minimumScaleFactor(0.6) }
                            .buttonStyle(ReadyButtonStyle(fills: true, low: true, side: Theme.M.s))
                            .onAppear { UIAccessibility.post(notification: .announcement, argument: hurry.text) }
                    }
                }
                HuggingScroll {
                    VStack(alignment: .leading, spacing: Theme.M.m) { content }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                footer
            }
            .padding(Theme.M.l)
            .background(RoundedRectangle(cornerRadius: Theme.M.radiusTray, style: .continuous).fill(dark ? Theme.felt : Theme.canvas))
            .frame(maxWidth: pt(620))
            .padding(Theme.M.m)
        }
        .accessibilityAction(.escape, onClose)
        .readFirst()
    }
}

extension SheetPanel where Footer == EmptyView {
    init(_ title: String, dark: Bool = false, onClose: @escaping () -> Void, @ViewBuilder content: () -> Content) {
        self.init(title: title, dark: dark, onClose: onClose, content: content, footer: { EmptyView() })
    }
}

extension View {
    /// Lays a panel or a question over this view. VoiceOver then reads that, and not what lies behind it.
    /// (The trait `isModal` is not the way: every part of the panel gets it, and its scrolling part then silences the title and the
    /// buttons beside it.)
    func covered<Panel: View>(_ shown: Bool, @ViewBuilder by panel: () -> Panel) -> some View {
        notRead(when: shown).overlay {
            ZStack { if shown { panel().transition(.opacity) } }
                .animation(Theme.anim(0.2), value: shown)
        }
    }

    /// For something that comes up by itself. She may just be tapping what was there before, and would press a button she has not
    /// even seen. So for a moment it takes no touch.
    func settling() -> some View { modifier(Settling()) }

    /// VoiceOver goes on here as soon as this has come up over the rest of the screen.
    func readFirst() -> some View { onAppear { UIAccessibility.post(notification: .screenChanged, argument: nil) } }

    /// Shows a question over this view while `isPresented` is true. Every button says itself what happens, closing included.
    func question<Buttons: View>(_ title: String, _ text: String? = nil, isPresented: Binding<Bool>,
                                 @ViewBuilder buttons: @escaping () -> Buttons) -> some View {
        covered(isPresented.wrappedValue) {
            AppDialog(title: title, text: text, onDismiss: { isPresented.wrappedValue = false }, buttons: buttons)
        }
    }

    /// Something she should know, with one button.
    func message(_ title: String, _ text: String? = nil, isPresented: Binding<Bool>) -> some View {
        let close = { isPresented.wrappedValue = false }
        return covered(isPresented.wrappedValue) {
            AppDialog(title: title, text: text, byItself: true, onDismiss: close) {
                Button(L("common.ok"), action: close).buttonStyle(PrimaryButtonStyle())
            }
            .settling()
        }
    }
}

private struct Settling: ViewModifier {
    @State private var settled = false

    func body(content: Content) -> some View {
        content
            .overlay {
                if !settled { Color.clear.contentShape(Rectangle()).ignoresSafeArea().onTapGesture {}.accessibilityHidden(true) }
            }
            .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) { settled = true } }
    }
}

/// One big choice. Selected = gold fill, dark border and a tick in the corner, where it takes no room from the word.
struct OptionButton: View {
    let title: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            // One word stays on one line and shrinks a little instead of breaking in the middle ("Norma-l");
            // two or more words may use two lines.
            Text(title)
                .font(Theme.button)
                .multilineTextAlignment(.center)
                .lineLimit(title.contains(" ") ? 2 : 1)
                .minimumScaleFactor(0.6)
                .foregroundStyle(selected ? Theme.onAccent : Theme.ink)
                .padding(.horizontal, Theme.M.s).padding(.vertical, pt(18))
                .frame(maxWidth: .infinity, minHeight: pt(72), maxHeight: .infinity)
                .background(selected ? Theme.accent : Theme.surface)
                .overlay(alignment: .topTrailing) { if selected { tick } }
                .clipShape(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous)
                    .strokeBorder(selected ? Theme.ink : Theme.line, lineWidth: selected ? 3 : 2))
                .contentShape(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private var tick: some View {
        Image(systemName: "checkmark").font(.system(size: pt(13), weight: .black)).foregroundStyle(Theme.accent)
            .padding(EdgeInsets(top: pt(6), leading: pt(7), bottom: pt(5), trailing: pt(9)))
            .background(Theme.ink)
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: pt(10), style: .continuous))
    }
}

/// A row (or column) of `OptionButton`s bound to one value.
struct ChoiceRow<V: Hashable>: View {
    let options: [(value: V, title: String)]
    @Binding var selection: V
    var vertical = false

    var body: some View {
        let buttons = ForEach(options.indices, id: \.self) { i in
            OptionButton(title: options[i].title, selected: selection == options[i].value) {
                selection = options[i].value
            }
        }
        if vertical {
            VStack(spacing: Theme.M.s) { buttons }
        } else {
            HStack(spacing: Theme.M.s) { buttons }.fixedSize(horizontal: false, vertical: true)      // all as high as the highest
        }
    }
}

/// "Evet / Hayır" question with a big label above.
struct YesNoRow: View {
    let title: String
    @Binding var isOn: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: Theme.M.s) {
            Text(title).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
            ChoiceRow(options: [(true, L("common.yes")), (false, L("common.no"))], selection: $isOn)
        }
    }
}

/// Number with big minus and plus buttons (each labelled for VoiceOver).
struct BigStepper: View {
    let title: String
    let valueText: String
    let canDecrease: Bool
    let canIncrease: Bool
    let decrease: () -> Void
    let increase: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.M.s) {
            Text(title).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
            HStack(spacing: Theme.M.m) {
                stepButton("−", enabled: canDecrease, action: decrease)
                Text(valueText)
                    .font(Theme.number)
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                stepButton("+", enabled: canIncrease, action: increase)
            }
        }
    }

    /// A step that cannot be taken is drawn flat instead of faded: no text is ever dimmed with `.opacity()`.
    @ViewBuilder
    private func stepButton(_ glyph: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        if enabled {
            Button { SecondTap.isWelcome(); action() } label: {
                Text(glyph).font(.system(size: pt(32), weight: .bold, design: .rounded))
            }
            .buttonStyle(QuietButtonStyle())
            .frame(width: pt(84))
        } else {
            Text(glyph)
                .font(.system(size: pt(32), weight: .bold, design: .rounded))
                .foregroundStyle(Theme.inkSoft)
                .frame(width: pt(84), height: Theme.M.buttonQuiet)
                .background(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous).fill(Theme.canvas))
                .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous)
                    .strokeBorder(Theme.line, lineWidth: 2))
                .accessibilityHidden(true)
        }
    }
}
