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
        /// With a saved game and an online table that is still open: as full as this screen can be.
        case homeTable = "home-table"
        case newGame = "newgame"
        case rules, settings
        // The steps of the lesson, played up to there; "done" is after she has done what the step asks for.
        case tutorial
        case lesson2 = "lesson-2", lesson3 = "lesson-3", lesson4Done = "lesson-4-done", lesson5 = "lesson-5"
        case lesson6 = "lesson-6", lesson6Done = "lesson-6-done", lesson7 = "lesson-7"
        // The table (see DemoScenes): her first turn, also in the hand that the first to open wins, in full swing, late in a hand, a
        // question about a thrown card, the opening tray,
        // the tray while she fills it herself, the tray for a new group, the question before leaving, the end of a hand
        // (one that she has won for the stores) and the end of a game.
        case firstTurn = "first-turn"
        case firstPlay = "first-play"
        case firstWins = "first-wins"
        case table
        case late
        // Late in a hand with a picked card that groups on the table take, and the card she could throw, framed by "Hint".
        case marked, hint
        case question
        case opening
        case arrange
        case newGroup = "new-group"
        case leave
        // The panels over the table: help, what this hand needs, the scores, all groups, and "where should it go?".
        case help, goal, scores, groups
        case layOff = "lay-off"
        // A card on its way, in slow motion: from the deck to her hand, her groups to the table, her thrown card to the pile.
        case flightDraw = "flight-draw", flightOpen = "flight-open", flightThrow = "flight-throw"
        case result, won
        case gameOver = "game-over"
        // The same for a table of five, one of them with a long name, and the table for three.
        case table5 = "table-5", result5 = "result-5", scores5 = "scores-5", hand5 = "hand-5", over5 = "over-5"
        case table3 = "table-3"
        // Online: her time runs out while the banner is covered by the tray or by a panel, and the computer has thrown a card for her.
        case timeTray = "time-tray", timePanel = "time-panel", timeUp = "time-up"
        case delete
        case deleteVerify = "delete-verify"
        // The online lobbies, with made-up people (nothing talks to Firebase). The random table is also a store picture.
        case lobbyQuick = "lobby-quick"
        case lobbyQuickHost = "lobby-quick-host"
        case lobbyFriends = "lobby-friends"
        case lobbyFriendsHost = "lobby-friends-host"
        case onlineMenu = "online-menu"
        case onlineGuest = "online-guest"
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

    /// First thing in `AmerikanoApp.init`: forget everything a previous capture left behind. `-fresh` alone starts the
    /// normal app as if it had just been installed (UITests/PlaysThroughTests.swift).
    static func resetDefaults() {
        guard screen != nil || ProcessInfo.processInfo.arguments.contains("-fresh"), let id = Bundle.main.bundleIdentifier else { return }
        UserDefaults.standard.removePersistentDomain(forName: id)
        for file in ["current-game.json", "online-table.json"] {
            try? FileManager.default.removeItem(at: FileManager.default
                .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(file))
        }
    }

    /// After the services exist: language, tutorial flag, guest sign-in and (for one screen) a saved game.
    @MainActor static func configure(auth: AuthService, settings: AppSettings) {
        guard let screen else { return }
        settings.language = language
        settings.hasSeenTutorial = true
        switch screen {
        case .login: break
        case .delete, .deleteVerify, .onlineMenu, .homeTable: auth.debugSignInForScreenshots(name: playerName)
        default: auth.continueAsGuest(name: playerName)
        }
        if screen == .homeContinue || screen == .homeTable {
            GameStore.shared.save(state: scenes.table() ?? scenes.firstTurn(), mySeat: 0, order: [])
            GameStore.shared.flush()
        }
        if screen == .homeTable {
            TableMemory.phone.open = Room(code: "K7M2P", hostUid: "friend", status: "playing", isPublic: false, maxPlayers: 4, seats: [],
                                          config: LobbyPolicy.quickConfig)
        }
        // These look as they do in the released app, with the sign-in buttons and "Play Online". Nothing is pressed in
        // a picture, so nothing asks for the owner's Firebase project, which this build does not have.
        if [.login, .home, .homeContinue, .homeTable, .onlineGuest].contains(screen) {
            Backend.isConfigured = true
            Backend.isGoogleReady = true
        }
    }

    // MARK: Screens

    /// The screen to show instead of the normal root. `nil` = the normal flow already shows the right thing
    /// (the login screen when nobody is signed in, the home screen when the guest is).
    @MainActor static func content(for screen: Screen) -> AnyView? {
        switch screen {
        case .login, .home, .homeContinue, .homeTable:
            return nil
        case .newGame:
            return AnyView(NewGameView(onBack: {}, onStart: { _ in }))
        case .rules:
            return AnyView(RulesView(onBack: {}))
        case .settings:
            return AnyView(SettingsView(onBack: {}, onNewGame: {}))
        case .tutorial, .lesson2, .lesson3, .lesson4Done, .lesson5, .lesson6, .lesson6Done, .lesson7:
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
        case .onlineMenu, .onlineGuest:
            return AnyView(OnlineMenuView(onBack: {}, onStart: { _ in }))
        case .firstTurn:
            return game(scenes.firstTurn())
        case .flightDraw:
            return game(scenes.firstTurn())
        case .firstPlay, .flightThrow, .hint: return game(drawn(scenes.firstTurn()))
        case .firstWins: return game(drawn(scenes.firstWins()))
        case .table, .newGroup, .leave, .help, .groups, .layOff: return game(scenes.table())
        case .late: return game(scenes.late())
        case .marked: return game(scenes.late().map(drawn))
        case .question: return game(scenes.question())
        case .opening, .arrange, .flightOpen, .goal: return game(scenes.opening())
        case .scores: return game(scenes.thirdHand())
        case .result: return game(scenes.finishedHand())
        case .won: return game(scenes.wonHand())
        case .gameOver: return game(scenes.finishedGame())
        case .table5: return game(five.table(seed: 28))
        case .result5, .hand5: return game(five.finishedHand(seed: 1))
        case .scores5: return game(five.thirdHand(seed: 1))
        case .over5: return game(five.finishedGame(seed: 4))
        case .table3: return game(DemoScenes(playerName: playerName, botNames: ["Ayşe", "Mehmet"]).table(seed: 1))
        case .timeTray: return online(scenes.opening())
        case .timePanel, .timeUp: return online(scenes.table())
        }
    }

    /// The page of the score panel with one hand and the cards that were left: which hand, from 0.
    static var handInDetail: Int? { screen == .hand5 ? 1 : nil }

    private static var scenes: DemoScenes { DemoScenes(playerName: playerName) }
    private static var five: DemoScenes { DemoScenes(playerName: playerName, botNames: ["Ayşe", "Mehmet", "Zeynep", "Abdurrahman"]) }

    /// She has drawn: the "meld / discard" part of her turn.
    private static func drawn(_ s: GameState) -> GameState {
        var s = s
        try? s.apply(.drawDeck, by: 0)
        return s
    }

    @MainActor private static func game(_ state: GameState?) -> AnyView {
        AnyView(GameView(session: HostSession(state: state ?? scenes.firstTurn(), mySeat: 0), onExit: {}))
    }

    /// A seat at an online table in which nothing happens by itself.
    @MainActor private final class OnlineTable: GameSession {
        override var isOnline: Bool { true }
        override var roomCode: String? { "K7M2P" }
    }

    @MainActor private static func online(_ state: GameState?) -> AnyView {
        let session = OnlineTable()
        session.state = state ?? scenes.firstTurn()
        return AnyView(GameView(session: session, onExit: {}))
    }

    /// What happens to her time as soon as the table can be seen.
    @MainActor static func letTimePass(_ session: GameSession) {
        switch screen {
        case .timeTray: session.banner = BannerMessage(key: BannerMessage.timeEnds, args: ["30"], tone: .warning)
        case .timePanel: session.banner = BannerMessage(key: BannerMessage.timeLeft, args: ["30"], tone: .warning)
        case .timeUp:
            var tracker = AwayTracker()
            session.state?.playTimeout(seat: 0, tracker: &tracker)
        default: break
        }
    }

    /// How long a card is on its way in a picture of it; nothing else happens in the meantime (`GameSpeed.pause`).
    static var flightTime: Double? {
        guard let screen, [.flightDraw, .flightOpen, .flightThrow].contains(screen) else { return nil }
        return 14
    }
    /// The move that sends it off.
    static func flight(me: PlayerState, opening: [[Int]]?) -> Action? {
        switch screen {
        case .flightDraw: return .drawDeck
        case .flightOpen: return opening.map { .open(groups: $0, discard: nil) }
        case .flightThrow: return .discard(card: me.hand[5].id)
        default: return nil
        }
    }

    /// The suit signs that fall when she has won stand still in the picture of it, this many seconds after the start.
    static var celebration: Double? { screen == .won ? 2.5 : nil }

    /// The first card of hers that a group takes.
    static func fitting(in s: GameState) -> Int? {
        s.players[0].hand.first { !Advisor.legalTargets(state: s, seat: 0, card: $0.id).isEmpty }?.id
    }

    /// The first card of hers that a group takes in more than one way.
    static func layOff(in s: GameState) -> PendingLayOff? {
        for card in s.players[0].hand {
            for m in s.melds {
                let options = m.options(for: card, config: s.config)
                if options.count > 1 { return PendingLayOff(card: card, meld: m, options: options) }
            }
        }
        return nil
    }

    /// How far the lesson plays by itself.
    static var lesson: (step: Int, done: Bool)? {
        let parts = (screen?.rawValue ?? "").split(separator: "-")
        guard parts.first == "lesson", parts.count > 1, let step = Int(parts[1]) else { return nil }
        return (step, parts.last == "done")
    }

    /// The tray screens open the tray by themselves.
    static var opensTray: Bool { screen == .opening || screen == .newGroup || screen == .timeTray || fillsTray }
    /// … and in this one three of her cards are on it: a finished group and the start of the next one.
    static var fillsTray: Bool { screen == .arrange }

    // MARK: Lobbies

    /// A lobby with made-up people. `live: false` keeps it away from Firebase (no listeners, no timers).
    @MainActor private static func lobby(quick: Bool, host: Bool) -> LobbyModel {
        let me = AppUser(uid: "me", name: playerName, email: nil, provider: .apple)
        let friend = !quick ? "Abdurrahman" : language == .tr ? "Ahmet" : "Alex"       // a long name must fit too
        var room = Room(code: "K7M2P", hostUid: host ? "me" : "friend", status: "lobby", isPublic: quick, quick: quick,
                        maxPlayers: quick ? 4 : 5,
                        seats: [Seat(uid: host ? "me" : "friend", name: host ? playerName : friend, isBot: false),
                                Seat(uid: host ? "friend" : "me", name: host ? friend : playerName, isBot: false)],
                        config: LobbyPolicy.quickConfig)
        room.createdAt = Date()
        room.hostSeenAt = Date()
        let model = LobbyModel(room: room, user: me, live: false)
        if quick { model.secondsLeft = 14 }
        return model
    }
}
#endif
