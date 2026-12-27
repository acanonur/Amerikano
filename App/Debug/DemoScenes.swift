#if DEBUG
import Foundation
import AmerikanoCore

/// Repeatable positions for the screenshots (see `ScreenshotMode`). Only the engine is used here, so the scenes can be
/// checked without a simulator. The numbers were picked by playing a few hundred deals and keeping good-looking ones.
struct DemoScenes {
    var playerName: String
    var botNames = ["Ayşe", "Mehmet", "Zeynep"]

    static let dealSeed: UInt64 = 20_261_129
    static let tableSeed: UInt64 = 11
    static let openingSeed: UInt64 = 10
    static let questionSeed: UInt64 = 6
    static let lateSeed: UInt64 = 24
    static let handSeed: UInt64 = 3
    static let wonSeed: UInt64 = 323
    static let gameSeed: UInt64 = 2

    private func players() -> [PlayerState] {
        var list = [PlayerState(id: 0, name: playerName, isBot: false)]
        for (i, name) in botNames.enumerated() { list.append(PlayerState(id: i + 1, name: name, isBot: true, botLevel: .normal)) }
        return list
    }

    private func start(_ seed: UInt64) -> GameState {
        var config = RuleConfig()
        config.handsToPlay = 4
        return GameState(players: players(), config: config, seed: seed)
    }

    /// Plays every seat with the computer (hers at the best level) until `stop` says so.
    private func play(_ seed: UInt64, until stop: (GameState) -> Bool) -> GameState? {
        var s = start(seed)
        var steps = 0
        while steps < 6_000, !stop(s) {
            steps += 1
            do {
                if s.phase == .handOver { try s.apply(.nextHand, by: 0); continue }
                guard s.phase != .gameOver else { return nil }
                s.players[0].botLevel = .hard
                try s.apply(Bot.nextAction(state: s, seat: s.current), by: s.current)
            } catch { return nil }
        }
        guard stop(s) else { return nil }
        s.players[0].botLevel = .normal
        return s
    }

    /// Her very first turn: a fresh deal, the deck and the first thrown card on the table.
    func firstTurn(seed: UInt64 = dealSeed) -> GameState {
        var s = start(seed)
        s.current = 0
        s.phase = .draw
        return s
    }

    /// Her first turn in "three sets of four", the one hand that is won by opening it.
    func firstWins() -> GameState {
        var s = firstTurn()
        s.contracts = [RuleSets.zor1.hands[3]]
        return s
    }

    /// The table in full swing: three players have groups down, it is her turn and she has a new group in her hand.
    func table(seed: UInt64 = tableSeed) -> GameState? {
        play(seed) { s in
            s.current == 0 && s.phase == .play && s.players[0].opened && s.melds.count >= 5
                && !Advisor.newGroupsNow(state: s, seat: 0).isEmpty
        }
    }

    /// She can open for the first time.
    func opening(seed: UInt64 = openingSeed) -> GameState? {
        play(seed) { s in s.current == 0 && s.phase == .play && s.melds.count >= 2 && Advisor.canOpenNow(state: s, seat: 0) != nil }
    }

    /// A computer has thrown a card she could use, and another computer is in turn.
    func question(seed: UInt64 = questionSeed) -> GameState? {
        play(seed) { s in
            guard s.phase == .draw, s.current != 0, s.lastDiscardBy != 0, s.melds.count >= 2 else { return false }
            var desk = ClaimDesk()
            desk.sync(s)
            return desk.step(s) == .ask([0])
        }
    }

    /// Late in the first hand: everybody has opened and she is to draw. There is no room for so many whole cards.
    func late(seed: UInt64 = lateSeed) -> GameState? {
        play(seed) { s in s.current == 0 && s.phase == .draw && s.handIndex == 0 && s.players.allSatisfy(\.opened) && s.melds.count >= 9 }
    }

    /// Her turn in the third hand: the points of two hands are written down.
    func thirdHand(seed: UInt64 = handSeed) -> GameState? {
        play(seed) { s in s.current == 0 && s.phase == .draw && s.handIndex == 2 }
    }

    /// A hand that has just ended. With this deal every line of the result is needed: for checking the layout.
    func finishedHand(seed: UInt64 = handSeed) -> GameState? {
        play(seed) { s in s.phase == .handOver && s.handIndex == 1 }
    }

    /// The same, but she has won it and leads by two points: for the pictures in the stores.
    func wonHand() -> GameState? { finishedHand(seed: Self.wonSeed) }

    /// The end of a short game.
    func finishedGame(seed: UInt64 = gameSeed) -> GameState? {
        guard var s = play(seed, until: { $0.phase == .handOver && $0.handIndex == $0.handCount - 1 }) else { return nil }
        try? s.apply(.nextHand, by: 0)
        return s
    }
}
#endif
