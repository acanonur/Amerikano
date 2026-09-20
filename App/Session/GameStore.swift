import Foundation
import AmerikanoCore

/// What the Home screen shows on the "Kaldığınız yerden devam edin" card.
struct SavedSummary: Codable, Equatable {
    var handIndex: Int
    var handCount: Int
    var contractKey: String          // "<ruleSetId>/<contractId>"
    var contract: Contract           // for `L10n.contractPhrase`
    var playerNames: [String]
    var savedAt: Date
}

private struct SavedGame: Codable {
    var version = 1
    var state: GameState
    var mySeat: Int
    var order: [Int]
    var summary: SavedSummary
}

/// Autosave of offline games: `Application Support/current-game.json`, atomic and debounced (0.3 s).
@MainActor
final class GameStore: ObservableObject {
    static let shared = GameStore()

    @Published private(set) var savedSummary: SavedSummary?
    var hasSavedGame: Bool { savedSummary != nil }

    private let url: URL
    private var pending: SavedGame?
    private var debounce: Task<Void, Never>?

    init(fileURL: URL? = nil) {
        if let fileURL { url = fileURL } else {
            let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? FileManager.default.temporaryDirectory
            url = dir.appendingPathComponent("current-game.json")
        }
        savedSummary = Self.read(url)?.summary
    }

    func save(state: GameState, mySeat: Int, order: [Int]) {
        let summary = SavedSummary(handIndex: state.handIndex, handCount: state.handCount,
                                   contractKey: "\(state.config.ruleSetId)/\(state.contract.id)", contract: state.contract,
                                   playerNames: state.players.map { $0.name }, savedAt: Date())
        pending = SavedGame(state: state, mySeat: mySeat, order: order, summary: summary)
        if savedSummary != summary { savedSummary = summary }
        debounce?.cancel()
        debounce = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    /// Writes any waiting save right now (call when the app goes to the background).
    func flush() {
        debounce?.cancel()
        guard let game = pending else { return }
        pending = nil
        guard let data = try? JSONEncoder().encode(game) else { return }
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: url, options: .atomic)
    }

    /// A session for the saved game, or nil when there is none (or it cannot be read).
    func resume() -> GameSession? {
        flush()
        guard let game = Self.read(url) else {
            if FileManager.default.fileExists(atPath: url.path) { clear() }
            return nil
        }
        return HostSession(state: game.state, mySeat: game.mySeat, handOrder: game.order)
    }

    func clear() {
        debounce?.cancel()
        pending = nil
        try? FileManager.default.removeItem(at: url)
        savedSummary = nil
    }

    private static func read(_ url: URL) -> SavedGame? {
        guard let data = try? Data(contentsOf: url), let g = try? JSONDecoder().decode(SavedGame.self, from: data),
              g.version == 1, g.state.phase != .gameOver else { return nil }
        return g
    }
}
