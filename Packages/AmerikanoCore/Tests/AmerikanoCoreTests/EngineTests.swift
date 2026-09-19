import XCTest
@testable import AmerikanoCore

final class EngineTests: XCTestCase {
    let cfg = RuleConfig()

    func card(_ id: Int, _ s: Suit?, _ r: Int) -> Card { Card(id: id, suit: s, rank: r) }

    func testDeckSize() {
        XCTAssertEqual(Card.makeDeck(decks: 2, jokers: 2).count, 106)
    }

    func testSetAndRunMake() {
        let set = Meld.make(from: [card(1, .spades, 7), card(2, .hearts, 7), card(3, .clubs, 7)], allowJokers: false, config: cfg)
        XCTAssertEqual(set?.kind, .set)
        let dupSuit = Meld.make(from: [card(1, .spades, 7), card(2, .spades, 7), card(3, .clubs, 7)], allowJokers: false, config: cfg)
        XCTAssertNil(dupSuit)
        let run = Meld.make(from: [card(3, .hearts, 6), card(1, .hearts, 5), card(2, .hearts, 7)], allowJokers: false, config: cfg)
        XCTAssertEqual(run?.kind, .run)
        XCTAssertEqual(run?.low, 5)
        // Q-K-A
        XCTAssertEqual(Meld.make(from: [card(1, .hearts, 12), card(2, .hearts, 13), card(3, .hearts, 1)], allowJokers: false, config: cfg)?.low, 12)
        // K-A-2 dönen seri yok
        XCTAssertNil(Meld.make(from: [card(1, .hearts, 13), card(2, .hearts, 1), card(3, .hearts, 2)], allowJokers: false, config: cfg))
        // joker ile boşluk
        let j = Meld.make(from: [card(1, .hearts, 5), card(2, .hearts, 7), card(9, nil, 0)], allowJokers: true, config: cfg)
        XCTAssertEqual(j?.cards.map { $0.rank }, [5, 0, 7])
        XCTAssertNil(Meld.make(from: [card(1, .hearts, 5), card(2, .hearts, 7), card(9, nil, 0)], allowJokers: false, config: cfg))
    }

    func testLayOffAndSwap() {
        var run = Meld.make(from: [card(1, .hearts, 5), card(9, nil, 0), card(3, .hearts, 7)], allowJokers: true, config: cfg)!
        XCTAssertTrue(run.options(for: card(4, .hearts, 8), config: cfg).contains(.runHigh))
        XCTAssertTrue(run.options(for: card(5, .hearts, 4), config: cfg).contains(.runLow))
        XCTAssertTrue(run.options(for: card(6, .hearts, 6), config: cfg).contains(.swap(joker: 9)))
        XCTAssertTrue(run.options(for: card(7, .spades, 8), config: cfg).isEmpty)
        let joker = run.apply(.swap(joker: 9), card: card(6, .hearts, 6))
        XCTAssertEqual(joker?.id, 9)
    }

    func testSolverFindsOpening() {
        let hand = [card(1, .spades, 7), card(2, .hearts, 7), card(3, .clubs, 7),
                    card(4, .hearts, 3), card(5, .hearts, 4), card(6, .hearts, 5), card(7, .clubs, 12), card(8, .clubs, 1)]
        let contract = Contract(id: 1, [Requirement(.set, 3), Requirement(.run, 3)])
        let sol = Solver.findOpening(hand: hand, contract: contract, config: cfg)
        XCTAssertEqual(sol?.count, 2)
    }

    func testGoOutPartitionWithJoker() {
        let hand = [card(1, .spades, 7), card(2, .hearts, 7), card(3, .clubs, 7),
                    card(4, .hearts, 3), card(5, .hearts, 4), card(9, nil, 0), card(8, .clubs, 1)]
        let r = Solver.findGoOut(hand: hand, config: cfg)
        XCTAssertNotNil(r)
        XCTAssertEqual(r?.discard?.id, 8)
    }

    /// Botlarla baştan sona oyun: motor kilitlenmemeli, kurallar ihlal edilmemeli.
    func testFullBotGamesTerminate() throws {
        for ruleSet in RuleSets.all {
            var config = RuleConfig()
            config.ruleSetId = ruleSet.id
            let players = (0..<4).map { PlayerState(id: $0, name: "Bot\($0)", isBot: true, botLevel: [.easy, .normal, .hard, .normal][$0]) }
            var state = GameState(players: players, config: config)
            var steps = 0
            while state.phase != .gameOver {
                steps += 1
                XCTAssertLessThan(steps, 300_000, "kilitlendi: \(ruleSet.id)")
                if steps >= 300_000 { return }
                if state.phase == .handOver { try state.apply(.nextHand, by: 0); continue }
                for seat in state.claimEligibleSeats() where Bot.wantsClaim(state: state, seat: seat) {
                    try state.apply(.claim, by: seat); break
                }
                let seat = state.current
                let action = Bot.nextAction(state: state, seat: seat)
                do { try state.apply(action, by: seat) } catch {
                    XCTFail("Bot geçersiz hamle yaptı: \(action) \(error)")
                    return
                }
                // Kart korunumu
                if state.phase == .play || state.phase == .draw {
                    let total = state.deck.count + state.discard.count + state.melds.reduce(0) { $0 + $1.cards.count } + state.players.reduce(0) { $0 + $1.hand.count }
                    XCTAssertEqual(total, 106)
                }
            }
            XCTAssertEqual(state.players[0].handScores.count, ruleSet.hands.count)
        }
    }
}
