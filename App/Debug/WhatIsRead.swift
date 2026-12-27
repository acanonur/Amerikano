#if DEBUG
import UIKit

/// Tells the UI tests what VoiceOver reads. The list that a test gets from the screen also has everything that is hidden from
/// VoiceOver, so it cannot answer that. Only there with the launch argument `-tellsWhatIsRead`.
final class WhatIsRead: UIView {
    static func start() {
        guard ProcessInfo.processInfo.arguments.contains("-tellsWhatIsRead") else { return }
        NotificationCenter.default.addObserver(self, selector: #selector(windowIsThere), name: UIWindow.didBecomeKeyNotification, object: nil)
    }

    @objc private static func windowIsThere(_ note: Notification) {
        guard let window = note.object as? UIWindow, !window.subviews.contains(where: { $0 is WhatIsRead }) else { return }
        let teller = WhatIsRead(frame: CGRect(x: 0, y: 0, width: 1, height: 1))
        teller.isAccessibilityElement = true
        teller.accessibilityIdentifier = "what-is-read"
        window.addSubview(teller)
    }

    /// One line for everything that is read, worked out whenever the test asks.
    override var accessibilityValue: String? {
        get { window.map { Self.words($0).joined(separator: "\n") } }
        set {}
    }

    /// The way VoiceOver goes: a thing that is read stands for all of its parts, nothing in a hidden thing is read, and a page that
    /// has opened over another one silences it.
    private static func words(_ thing: NSObject) -> [String] {
        if thing is WhatIsRead || thing.accessibilityElementsHidden { return [] }
        if let view = thing as? UIView, view.isHidden || view.alpha < 0.01 { return [] }
        if thing.isAccessibilityElement { return [thing.accessibilityLabel ?? ""] }
        var parts = thing.accessibilityElements ?? []
        let count = thing.accessibilityElementCount()
        if parts.isEmpty, count > 0, count != NSNotFound { parts = (0..<count).compactMap { thing.accessibilityElement(at: $0) } }
        if parts.isEmpty { parts = (thing as? UIView)?.subviews ?? [] }
        let things = parts.compactMap { $0 as? NSObject }
        // (Behind Apple's own sheets there is a shade that says the same of itself and has nothing to read.)
        for page in things.reversed() where page.accessibilityViewIsModal {
            let said = words(page)
            if !said.isEmpty { return said }
        }
        return things.flatMap { words($0) }
    }
}
#endif
