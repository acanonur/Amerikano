import SwiftUI

public enum CardScale: String, CaseIterable, Codable {
    case normal, large, extraLarge
    var handWidth: CGFloat   { switch self { case .normal: return 96; case .large: return 112; case .extraLarge: return 128 } }
    var meldWidth: CGFloat   { switch self { case .normal: return 64; case .large: return 72;  case .extraLarge: return 80 } }
    var pileWidth: CGFloat   { switch self { case .normal: return 104; case .large: return 116; case .extraLarge: return 128 } }
    var trayWidth: CGFloat   { switch self { case .normal: return 84; case .large: return 96;  case .extraLarge: return 108 } }
    var titleKey: String     { "settings.card" + rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

public enum GameSpeed: String, CaseIterable, Codable {
    case slow, normal, fast
    var botDelay: ClosedRange<Double> {
        switch self { case .slow: return 1.6...2.4; case .normal: return 1.0...1.5; case .fast: return 0.4...0.7 }
    }
    var animation: Double  { switch self { case .slow: return 1.35; case .normal: return 1.0; case .fast: return 0.7 } }
    var claimWindow: Double { switch self { case .slow: return 8; case .normal: return 6; case .fast: return 4 } }
}

public enum AppLanguage: String, CaseIterable, Codable { case system, tr, en }

@MainActor
final class AppSettings: ObservableObject {
    static let shared = AppSettings()
    private static let key = "settings.v1"

    @Published var cardScale: CardScale      { didSet { save() } }
    @Published var fourColorDeck: Bool       { didSet { save() } }
    @Published var gameSpeed: GameSpeed      { didSet { Self.publishSpeed(gameSpeed); save() } }
    @Published var language: AppLanguage     { didSet { L10n.language = resolvedLanguage; save() } }
    @Published var soundOn: Bool             { didSet { save() } }
    @Published var hapticsOn: Bool           { didSet { save() } }
    @Published var hasSeenTutorial: Bool     { didSet { save() } }

    fileprivate struct Blob: Codable {
        var cardScale: CardScale = .normal
        var fourColorDeck = true
        var gameSpeed: GameSpeed = .slow
        var language: AppLanguage = .system
        var soundOn = true
        var hapticsOn = true
        var hasSeenTutorial = false

        init() {}
        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            cardScale = try c.decodeIfPresent(CardScale.self, forKey: .cardScale) ?? .normal
            fourColorDeck = try c.decodeIfPresent(Bool.self, forKey: .fourColorDeck) ?? true
            gameSpeed = try c.decodeIfPresent(GameSpeed.self, forKey: .gameSpeed) ?? .slow
            language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? .system
            soundOn = try c.decodeIfPresent(Bool.self, forKey: .soundOn) ?? true
            hapticsOn = try c.decodeIfPresent(Bool.self, forKey: .hapticsOn) ?? true
            hasSeenTutorial = try c.decodeIfPresent(Bool.self, forKey: .hasSeenTutorial) ?? false
        }
    }

    private init() {
        var b = Blob()
        if let data = UserDefaults.standard.data(forKey: Self.key),
           let decoded = try? JSONDecoder().decode(Blob.self, from: data) { b = decoded }
        cardScale = b.cardScale
        fourColorDeck = b.fourColorDeck
        gameSpeed = b.gameSpeed
        language = b.language
        soundOn = b.soundOn
        hapticsOn = b.hapticsOn
        hasSeenTutorial = b.hasSeenTutorial
        L10n.language = resolvedLanguage
        Self.publishSpeed(gameSpeed)
    }

    private static func publishSpeed(_ s: GameSpeed) {
        let k = s.animation
        Theme.animationScale = { k }
    }

    private func save() {
        var b = Blob()
        b.cardScale = cardScale; b.fourColorDeck = fourColorDeck; b.gameSpeed = gameSpeed; b.language = language
        b.soundOn = soundOn; b.hapticsOn = hapticsOn; b.hasSeenTutorial = hasSeenTutorial
        if let data = try? JSONEncoder().encode(b) { UserDefaults.standard.set(data, forKey: Self.key) }
    }

    /// `.system` becomes `.tr` if the phone is Turkish, otherwise `.en`.
    var resolvedLanguage: AppLanguage {
        switch language {
        case .tr, .en: return language
        case .system: return Self.systemLanguage
        }
    }

    nonisolated static var systemLanguage: AppLanguage {
        (Locale.preferredLanguages.first ?? "tr").lowercased().hasPrefix("tr") ? .tr : .en
    }

    var locale: Locale { Locale(identifier: resolvedLanguage == .tr ? "tr_TR" : "en_US") }
}
