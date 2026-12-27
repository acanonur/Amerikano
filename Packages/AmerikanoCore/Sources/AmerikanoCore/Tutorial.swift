import Foundation

public enum Tutorial {
    /// Deterministic 4-player deal for the first-hand tutorial. The contract is "1 üçlü küt + 1 üçlü seri".
    ///
    /// Seat 0 holds 7♠ 7♥ 7♣ + 5♦ 6♦ and a useless rest. With `.hard` bots (they never slip) the scripted
    /// path is: she draws from the deck and discards K♥ (turn 1), each bot draws from the deck and discards its
    /// junk card (Q♠, K♦, 4♦), and seat 3 discards 4♦. On her second turn 4♦ is the discard top, so the path is
    /// draw 4♦ → Otomatik Diz → open 7♠ 7♥ 7♣ + 4♦ 5♦ 6♦ → discard.
    public static func scriptedState(playerName: String, botNames: [String]) -> GameState {
        var names = botNames
        let fallback = ["Ayşe", "Mehmet", "Zeynep"]
        while names.count < 3 { names.append(fallback[names.count]) }

        var pool = Card.makeDeck(decks: 2, jokers: 2)
        func take(_ suit: Suit, _ rank: Int) -> Card {
            let i = pool.firstIndex { $0.suit == suit && $0.rank == rank }!
            return pool.remove(at: i)
        }
        func cards(_ spec: String) -> [Card] {
            // "7s 7h 10c": rank then suit letter (s h d c)
            spec.split(separator: " ").map { tok in
                let suit: Suit
                switch tok.last! { case "s": suit = .spades; case "h": suit = .hearts; case "d": suit = .diamonds; default: suit = .clubs }
                return take(suit, Int(tok.dropLast())!)
            }
        }

        let seat0 = cards("7s 7h 7c 5d 6d 2s 9c 13h 3c 11d 1s 10h 12c")
        let seat1 = cards("3h 3c 5s 5c 8d 8h 10s 10c 9h 9s 6d 6s 12s")
        let seat2 = cards("3d 3s 4s 4c 6h 6c 7h 7d 11h 11c 8c 9d 13d")
        let seat3 = cards("9d 9c 10h 10s 6c 6s 8h 8c 2s 2c 3h 3s 4d")
        let discard = cards("4c")
        // Top of the deck last: her draw, then seat 1, 2, 3 draws.
        let draws = cards("11s 5h 4h 9h").reversed()
        var deck = pool
        deck.append(contentsOf: draws)

        var players = [PlayerState(id: 0, name: playerName, isBot: false)]
        for i in 0..<3 { players.append(PlayerState(id: i + 1, name: names[i], isBot: true, botLevel: .hard)) }
        var config = RuleConfig()
        config.ruleSetId = "kolay-set-16"
        return GameState.scripted(players: players, config: config,
                                  hands: [seat0, seat1, seat2, seat3], deck: deck, discard: discard, contractIndex: 0)
    }

    /// The same deal, ready for the lesson: it is her turn to draw, she may open right away, and whichever pile she draws
    /// from, the card completes her opening. On the open pile it is the card she sees there.
    public static func lessonState(playerName: String, botNames: [String]) -> GameState {
        var g = scriptedState(playerName: playerName, botNames: botNames)
        g.current = 0
        g.phase = .draw
        g.players[0].turnsTaken = max(1, g.players[0].turnsTaken)
        let hand = g.players[0].hand
        let fits = g.deck.indices.filter { Solver.findOpening(hand: hand + [g.deck[$0]], contract: g.contract, config: g.config) != nil }
        if let forPile = fits.first, let forDeck = fits.last, forPile != forDeck, let old = g.discard.last {
            g.discard[g.discard.count - 1] = g.deck[forPile]
            g.deck[forPile] = old
            g.deck.swapAt(forDeck, g.deck.count - 1)
        }
        return g
    }
}
