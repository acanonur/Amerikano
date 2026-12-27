import SwiftUI
import UIKit
import AVFoundation
import os

/// True when the phone asks for Reduce Motion.
var reduceMotion: Bool { UIAccessibility.isReduceMotionEnabled }

/// The game's own sounds (App/Sounds, made by Tools/make_sounds.py). They respect the silent switch and never stop
/// music or a radio that is playing.
@MainActor
enum Sound: String, CaseIterable {
    case slide = "card_slide", place = "card_place", tick, yourTurn = "your_turn", offer, opened, won

    private static var players: [Sound: AVAudioPlayer] = [:]
    private static var ready = false
    #if DEBUG
    private static let log = Logger(subsystem: "sounds", category: "played")
    #endif

    func play() {
        guard AppSettings.shared.soundOn else { return }
        #if DEBUG
        Self.log.notice("heard \(rawValue, privacy: .public)")       // CI counts them: nobody listens there
        #endif
        if !Self.ready {
            Self.ready = true
            try? AVAudioSession.sharedInstance().setCategory(.ambient)
        }
        if Self.players[self] == nil, let url = Bundle.main.url(forResource: rawValue, withExtension: "wav") {
            Self.players[self] = try? AVAudioPlayer(contentsOf: url)
        }
        guard let player = Self.players[self] else { return }
        player.currentTime = 0
        player.play()
    }
}

/// Haptics and sounds for her own taps. Moves on the table have their sounds in `TableMotion`.
@MainActor
enum Feedback {
    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard AppSettings.shared.hapticsOn else { return }
        UIImpactFeedbackGenerator(style: style).impactOccurred()
    }

    /// Light tap (select, undo, sort).
    static func tap() { impact(.light); Sound.tick.play() }
    /// She made a move; the table plays its sound.
    static func move() { impact(.medium) }
    /// "Your turn": felt as well as heard, for phones that lie on the table.
    static func yourTurn() {
        if AppSettings.shared.hapticsOn { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        Sound.yourTurn.play()
    }
    /// "Do you want this card?"
    static func offer() { impact(.medium); Sound.offer.play() }
    /// A finished hand she won.
    static func won() {
        if AppSettings.shared.hapticsOn { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        Sound.won.play()
    }
}
