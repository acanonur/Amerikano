import Foundation
import AmerikanoCore

/// What the home screen shows about the unfinished game.
struct SavedSummary: Codable, Equatable {
    var handIndex: Int
    var handCount: Int
    var contract: Contract           // for `L10n.contractPhrase`
    var playerNames: [String]
}

private struct SavedGame: Codable {
    var version = 1
    var state: GameState
    var mySeat: Int
    var order: [Int]
    var summary: SavedSummary
}

/// Saves games against the computer after every move, so nothing is lost when the phone rings or the app is closed.
@MainActor
final class GameStore: ObservableObject {
    static let shared = GameStore()

    @Published private(set) var savedSummary: SavedSummary?

    private let file = SaveFile<SavedGame>("current-game.json")

    private init() { savedSummary = read()?.summary }

    func save(state: GameState, mySeat: Int, order: [Int]) {
        let summary = SavedSummary(handIndex: state.handIndex, handCount: state.handCount, contract: state.contract,
                                   playerNames: state.players.map { $0.name })
        if savedSummary != summary { savedSummary = summary }
        file.save(SavedGame(state: state, mySeat: mySeat, order: order, summary: summary))
    }

    /// Writes any waiting save right now.
    func flush() { file.flush() }

    /// A session for the saved game, or nil when there is none (or it cannot be read).
    func resume() -> GameSession? {
        flush()
        guard let game = read() else { clear(); return nil }
        return HostSession(state: game.state, mySeat: game.mySeat, handOrder: game.order)
    }

    func clear() {
        file.clear()
        savedSummary = nil
    }

    private func read() -> SavedGame? {
        guard let game = file.read(), game.version == 1, game.state.phase != .gameOver else { return nil }
        return game
    }
}
