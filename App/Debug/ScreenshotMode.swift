#if DEBUG
import SwiftUI
import AmerikanoCore

/// Debug-only helper used by `Tools/screenshots.sh` (and the "Screenshots" GitHub workflow) to capture the App Store
/// screenshots from the iOS Simulator. It does not exist in Release builds, so it can never reach the App Store.
///
///     xcrun simctl launch booted <bundle id> -screenshot game-mid -shotLang tr
///
/// `-screenshot` picks a screen, `-shotLang tr|en` the language. The app starts from a clean slate (settings and saved
/// data are erased first), signs in a guest with a friendly name and shows a seeded game, so every capture is repeatable.
enum ScreenshotMode {
    enum Screen: String {
        case login, home
        case homeContinue = "home-continue"
        case newGame = "newgame"
        case game
        case gameMid = "game-mid"
        case gamePlay = "game-play"
        case gameMidPlay = "game-mid-play"
        case result, rules, settings, tutorial
        case delete
        case deleteVerify = "delete-verify"
        // The online lobbies, with made-up people (nothing talks to Firebase). Only for checking the layout.
        case lobbyQuick = "lobby-quick"
        case lobbyQuickHost = "lobby-quick-host"
        case lobbyFriends = "lobby-friends"
        case lobbyFriendsHost = "lobby-friends-host"
        case onlineMenu = "online-menu"
    }

    private static func value(for flag: String) -> String? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: flag), args.indices.contains(i + 1) else { return nil }
        return args[i + 1]
    }

    static var screen: Screen? { value(for: "-screenshot").flatMap(Screen.init(rawValue:)) }
    static var language: AppLanguage { AppLanguage(rawValue: value(for: "-shotLang") ?? "") ?? .tr }
    private static var playerName: String { language == .tr ? "Hatice" : "Helen" }

    // MARK: Start-up

    /// First thing in `AmerikanoApp.init`: forget everything a previous capture left behind.
    static func resetDefaults() {
        guard screen != nil, let id = Bundle.main.bundleIdentifier else { return }
        UserDefaults.standard.removePersistentDomain(forName: id)
        try? FileManager.default.removeItem(at: FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("current-game.json"))
    }

    /// After the services exist: language, tutorial flag, guest sign-in and (for one screen) a saved game.
    @MainActor static func configure(auth: AuthService, settings: AppSettings) {
        guard let screen else { return }
        settings.language = language
        settings.hasSeenTutorial = true
        switch screen {
        case .login: break
        case .delete, .deleteVerify, .onlineMenu: auth.debugSignInForScreenshots(name: playerName)
        default: auth.continueAsGuest(name: playerName)
        }
        if screen == .homeContinue {
            GameStore.shared.save(state: midGame(), mySeat: 0, order: [])
            GameStore.shared.flush()
        }
    }

    // MARK: Screens

    /// The screen to show instead of the normal root. `nil` = the normal flow already shows the right thing
    /// (the login screen when nobody is signed in, the home screen when the guest is).
    @MainActor static func content(for screen: Screen) -> AnyView? {
        switch screen {
        case .login, .home, .homeContinue:
            return nil
        case .newGame:
            return AnyView(NewGameView(onBack: {}, onStart: { _ in }))
        case .rules:
            return AnyView(RulesView(onBack: {}))
        case .settings:
            return AnyView(SettingsView(onBack: {}, onNewGame: {}))
        case .tutorial:
            return AnyView(TutorialView { _ in })
        case .delete:
            return AnyView(AccountDeletionView(onClose: {}))
        case .deleteVerify:
            return AnyView(AccountDeletionView(onClose: {}, startConfirmed: true))
        case .lobbyQuick:
            return AnyView(LobbyView(model: lobby(quick: true, host: false), onStart: { _ in }))
        case .lobbyQuickHost:
            return AnyView(LobbyView(model: lobby(quick: true, host: true), onStart: { _ in }))
        case .lobbyFriends:
            return AnyView(LobbyView(model: lobby(quick: false, host: false), onStart: { _ in }))
        case .lobbyFriendsHost:
            return AnyView(LobbyView(model: lobby(quick: false, host: true), onStart: { _ in }))
        case .onlineMenu:
            return AnyView(OnlineMenuView(onBack: {}, onStart: { _ in }))
        case .game:
            return AnyView(GameView(session: HostSession(state: freshDeal(), mySeat: 0), onExit: {}))
        case .gameMid:
            return AnyView(GameView(session: HostSession(state: midGame(), mySeat: 0), onExit: {}))
        case .gamePlay:
            var s = freshDeal()
            try? s.apply(.drawDeck, by: 0)          // she has drawn: the "meld / discard" part of her turn
            return AnyView(GameView(session: HostSession(state: s, mySeat: 0), onExit: {}))
        case .gameMidPlay:
            var s = midGame()
            try? s.apply(.drawDeck, by: 0)
            return AnyView(GameView(session: HostSession(state: s, mySeat: 0), onExit: {}))
        case .result:
            return AnyView(GameView(session: HostSession(state: finishedHand(), mySeat: 0), onExit: {}))
        }
    }

    // MARK: Lobbies

    /// A lobby with made-up people. `live: false` keeps it away from Firebase (no listeners, no timers).
    @MainActor private static func lobby(quick: Bool, host: Bool) -> LobbyModel {
        let me = AppUser(uid: "me", name: playerName, email: nil, provider: .apple)
        let friend = language == .tr ? "Ahmet" : "Alex"
        var room = Room(code: "K7M2P", hostUid: host ? "me" : "friend", status: "lobby", isPublic: quick, quick: quick,
                        maxPlayers: quick ? 4 : 5,
                        seats: [Seat(uid: host ? "me" : "friend", name: host ? playerName : friend, isBot: false),
                                Seat(uid: host ? "friend" : "me", name: host ? friend : playerName, isBot: false)],
                        config: RuleConfig())
        room.createdAt = Date()
        room.hostSeenAt = Date()
        let model = LobbyModel(room: room, user: me, live: false)
        if quick { model.secondsLeft = 14 }
        return model
    }

    // MARK: Seeded games

    private static let seed: UInt64 = 20_261_129

    private static func players() -> [PlayerState] {
        var list = [PlayerState(id: 0, name: playerName, isBot: false)]
        for (i, name) in ["Ayşe", "Mehmet", "Zeynep"].enumerated() {
            list.append(PlayerState(id: i + 1, name: name, isBot: true, botLevel: .normal))
        }
        return list
    }

    /// Her very first turn: a fresh deal, the cards in her hand, the deck and the first discard on the table.
    private static func freshDeal() -> GameState {
        var s = GameState(players: players(), config: RuleConfig(), seed: seed)
        s.current = 0
        s.phase = .draw
        return s
    }

    /// Lets the computer play every seat (hers included) until she has opened and it is her turn to draw, so the
    /// table shows groups already laid out.
    private static func midGame() -> GameState {
        var s = GameState(players: players(), config: RuleConfig(), seed: seed)
        s.players[0].botLevel = .hard
        var steps = 0
        while steps < 800, s.phase == .draw || s.phase == .play {
            steps += 1
            if s.current == 0, s.phase == .draw, s.players[0].opened, s.melds.count >= 3 { break }
            let seat = s.current
            do { try s.apply(Bot.nextAction(state: s, seat: seat), by: seat) } catch { break }
        }
        s.players[0].botLevel = .normal
        return s
    }

    /// A hand that has just ended, for the result screen.
    private static func finishedHand() -> GameState {
        var s = GameState(players: players(), config: RuleConfig(), seed: seed)
        s.players[0].botLevel = .hard
        var steps = 0
        while steps < 1500, s.phase == .draw || s.phase == .play {
            steps += 1
            let seat = s.current
            do { try s.apply(Bot.nextAction(state: s, seat: seat), by: seat) } catch { break }
        }
        s.players[0].botLevel = .normal
        return s
    }
}
#endif
