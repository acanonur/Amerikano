import SwiftUI

extension View {
    /// Reacts to a change and sees everything as it is **after** the change. SwiftUI's own `onChange(of:perform:)` calls the closure
    /// from before it: what that closure has taken from the view (the position, the groups that take her card) is out of date.
    /// So `onChange` is used nowhere else in the app (CI looks for it).
    func onNewValue<Value: Equatable>(of value: Value, perform action: @escaping (Value) -> Void) -> some View {
        modifier(NewValue(value: value, action: action))
    }
}

private struct NewValue<Value: Equatable>: ViewModifier {
    /// Holds the closure of the latest picture. The old closure finds it here when it is called.
    private final class Latest { var action: ((Value) -> Void)? }

    let value: Value
    let action: (Value) -> Void
    @State private var latest = Latest()

    func body(content: Content) -> some View {
        latest.action = action
        return content.onChange(of: value) { [latest] in latest.action?($0) }
    }
}
