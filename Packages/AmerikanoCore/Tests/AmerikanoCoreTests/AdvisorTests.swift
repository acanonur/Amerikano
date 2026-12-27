import XCTest
@testable import AmerikanoCore

final class AdvisorTests: XCTestCase {
    let cfg = RuleConfig()
    func card(_ id: Int, _ s: Suit?, _ r: Int) -> Card { Card(id: id, suit: s, rank: r) }

    // MARK: Tutorial

    func testScriptedTutorialReachesLegalOpeningOnTurnTwo() throws {
        var s = Tutorial.scriptedState(playerName: "Sen", botNames: ["Ayşe", "Mehmet", "Zeynep"])
        XCTAssertEqual(s.players.map { $0.hand.count }, [13, 13, 13, 13])
        XCTAssertEqual(s.contract.expanded.count, 2)
        // Turn 1: she draws from the deck and discards K♥.
        try s.apply(.drawDeck, by: 0)
        let kh = s.players[0].hand.first { $0.suit == .hearts && $0.rank == 13 }!
        try s.apply(.discard(card: kh.id), by: 0)
        // Three .normal bots (no random choices) play their first turn.
        var guardCount = 0
        while s.current != 0 {
            guardCount += 1; XCTAssertLessThan(guardCount, 20)
            let seat = s.current
            for c in s.claimEligibleSeats() where Bot.wantsClaim(state: s, seat: c) { XCTFail("unexpected claim"); return }
            try s.apply(Bot.nextAction(state: s, seat: seat), by: seat)
        }
        let top = try XCTUnwrap(s.discard.last)
        XCTAssertEqual(top.suit, .diamonds); XCTAssertEqual(top.rank, 4)
        XCTAssertEqual(s.players[0].turnsTaken, 1)
        // Turn 2: the coach says take the discard, then open.
        let h1 = Advisor.hint(state: s, seat: 0)
        XCTAssertEqual(h1.kind, .drawDiscard)
        try s.apply(try XCTUnwrap(h1.action), by: 0)
        let groups = try XCTUnwrap(Advisor.canOpenNow(state: s, seat: 0))
        XCTAssertEqual(groups.count, 2)
        let h2 = Advisor.hint(state: s, seat: 0)
        XCTAssertEqual(h2.kind, .openNow)
        try s.apply(try XCTUnwrap(h2.action), by: 0)
        XCTAssertTrue(s.players[0].opened)
        XCTAssertEqual(Advisor.hint(state: s, seat: 0).kind, .discard)
    }

    func testInTheLessonBothPilesCompleteTheOpening() throws {
        let start = Tutorial.lessonState(playerName: "Siz", botNames: [])
        XCTAssertNil(Solver.findOpening(hand: start.players[0].hand, contract: start.contract, config: start.config), "nothing to learn otherwise")
        for action in [Action.drawDeck, .drawDiscard] {
            var s = start
            let seen = try XCTUnwrap(s.discard.last)
            try s.apply(action, by: 0)
            if action == .drawDiscard { XCTAssertTrue(s.players[0].hand.contains(seen), "she gets the card she saw") }
            let groups = try XCTUnwrap(Solver.findOpening(hand: s.players[0].hand, contract: s.contract, config: s.config))
            try s.apply(.open(groups: groups.map { $0.map { $0.id } }, discard: nil), by: 0)
            try s.apply(.discard(card: s.players[0].hand[0].id), by: 0)
        }
    }

    func testSeededDealsReproducible() {
        let players = (0..<4).map { PlayerState(id: $0, name: "P\($0)", isBot: true) }
        var a = GameState(players: players, config: cfg, seed: 42)
        var b = GameState(players: players, config: cfg, seed: 42)
        let c = GameState(players: players, config: cfg, seed: 43)
        XCTAssertEqual(a.players.map { $0.hand.map { $0.id } }, b.players.map { $0.hand.map { $0.id } })
        XCTAssertNotEqual(a.players[0].hand.map { $0.id }, c.players[0].hand.map { $0.id })
        a.handIndex = 1; b.handIndex = 1; a.startHand(); b.startHand()
        XCTAssertEqual(a.deck.map { $0.id }, b.deck.map { $0.id })
        var r1 = SeededRNG(seed: 1), r2 = SeededRNG(seed: 1)
        XCTAssertEqual(r1.next(), r2.next())
    }

    // MARK: Hints are always legal

    func testHintsAlwaysLegalOverFullGames() throws {
        for (n, ruleSet) in RuleSets.all.enumerated() {
            // Seven hands spread over each list keep every kind of contract in the test without playing them all.
            var config = RuleConfig(); config.ruleSetId = ruleSet.id; config.handsToPlay = 7
            let players = (0..<4).map { PlayerState(id: $0, name: "B\($0)", isBot: true, botLevel: [.normal, .hard, .normal, .easy][$0]) }
            var s = GameState(players: players, config: config, seed: UInt64(100 + n))
            var steps = 0
            while s.phase != .gameOver {
                steps += 1; XCTAssertLessThan(steps, 300_000); if steps >= 300_000 { return }
                if s.phase == .handOver { try s.apply(.nextHand, by: 0); continue }
                for seat in s.players.indices where seat != s.current {
                    let h = Advisor.hint(state: s, seat: seat)
                    if let a = h.action { var t = s; XCTAssertNoThrow(try t.apply(a, by: seat), "\(h.kind)") }
                }
                let seat = s.current
                let h = Advisor.hint(state: s, seat: seat)
                XCTAssertNotEqual(h.kind, .none)
                if let a = h.action {
                    var t = s
                    do { try t.apply(a, by: seat) } catch { XCTFail("illegal hint \(h.kind) \(a): \(error)"); return }
                } else { XCTAssertTrue([.cannotOpenYet, .needCards].contains(h.kind), "\(h.kind)"); XCTAssertNotNil(h.discardID) }
                let items = Advisor.contractProgress(state: s, seat: seat)
                XCTAssertEqual(items.count, s.contract.expanded.count)
                try s.apply(Bot.nextAction(state: s, seat: seat), by: seat)
            }
        }
    }

    func testContractProgressAndMissing() {
        let hand = [card(1, .spades, 7), card(2, .hearts, 7), card(3, .diamonds, 5), card(4, .diamonds, 6), card(5, .clubs, 12)]
        var s = Tutorial.scriptedState(playerName: "A", botNames: ["b", "c", "d"])
        s.players[0].hand = hand; s.players[0].turnsTaken = 2; s.phase = .play
        let items = Advisor.contractProgress(state: s, seat: 0)
        XCTAssertEqual(items.count, 2)
        XCTAssertTrue(items.allSatisfy { !$0.satisfied })
        XCTAssertEqual(items.map { $0.have }.sorted(), [2, 2])
        let h = Advisor.hint(state: s, seat: 0)
        XCTAssertEqual(h.kind, .needCards)
        XCTAssertEqual(h.missing.count, 2)
        XCTAssertNil(Advisor.canOpenNow(state: s, seat: 0))
    }

    func testCannotOpenYetOnFirstTurn() {
        var s = Tutorial.scriptedState(playerName: "A", botNames: ["b", "c", "d"])
        try? s.apply(.drawDeck, by: 0)
        XCTAssertEqual(Advisor.hint(state: s, seat: 0).kind, .cannotOpenYet)
        XCTAssertNil(Advisor.canOpenNow(state: s, seat: 0))
        XCTAssertEqual(Advisor.hint(state: s, seat: 1).kind, .wait)
    }

    func testLegalTargets() throws {
        var s = Tutorial.scriptedState(playerName: "A", botNames: ["b", "c", "d"])
        s.players[0].opened = true; s.players[0].openedTurn = 1; s.players[0].turnsTaken = 3; s.phase = .play
        s.melds = [Meld.make(from: [card(90, .hearts, 5), card(91, .hearts, 6), card(92, .hearts, 7)], allowJokers: false, config: cfg, owner: 1, id: 1)!]
        s.players[0].hand = [card(93, .hearts, 8), card(94, .clubs, 8)]
        XCTAssertEqual(Advisor.legalTargets(state: s, seat: 0, card: 93).first?.options, [.runHigh])
        XCTAssertTrue(Advisor.legalTargets(state: s, seat: 0, card: 94).isEmpty)
        let h = Advisor.hint(state: s, seat: 0)
        XCTAssertEqual(h.kind, .layOff); XCTAssertEqual(h.cardIDs, [93])
    }

    // MARK: arrangeHand

    func testArrangeGroupsContractFirst() {
        let hand = [card(1, .spades, 7), card(2, .hearts, 7), card(3, .clubs, 7),
                    card(4, .diamonds, 4), card(5, .diamonds, 5), card(6, .diamonds, 6),
                    card(7, .spades, 13), card(8, .clubs, 9), card(9, .hearts, 3), card(10, nil, 0)]
        let contract = Contract(id: 1, [Requirement(.set, 3), Requirement(.run, 3)])
        let a = Solver.arrangeHand(hand: hand, contract: contract, config: cfg)
        XCTAssertEqual(a.groups[0].kind, .set); XCTAssertTrue(a.groups[0].contractRelevant); XCTAssertTrue(a.groups[0].complete)
        XCTAssertEqual(Set(a.groups[0].cardIDs), [1, 2, 3])
        XCTAssertEqual(a.groups[1].kind, .run); XCTAssertEqual(a.groups[1].cardIDs, [4, 5, 6])
        // joker on its own, leftovers last
        XCTAssertEqual(a.groups[a.groups.count - 2].cardIDs, [10])
        XCTAssertNil(a.groups.last!.kind)
        XCTAssertEqual(Set(a.order), Set(hand.map { $0.id }))
        XCTAssertEqual(a.order.count, hand.count)
    }

    func testArrangePartialGetsJokerAndReportsMissing() {
        let hand = [card(1, .spades, 7), card(2, .hearts, 7), card(4, .diamonds, 5), card(5, .diamonds, 6),
                    card(10, nil, 0), card(11, .clubs, 12)]
        let contract = Contract(id: 1, [Requirement(.set, 3), Requirement(.run, 3)])
        var cfg2 = cfg; cfg2.jokerInFirstMeld = false
        let a = Solver.arrangeHand(hand: hand, contract: contract, config: cfg2)
        let partials = a.groups.filter { !$0.complete && $0.kind != nil }
        XCTAssertEqual(partials.count, 2)
        XCTAssertTrue(partials.allSatisfy { $0.missing == 1 && $0.contractRelevant })
        // joker not allowed in the opening: it stays on its own
        XCTAssertTrue(a.groups.contains { $0.kind == nil && $0.cardIDs == [10] })
        cfg2.jokerInFirstMeld = true
        let b = Solver.arrangeHand(hand: hand, contract: contract, config: cfg2)
        XCTAssertEqual(b.groups.filter { $0.complete }.count, 1)
        XCTAssertEqual(Set(b.order), Set(hand.map { $0.id }))
    }

    func testArrangeIsDeterministicAndPreservesCards() {
        var rng = SeededRNG(seed: 7)
        for ruleSet in RuleSets.all {
            for contract in ruleSet.hands {
                var deck = Card.makeDeck(decks: 2, jokers: 2); deck.shuffle(using: &rng)
                let hand = Array(deck.prefix(14))
                let a = Solver.arrangeHand(hand: hand, contract: contract, config: cfg)
                let b = Solver.arrangeHand(hand: hand.reversed(), contract: contract, config: cfg)
                XCTAssertEqual(a.order, b.order); XCTAssertEqual(a.groups, b.groups)
                XCTAssertEqual(a.order.sorted(), hand.map { $0.id }.sorted(), "\(contract.name)")
                XCTAssertEqual(a.order, a.groups.flatMap { $0.cardIDs })
                XCTAssertEqual(Set(a.groups.map { $0.id }).count, a.groups.count)
            }
        }
    }

    func testSorts() {
        let hand = [card(1, .clubs, 3), card(2, .spades, 12), card(3, nil, 0), card(4, .spades, 2), card(5, .hearts, 12)]
        XCTAssertEqual(Solver.sortedByRank(hand), [4, 1, 2, 5, 3])
        XCTAssertEqual(Solver.sortedBySuit(hand), [4, 2, 5, 1, 3])
    }
}
