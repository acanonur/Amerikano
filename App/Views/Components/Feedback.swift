import SwiftUI
import UIKit
import AudioToolbox

/// True when the phone asks for Reduce Motion.
var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

/// Haptics and quiet system sounds. Honour AppSettings.hapticsOn / soundOn.
@MainActor
enum Feedback {
    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard AppSettings.shared.hapticsOn else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }
    private static func sound(_ id: SystemSoundID) {
        guard AppSettings.shared.soundOn else { return }
        AudioServicesPlaySystemSound(id)
    }

    /// Light tap (select, lay off, undo).
    static func tap() { impact(.light); sound(1104) }
    /// Successful open.
    static func success() {
        if AppSettings.shared.hapticsOn { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        sound(1057)
    }
    /// Card drawn / sorted.
    static func deal() { impact(.light); sound(1103) }
    /// Discard.
    static func discard() { impact(.medium); sound(1104) }
}
