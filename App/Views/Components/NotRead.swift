import SwiftUI

extension View {
    /// VoiceOver passes over this and everything in it while `hidden` is true, for example the table behind an open panel.
    /// A plain `accessibilityHidden(false)` further in would uncover its part again, so only here is it given a condition
    /// (CI looks for it); `accessibilityHidden(true)` for a mere ornament is fine anywhere.
    func notRead(when hidden: Bool) -> some View { modifier(NotRead(hidden: hidden)) }
}

private struct NotRead: ViewModifier {
    let hidden: Bool
    /// Something around this is not read either.
    @Environment(\.notRead) private var around

    func body(content: Content) -> some View {
        let all = hidden || around
        if #available(iOS 18.0, *) {
            content.environment(\.notRead, all).accessibilityHidden(true, isEnabled: all)
        } else {
            content.environment(\.notRead, all).accessibilityHidden(all)
        }
    }
}

private struct NotReadKey: EnvironmentKey { static let defaultValue = false }
private extension EnvironmentValues {
    var notRead: Bool { get { self[NotReadKey.self] } set { self[NotReadKey.self] = newValue } }
}
