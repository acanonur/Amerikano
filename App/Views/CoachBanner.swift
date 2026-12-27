import SwiftUI
import UIKit

/// A plain-language message for the coach banner (a localisation key plus its arguments).
struct CoachMessage: Equatable {
    enum Tone { case info, ready, warning }
    var key: String
    var args: [String] = []
    var tone: Tone = .info

    var text: String {
        guard !args.isEmpty else { return L(key) }
        if args == ["1"], let one = L10n.forOne(key) { return one }
        let template = L10n.string(key)
            .replacingOccurrences(of: "%d", with: "%ld")
            .replacingOccurrences(of: "$d", with: "$ld")
        let numeric = template.contains("%ld") || template.contains("$ld")
        let values: [CVarArg] = args.map { numeric ? ((Int($0) ?? 0) as CVarArg) : ($0 as CVarArg) }
        return String(format: template, arguments: values)
    }
}

/// The single most important element on the table: says what to do next, in words.
struct CoachBanner: View {
    let text: String
    let myTurn: Bool
    let tone: CoachMessage.Tone
    /// 0 = Çek, 1 = Aç / İşle, 2 = At; nil = not her turn.
    let step: Int?
    /// A small second line in the place of the three steps: what a tap on the banner does, or what else there is to know.
    var hint: String? = nil
    let actionable: Bool
    var onTap: (() -> Void)? = nil

    private var filled: Bool { myTurn || tone == .ready }
    private var fill: Color { filled ? Theme.accent : Theme.surface }
    private var textColor: Color { filled ? Theme.onAccent : Theme.ink }

    var body: some View {
        let content = VStack(alignment: .leading, spacing: pt(6)) {
            HStack(spacing: pt(8)) {
                if myTurn {
                    Image(systemName: "star.fill").font(.system(size: pt(22))).foregroundStyle(textColor)
                        .accessibilityHidden(true)
                }
                Text(text)
                    .font(Theme.headline)
                    .foregroundStyle(textColor)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if actionable {
                    Image(systemName: "chevron.right").font(.system(size: pt(24), weight: .bold)).foregroundStyle(textColor)
                        .accessibilityHidden(true)
                }
            }
            if let step {
                progress(step)
            } else if let hint {
                Text(hint).font(Theme.label).foregroundStyle(filled ? textColor : Theme.primary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, Theme.M.m)
        .padding(.vertical, pt(10))
        .frame(maxWidth: .infinity, minHeight: Theme.M.coachBanner, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusPanel, style: .continuous).fill(fill))
        .overlay {
            if tone == .warning {
                RoundedRectangle(cornerRadius: Theme.M.radiusPanel, style: .continuous)
                    .strokeBorder(Theme.warning, lineWidth: 4)
            }
        }
        .onNewValue(of: text) { new in
            UIAccessibility.post(notification: .announcement, argument: new)
        }

        let spoken = hint.map { text + " " + $0 } ?? text
        if actionable, let onTap {
            Button(action: onTap) { content }
                .buttonStyle(.plain)
                .accessibilityLabel(spoken)
                .accessibilityAddTraits(.updatesFrequently)
        } else {
            content
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
                .accessibilityAddTraits(.updatesFrequently)
        }
    }

    private func progress(_ current: Int) -> some View {
        let names = [L("game.step.draw"), L("game.step.meld"), L("game.step.discard")]
        return HStack(spacing: pt(6)) {
            ForEach(0..<3, id: \.self) { i in
                HStack(spacing: pt(4)) {
                    if i < current { Image(systemName: "checkmark").font(.system(size: pt(16), weight: .heavy)) }
                    Text(names[i])
                        .font(Theme.label)
                        .lineLimit(1).minimumScaleFactor(0.85)
                }
                .foregroundStyle(i == current ? Theme.onPrimary : textColor)
                .padding(.horizontal, pt(10)).padding(.vertical, 3)
                .background(Capsule().fill(i == current ? Theme.ink : Color.clear))
                .overlay(Capsule().strokeBorder(textColor, lineWidth: i == current ? 0 : 1.5))
                if i < 2 { Image(systemName: "chevron.right").font(.system(size: pt(14), weight: .bold)).foregroundStyle(textColor) }
            }
            Spacer(minLength: 0)
        }
        .accessibilityHidden(true)
    }
}
