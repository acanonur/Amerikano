import SwiftUI
import AmerikanoCore

public enum CardScale: String, CaseIterable, Codable {
    case normal, large, extraLarge
    var handWidth: CGFloat   { switch self { case .normal: return pt(96); case .large: return pt(112); case .extraLarge: return pt(128) } }
    var meldWidth: CGFloat   { switch self { case .normal: return pt(64); case .large: return pt(72);  case .extraLarge: return pt(80) } }
    var trayWidth: CGFloat   { switch self { case .normal: return pt(84); case .large: return pt(96);  case .extraLarge: return pt(108) } }
    var titleKey: String     { "settings.card" + rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

public enum GameSpeed: String, CaseIterable, Codable {
    case slow, normal, fast
    /// How long a computer waits before a move, in seconds: long enough to follow it, short enough not to be waiting.
    /// A discard gets the longest look because it is the move the others can use.
    func pause(before action: Action) -> Double {
        #if DEBUG
        if ScreenshotMode.flightTime != nil { return 60 }
        #endif
        let base: Double
        switch action {
        case .drawDeck, .drawDiscard: base = 0.9
        case .discard: base = 1.3
        case .open, .newGroup: base = 1.7
        case .claim: base = 1.0
        default: base = 1.1
        }
        switch self { case .slow: return base; case .normal: return base * 0.6; case .fast: return base * 0.3 }
    }
    var animation: Double  { switch self { case .slow: return 1.35; case .normal: return 1.0; case .fast: return 0.7 } }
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
    /// The last answers in "Yeni Oyun", so the next game starts with the same ones.
    @Published var lastPlayerCount: Int      { didSet { save() } }
    @Published var lastBotLevel: BotLevel?   { didSet { save() } }
    /// Hands per game: 4, 8 or 0 for the whole list.
    @Published var gameLength: Int           { didSet { save() } }
    /// "Do you want it?" for every thrown card, not only for the useful ones.
    @Published var askEveryCard: Bool        { didSet { save() } }

    fileprivate struct Blob: Codable {
        var cardScale: CardScale = .normal
        var fourColorDeck = true
        var gameSpeed: GameSpeed = .slow
        var language: AppLanguage = .system
        var soundOn = true
        var hapticsOn = true
        var hasSeenTutorial = false
        var lastPlayerCount = 4
        var lastBotLevel: BotLevel?
        var gameLength = 4
        var askEveryCard = false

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
            lastPlayerCount = try c.decodeIfPresent(Int.self, forKey: .lastPlayerCount) ?? 4
            lastBotLevel = try c.decodeIfPresent(BotLevel.self, forKey: .lastBotLevel)
            gameLength = try c.decodeIfPresent(Int.self, forKey: .gameLength) ?? 4
            askEveryCard = try c.decodeIfPresent(Bool.self, forKey: .askEveryCard) ?? false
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
        lastPlayerCount = b.lastPlayerCount
        lastBotLevel = b.lastBotLevel
        gameLength = b.gameLength
        askEveryCard = b.askEveryCard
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
        b.lastPlayerCount = lastPlayerCount; b.lastBotLevel = lastBotLevel; b.gameLength = gameLength
        b.askEveryCard = askEveryCard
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
