import Foundation
import AmerikanoCore

/// People she has reported. They are blocked at the same time: their name is not shown any more, and random tables where
/// they sit are left out (App Store guideline 1.2). The list stays on this phone, and nobody is told.
enum Blocked {
    private static let key = "blockedPlayers"

    /// Account → the name at that time, so that Settings can say who it is.
    private(set) static var people: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }

    static func has(_ uid: String?) -> Bool { uid.map { people[$0] != nil } ?? false }
    static func add(_ uid: String, name: String) { people[uid] = name }
    static func remove(_ uid: String) { people[uid] = nil }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }

    /// True when this phone does not show the name: the person is blocked, or the name is rude.
    static func hides(_ name: String, of uid: String?) -> Bool { has(uid) || !NameRules.isPolite(name) }
    /// What is shown instead: "Player 2".
    static func standIn(seat: Int) -> String { L("common.player") + " \(seat + 1)" }
}
