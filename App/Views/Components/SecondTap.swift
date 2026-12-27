import UIKit
import UIKit.UIGestureRecognizerSubclass

/// Many people tap twice, as they have learned with a mouse, and a trembling finger touches the glass again. The second tap would
/// take back the first (a card is picked and put down again) or press what has come up in its place. So a tap at the place of the
/// last one only counts after a moment. This clear layer lies over the whole window and takes such a tap; for every other touch it
/// is not there.
final class SecondTap: UIView {
    /// In seconds, from the end of one tap to the beginning of the next.
    static let moment = 0.4
    private static weak var there: SecondTap?
    private let watch = TapWatch(target: nil, action: nil)

    static func start() {
        NotificationCenter.default.addObserver(self, selector: #selector(windowIsThere), name: UIWindow.didBecomeKeyNotification, object: nil)
    }

    /// What has just been tapped is meant to be tapped several times in a row: one more step, the card beside the last one.
    static func isWelcome() { there?.watch.forget() }

    static func near(_ a: CGPoint, _ b: CGPoint) -> Bool { hypot(a.x - b.x, a.y - b.y) < 24 }

    @objc private static func windowIsThere(_ note: Notification) {
        guard let window = note.object as? UIWindow, !window.subviews.contains(where: { $0 is SecondTap }) else { return }
        let layer = SecondTap(frame: window.bounds)
        layer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        window.addSubview(layer)
        there = layer
        layer.watch.cancelsTouchesInView = false
        layer.watch.delaysTouchesEnded = false
        // Pages that open over the others are laid on top of the window's views.
        layer.watch.onEnd = { [weak layer] in if let layer { layer.window?.bringSubviewToFront(layer) } }
        window.addGestureRecognizer(layer.watch)
    }

    /// Asked once for every finger that touches the glass: is this view meant?
    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        guard let event, event.type == .touches, let last = watch.last, Self.near(point, last.place) else { return nil }
        // (An event that does not tell its own time yet still has the time of the one before.)
        let passed = event.timestamp > last.time ? event.timestamp - last.time : Date().timeIntervalSince(last.seen)
        return passed < Self.moment && !isText(at: point) ? self : nil
    }

    /// Two taps in a line of text choose a word.
    private func isText(at point: CGPoint) -> Bool {
        var view: UIView?
        for other in (window?.subviews ?? []).reversed() where other !== self && view == nil {
            view = other.hitTest(convert(point, to: other), with: nil)
        }
        while let here = view {
            if here is UITextInput { return true }
            view = here.superview
        }
        return false
    }
}

/// Sees every touch on the window and never takes one.
private final class TapWatch: UIGestureRecognizer {
    /// Where and when the last tap ended; nil when the finger moved.
    private(set) var last: (place: CGPoint, time: TimeInterval, seen: Date)?
    var onEnd: () -> Void = {}
    private var began = CGPoint.zero
    private var forgotten = false

    /// Called by what has been tapped: before or after this one hears that the finger is gone.
    func forget() { last = nil; forgotten = true }

    override func canPrevent(_ other: UIGestureRecognizer) -> Bool { false }
    override func canBePrevented(by other: UIGestureRecognizer) -> Bool { false }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first { began = touch.location(in: view) }
        forgotten = false
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        if let touch = touches.first {
            let place = touch.location(in: view)
            last = SecondTap.near(place, began) && !forgotten ? (place, touch.timestamp, Date()) : nil
        }
        state = .failed
        onEnd()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        last = nil
        state = .failed
    }
}
