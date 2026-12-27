import UIKit

/// Keeps the screen from locking while a table is open. An online game stops for everybody when the host's phone
/// goes to sleep (a locked phone suspends the app), and a person who is waiting for the game to start should not
/// have to keep touching the screen. Every place that needs it holds it under its own name and lets go of it again,
/// so it does not matter in which order screens appear and disappear.
@MainActor
enum KeepAwake {
    private static var holders = Set<String>()

    static func hold(_ owner: String) {
        holders.insert(owner)
        UIApplication.shared.isIdleTimerDisabled = true
    }

    static func release(_ owner: String) {
        holders.remove(owner)
        UIApplication.shared.isIdleTimerDisabled = !holders.isEmpty
    }
}
