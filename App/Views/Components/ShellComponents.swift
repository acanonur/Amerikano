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
            ScrollView {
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
                .frame(maxWidth: .infinity, minHeight: pt(72))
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
            HStack(spacing: Theme.M.s) { buttons }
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
            Button(action: action) {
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
