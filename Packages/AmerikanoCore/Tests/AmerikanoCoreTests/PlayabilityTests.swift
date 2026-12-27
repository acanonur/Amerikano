import XCTest
@testable import AmerikanoCore

/// Rules and helpers that decide whether the game is pleasant to play: hands that can really be finished, computers of
/// clearly different strength, no needless questions, short games.
final class PlayabilityTests: XCTestCase {
    private let cfg = RuleConfig()
    private func card(_ id: Int, _ s: Suit?, _ r: Int) -> Card { Card(id: id, suit: s, rank: r) }

    /// Seat 0 is up, has drawn, and opened `ago` turns ago. The other seats hold one harmless card each.
    private func opened(hand: [Card], ago: Int = 1, melds: [Meld] = [], config: RuleConfig? = nil) -> GameState {
        let players = (0..<4).map { PlayerState(id: $0, name: "P\($0)", isBot: $0 > 0) }
        var s = GameState.scripted(players: players, config: config ?? cfg,
                                   hands: [hand, [card(200, .clubs, 2)], [card(201, .clubs, 3)], [card(202, .clubs, 4)]],
                                   deck: [card(210, .hearts, 2), card(211, .hearts, 9)], discard: [card(212, .spades, 12)], contractIndex: 0)
        s.phase = .play
        s.players[0].opened = true
        s.players[0].turnsTaken = 3
        s.players[0].openedTurn = 3 - ago
        s.melds = melds
        s.nextMeldID = (melds.map { $0.id }.max() ?? 0) + 1
        return s
    }

    // MARK: New groups after opening (the usual Amerikano rule)

    func testAfterOpeningFurtherSetsAndRunsMayGoDown() throws {
        let hand = [card(1, .spades, 8), card(2, .hearts, 8), card(3, .diamonds, 8), card(4, .clubs, 5), card(5, .clubs, 6), card(6, .clubs, 7), card(7, .hearts, 13)]
        var s = opened(hand: hand)
        try s.apply(.newGroup(cards: [1, 2, 3]), by: 0)
        XCTAssertEqual(s.melds.last?.kind, .set)
        XCTAssertEqual(s.melds.last?.owner, 0)
        try s.apply(.newGroup(cards: [6, 4, 5]), by: 0)
        XCTAssertEqual(s.melds.last?.kind, .run)
        XCTAssertEqual(s.melds.last?.cards.map { $0.rank }, [5, 6, 7], "a run is laid down in order, however it was picked")
        XCTAssertEqual(Set(s.melds.map { $0.id }).count, 2)
        XCTAssertEqual(s.players[0].hand.map { $0.id }, [7])
        XCTAssertEqual(s.phase, .play, "the turn still ends with a discard")
        XCTAssertEqual(s.moves?.suffix(2).map { $0.kind }, [.newGroup, .newGroup])
    }

    func testNewGroupsWaitOneTurnAfterOpeningLikeAddingCards() {
        let hand = [card(1, .spades, 8), card(2, .hearts, 8), card(3, .diamonds, 8), card(7, .hearts, 13)]
        var sameTurn = opened(hand: hand, ago: 0)
        XCTAssertFalse(sameTurn.canLayNewGroup(seat: 0))
        XCTAssertThrowsError(try sameTurn.apply(.newGroup(cards: [1, 2, 3]), by: 0))
        XCTAssertTrue(Advisor.newGroupsNow(state: sameTurn, seat: 0).isEmpty)
    }

    func testNewGroupsMayUseAJokerButNotAFrozenOne() throws {
        let hand = [card(1, .spades, 8), card(2, .spades, 9), card(3, nil, 0), card(7, .hearts, 13)]
        var s = opened(hand: hand)
        XCTAssertEqual(Advisor.newGroupsNow(state: s, seat: 0).map { Set($0) }, [[1, 2, 3]], "a joker is suggested when nothing goes without one")
        var frozen = s
        frozen.players[0].frozenJokers = [3]
        XCTAssertThrowsError(try frozen.apply(.newGroup(cards: [1, 2, 3]), by: 0))
        XCTAssertTrue(Advisor.newGroupsNow(state: frozen, seat: 0).isEmpty)
        try s.apply(.newGroup(cards: [1, 2, 3]), by: 0)
        XCTAssertEqual(s.melds.last?.kind, .run)
    }

    func testWhatIsNotANewGroup() {
        let hand = [card(1, .spades, 8), card(2, .hearts, 8), card(3, .diamonds, 9), card(4, .spades, 8), card(7, .hearts, 13)]
        var s = opened(hand: hand)
        XCTAssertThrowsError(try s.apply(.newGroup(cards: [1, 2]), by: 0), "a pair is not a group of its own")
        XCTAssertThrowsError(try s.apply(.newGroup(cards: [1, 2, 3]), by: 0))
        XCTAssertThrowsError(try s.apply(.newGroup(cards: [1, 2, 4]), by: 0), "two eights of spades")
        XCTAssertThrowsError(try s.apply(.newGroup(cards: [1, 1, 2]), by: 0), "the same card twice")
        XCTAssertThrowsError(try s.apply(.newGroup(cards: [1, 2, 99]), by: 0), "a card that is not in the hand")
        XCTAssertThrowsError(try s.apply(.newGroup(cards: [1, 2, 3]), by: 1), "not this seat's turn")
        XCTAssertEqual(s.players[0].hand.count, 5, "a refused move changes nothing")
        s.players[0].opened = false
        XCTAssertThrowsError(try s.apply(.newGroup(cards: [1, 2, 3]), by: 0), "the contract comes first")
        var houseRule = cfg
        houseRule.newGroupsAfterOpening = false
        let three = [card(1, .spades, 8), card(2, .hearts, 8), card(3, .diamonds, 8), card(7, .hearts, 13)]
        var strict = opened(hand: three, config: houseRule)
        XCTAssertThrowsError(try strict.apply(.newGroup(cards: [1, 2, 3]), by: 0), "switched off as a house rule")
    }

    func testAHandCanEndWithANewGroup() throws {
        var s = opened(hand: [card(1, .spades, 8), card(2, .hearts, 8), card(3, .diamonds, 8)])
        try s.apply(.newGroup(cards: [1, 2, 3]), by: 0)
        XCTAssertEqual(s.phase, .handOver)
        XCTAssertEqual(s.lastResult?.winnerSeat, 0)
        XCTAssertEqual(s.lastResult?.points[0], 0)
    }

    /// With a third card of another suit, or a joker, a pair becomes a set. Without this rule nobody could finish "six pairs":
    /// they leave one card in the hand, and it could never go anywhere.
    func testAPairOnTheTableTakesAThirdCard() throws {
        let hand = [card(1, .diamonds, 8), card(2, .spades, 8), card(3, .hearts, 9), card(4, nil, 0), card(5, .clubs, 8), card(7, .hearts, 13)]
        let eights = Meld.make(from: [card(11, .spades, 8), card(12, .hearts, 8)], allowJokers: false, config: cfg, owner: 1, id: 1)!
        let twins = Meld.make(from: [card(13, .clubs, 9), card(14, .clubs, 9)], allowJokers: false, config: cfg, owner: 1, id: 2)!
        var s = opened(hand: hand, melds: [eights, twins])
        XCTAssertEqual(eights.kind, .pair)
        XCTAssertEqual(Advisor.legalTargets(state: s, seat: 0, card: 1).map { $0.meld }, [1])
        XCTAssertEqual(eights.options(for: hand[2], config: cfg), [], "another number")
        XCTAssertEqual(eights.options(for: hand[1], config: cfg), [], "a set has no suit twice")
        XCTAssertEqual(twins.options(for: hand[2], config: cfg), [], "two nines of clubs stay a pair")
        XCTAssertEqual(eights.options(for: hand[3], config: cfg), [.setAdd])
        try s.apply(.layOff(card: 1, meld: 1, option: .setAdd), by: 0)
        XCTAssertEqual(s.melds[0].kind, .set)
        XCTAssertEqual(s.melds[0].cards.map { $0.id }, [11, 12, 1])
        XCTAssertThrowsError(try s.apply(.layOff(card: 2, meld: 1, option: .setAdd), by: 0))
        try s.apply(.layOff(card: 4, meld: 1, option: .setAdd), by: 0)
        XCTAssertEqual(s.melds[0].options(for: hand[4], config: cfg), [.swap(joker: 4)], "from then on it is a set like any other")
    }

    /// Full sets take no more cards, and what is left makes no group: this hand has to end when somebody opens.
    func testWhoeverOpensThreeSetsOfFourWinsTheHand() throws {
        var config = cfg
        config.ruleSetId = "zor-set-1"
        config.handsToPlay = RuleSets.find("zor-set-1").hands.count
        let suits: [Suit] = [.spades, .hearts, .diamonds, .clubs]
        let sets = [5, 9, 12].enumerated().map { n, rank in suits.enumerated().map { card(10 * n + $0.offset, $0.element, rank) } }
        let players = (0..<3).map { PlayerState(id: $0, name: "P\($0)", isBot: $0 > 0) }
        var s = GameState.scripted(players: players, config: config, hands: [sets.joined() + [card(50, .clubs, 2)], [card(51, .hearts, 13)], [card(52, .hearts, 11)]],
                                   deck: [card(60, nil, 0)], discard: [card(61, .spades, 3)], contractIndex: 3)
        XCTAssertTrue(s.contract.firstToOpenWins)
        s.players[0].turnsTaken = 4
        try s.apply(.drawDeck, by: 0)
        XCTAssertTrue(TrayRules(state: s, opened: false).endsHand, "the button says so")
        try s.apply(.open(groups: sets.map { $0.map { $0.id } }, discard: nil), by: 0)
        XCTAssertEqual(s.phase, .handOver)
        XCTAssertEqual(s.lastResult?.winnerSeat, 0)
        XCTAssertEqual(s.lastResult?.remainingHands[0], [], "what was left has been thrown away")
        XCTAssertEqual(s.lastResult?.points, [0, 120, 120], "ten each, twice because nobody else has opened, and 100 for not opening")
        XCTAssertEqual(RuleSets.all.flatMap { $0.hands }.filter { $0.firstToOpenWins }.map { $0.name }, ["Üç dörtlü küt", "Üç dörtlü küt"])
    }

    /// Before these rules nobody could finish a hand that asks only for sets or pairs, and those hands always dragged on until
    /// the deck had run out for good.
    func testEveryContractCanBeFinished() throws {
        var hands = 0, ranOut = 0, turns = 0          // of the usual list
        for set in RuleSets.all { for (h, contract) in set.hands.enumerated() {
            let usual = set.id == cfg.ruleSetId
            var ranOutHere = 0
            var config = cfg
            config.ruleSetId = set.id
            config.handsToPlay = set.hands.count
            for g in 0..<5 {
                let players = (0..<4).map { PlayerState(id: $0, name: "B\($0)", isBot: true, botLevel: .normal) }
                var s = GameState(players: players, config: config, seed: UInt64(g * 1_009 + h * 31 + 3))
                s.handIndex = h
                s.startHand()
                while s.phase == .draw || s.phase == .play {
                    for seat in s.claimEligibleSeats() where Bot.wantsClaim(state: s, seat: seat) { try s.apply(.claim, by: seat); break }
                    try s.apply(Bot.nextAction(state: s, seat: s.current), by: s.current)
                }
                if usual { hands += 1; turns += s.players.map { $0.turnsTaken }.max()! }
                if let r = s.lastResult, let w = r.winnerSeat, !r.remainingHands[w].isEmpty { ranOutHere += 1; if usual { ranOut += 1 } }
            }
            XCTAssertLessThan(ranOutHere, 3, "\(set.id): \(contract.name) hardly ever ends properly")
        } }
        XCTAssertLessThan(Double(ranOut) / Double(hands), 0.05)
        XCTAssertLessThan(Double(turns) / Double(hands), 16, "a hand should take about as long as at a real table")
    }

    // MARK: Planner

    /// `Planner.missing` against the definition: the fewest cards that, added to the hand, make the opening possible.
    func testMissingCardsAreCountedExactly() {
        var rng = SeededRNG(seed: 99)
        let contracts = [0, 1, 2, 3, 4, 5, 6, 14].map { RuleSets.kolay16.hands[$0] } + [RuleSets.zor2.hands[1]]
        let everyCard = (0..<52).map { Card(id: 1_000 + $0, suit: Suit(rawValue: $0 / 13)!, rank: $0 % 13 + 1) }
        for contract in contracts {
            for _ in 0..<6 {
                var deck = Card.makeDeck(decks: 2, jokers: 0)
                deck.shuffle(using: &rng)
                let hand = Array(deck.prefix(9))
                let claimed = Planner.missing(hand, contract: contract, config: cfg)
                func opens(_ extra: [Card]) -> Bool { Solver.findOpening(hand: hand + extra, contract: contract, config: cfg) != nil }
                let real: Int
                if opens([]) { real = 0 }
                else if everyCard.contains(where: { opens([$0]) }) { real = 1 }
                else {
                    var two = false
                    search: for i in 0..<52 { for j in i..<52 where opens([everyCard[i], Card(id: 2_000 + j, suit: everyCard[j].suit, rank: everyCard[j].rank)]) { two = true; break search } }
                    real = two ? 2 : 3
                }
                XCTAssertEqual(min(claimed, 3), real, "\(contract.name): \(hand.map { $0.label })")
            }
        }
    }

    func testBestGroupsUsesTheMostCards() {
        // 5-6-7-8 of clubs and three eights: the eight of clubs can be in only one of them. Seven cards fit in all.
        let hand = [card(1, .clubs, 5), card(2, .clubs, 6), card(3, .clubs, 7), card(4, .clubs, 8), card(5, .hearts, 8), card(6, .spades, 8), card(7, .diamonds, 8), card(8, .hearts, 2)]
        let groups = Solver.bestGroups(naturals: hand, jokers: [], config: cfg)
        XCTAssertEqual(groups.reduce(0) { $0 + $1.count }, 7)
        XCTAssertEqual(Set(groups.flatMap { $0.map { $0.id } }).count, 7, "no card is used twice")
        for g in groups { XCTAssertNotNil(Meld.make(from: g, allowJokers: true, config: cfg)) }
        XCTAssertTrue(Solver.bestGroups(naturals: [card(1, .clubs, 5), card(2, .hearts, 9)], jokers: [], config: cfg).isEmpty)
        // Queen, king, ace is a run; king, ace, two is not.
        XCTAssertEqual(Solver.bestGroups(naturals: [card(1, .clubs, 12), card(2, .clubs, 13), card(3, .clubs, 1)], jokers: [], config: cfg).count, 1)
        XCTAssertTrue(Solver.bestGroups(naturals: [card(1, .clubs, 13), card(2, .clubs, 1), card(3, .clubs, 2)], jokers: [], config: cfg).isEmpty)
    }

    // MARK: Out-of-turn card: only asked when it helps

    func testTheOutOfTurnCardIsOfferedOnlyWhenItHelps() throws {
        var asked = 0, chances = 0, hands = 0
        for g in 0..<12 {
            let players = (0..<4).map { PlayerState(id: $0, name: "P\($0)", isBot: $0 > 0, botLevel: .normal) }
            var short = cfg
            short.handsToPlay = 2
            var s = GameState(players: players, config: short, seed: UInt64(500 + g))
            while s.phase != .gameOver {
                if s.phase == .handOver { hands += 1; try s.apply(.nextHand, by: 0); continue }
                if s.claimEligibleSeats().contains(0) {
                    chances += 1
                    if Advisor.claimWouldHelp(state: s, seat: 0) { asked += 1 }
                } else {
                    XCTAssertFalse(Advisor.claimWouldHelp(state: s, seat: 0), "never offered when it may not be taken")
                }
                try s.apply(Bot.nextAction(state: s, seat: s.current), by: s.current)
            }
        }
        let perHand = Double(asked) / Double(hands)
        XCTAssertGreaterThan(perHand, 0.5, "the offer still exists")
        XCTAssertLessThan(perHand, 5, "but it does not interrupt all the time")
        XCTAssertLessThan(Double(asked) / Double(chances), 0.25)
    }

    // MARK: Computers

    func testTheSameSituationAlwaysGivesTheSameMove() throws {
        for level in BotLevel.allCases {
            let players = (0..<4).map { PlayerState(id: $0, name: "B\($0)", isBot: true, botLevel: level) }
            var s = GameState(players: players, config: cfg, seed: 77)
            for _ in 0..<60 where s.phase == .draw || s.phase == .play {
                let a = Bot.nextAction(state: s, seat: s.current)
                XCTAssertEqual(a, Bot.nextAction(state: s, seat: s.current))
                try s.apply(a, by: s.current)
            }
        }
    }

    func testStrongerComputersAreHarderToBeat() throws {
        /// Hands an ordinary player wins against three computers of this level (fixed deals, so always the same number).
        func wins(against level: BotLevel) throws -> Int {
            var won = 0
            for g in 0..<30 {
                var players = [PlayerState(id: 0, name: "P", isBot: false, botLevel: .normal)]
                players += (1..<4).map { PlayerState(id: $0, name: "B\($0)", isBot: true, botLevel: level) }
                var s = GameState(players: players, config: cfg, seed: UInt64(g * 37 + 5))
                while s.phase == .draw || s.phase == .play {
                    for seat in s.claimEligibleSeats() where Bot.wantsClaim(state: s, seat: seat) { try s.apply(.claim, by: seat); break }
                    try s.apply(Bot.nextAction(state: s, seat: s.current), by: s.current)
                }
                if s.lastResult?.winnerSeat == 0 { won += 1 }
            }
            return won
        }
        let easy = try wins(against: .easy), hard = try wins(against: .hard)
        XCTAssertGreaterThan(easy, hard + 3, "easy \(easy), hard \(hard) of 30")
        XCTAssertGreaterThan(hard, 0, "even the strongest computers can be beaten")
    }

    // MARK: Short games and "one more hand"

    func testAShortGameKeepsTheFirstAndTheLastHand() {
        for set in RuleSets.all {
            for n in 1...set.hands.count {
                var c = cfg
                c.ruleSetId = set.id
                c.handsToPlay = n
                let picked = RuleSets.schedule(c)
                XCTAssertEqual(picked.count, n)
                XCTAssertEqual(picked.map { $0.id }, picked.map { $0.id }.sorted(), "in list order")
                XCTAssertEqual(Set(picked.map { $0.id }).count, n, "no hand twice")
                XCTAssertEqual(picked.first?.id, set.hands.first?.id)
                if n > 1 { XCTAssertEqual(picked.last?.id, set.hands.last?.id) }
            }
            var all = cfg
            all.ruleSetId = set.id
            XCTAssertEqual(RuleSets.schedule(all).count, set.hands.count)
            all.handsToPlay = 99
            XCTAssertEqual(RuleSets.schedule(all).count, set.hands.count)
        }
        var four = cfg
        four.handsToPlay = 4
        XCTAssertEqual(RuleSets.schedule(four).map { $0.id }, [1, 6, 11, 16])
    }

    func testOneMoreHandContinuesWithTheScores() throws {
        var short = cfg
        short.handsToPlay = 2
        let players = (0..<4).map { PlayerState(id: $0, name: "B\($0)", isBot: true, botLevel: .normal) }
        var s = GameState(players: players, config: short, seed: 4)
        XCTAssertFalse(s.addExtraHand(), "only after the last hand")
        while s.phase != .gameOver {
            if s.phase == .handOver { try s.apply(.nextHand, by: 0) } else { try s.apply(Bot.nextAction(state: s, seat: s.current), by: s.current) }
        }
        let scores = s.players.map { $0.totalScore }
        XCTAssertTrue(s.addExtraHand())
        XCTAssertEqual(s.phase, .draw)
        XCTAssertEqual(s.handCount, 3)
        XCTAssertEqual(s.handIndex, 2)
        XCTAssertEqual(s.contracts.map { $0.id }, [1, 16, 2], "the next hand of the list that was not played yet")
        XCTAssertEqual(s.players.map { $0.totalScore }, scores)
        XCTAssertEqual(s.players.map { $0.hand.count }, [13, 13, 13, 13])
        while s.phase != .gameOver {
            if s.phase == .handOver { try s.apply(.nextHand, by: 0) } else { try s.apply(Bot.nextAction(state: s, seat: s.current), by: s.current) }
        }
        XCTAssertEqual(s.players[0].handScores.count, 3)
    }

    // MARK: What the others just did

    func testMovesTellOnlyWhatEverybodyCanSee() throws {
        let players = (0..<4).map { PlayerState(id: $0, name: "B\($0)", isBot: true, botLevel: .normal) }
        var s = GameState(players: players, config: cfg, seed: 12)
        XCTAssertEqual(s.moves, [])
        var kinds = Set<Move.Kind>(), last = 0
        while s.phase == .draw || s.phase == .play {
            let seat = s.current, top = s.discard.last
            let action = Bot.nextAction(state: s, seat: seat)
            try s.apply(action, by: seat)
            guard let m = s.moves?.last, s.phase == .draw || s.phase == .play else { break }
            XCTAssertEqual(m.seat, seat)
            XCTAssertEqual(m.seq, last + 1, "every action leaves exactly one move")
            last = m.seq
            kinds.insert(m.kind)
            XCTAssertLessThanOrEqual(s.moves!.count, GameState.movesKept)
            switch m.kind {
            case .drawDeck: XCTAssertNil(m.card, "nobody sees which card came from the closed deck")
            case .drawDiscard: XCTAssertEqual(m.card, top)
            case .discard: XCTAssertEqual(m.card, s.discard.last)
            case .open, .newGroup: XCTAssertNil(m.card); XCTAssertGreaterThanOrEqual(m.count ?? 0, 3)
            default: XCTAssertNotNil(m.card)
            }
            XCTAssertEqual(s.lastMove(of: seat), m)
        }
        XCTAssertTrue(kinds.isSuperset(of: [.drawDeck, .discard, .open]))
        try s.apply(.nextHand, by: 0)
        XCTAssertEqual(s.moves, [], "a new hand starts with a clean slate")
    }

    /// Also when it is empty: then the thrown cards are the next deck, twice in a hand. With nothing left the hand ends.
    func testTheDeckSaysHowManyCardsThereAreToDraw() throws {
        let players = (0..<4).map { PlayerState(id: $0, name: "B\($0)", isBot: true) }
        var s = GameState(players: players, config: cfg, seed: 5)
        var refilled = 0
        while s.phase == .draw {
            let left = s.cardsToDraw
            if s.deck.isEmpty && left > 0 { refilled += 1 }
            try s.apply(.drawDeck, by: s.current)
            if left == 0 { XCTAssertEqual(s.phase, .handOver); break }
            XCTAssertEqual(s.deck.count, left - 1)
            try s.apply(.discard(card: s.players[s.current].hand[0].id), by: s.current)
        }
        XCTAssertEqual(refilled, 2)
        XCTAssertNotNil(s.lastResult?.winnerSeat, "the smallest hand wins")
    }

    func testThePileSaysWhoThrewItsTopCard() throws {
        var taken = 0
        for seed in 1...30 as ClosedRange<UInt64> {
            let players = (0..<4).map { PlayerState(id: $0, name: "B\($0)", isBot: true, botLevel: .normal) }
            var s = GameState(players: players, config: cfg, seed: seed)
            var threw: [Int: Int] = [:]                              // card -> seat
            XCTAssertNil(s.topThrownBy, "the first card comes from the deck")
            while s.phase == .draw || s.phase == .play {
                let seat = s.current, before = s.discard.count
                try s.apply(Bot.nextAction(state: s, seat: seat), by: seat)
                if s.discard.count > before, let card = s.discard.last { threw[card.id] = seat }
                if s.discard.count < before { taken += 1 }
                XCTAssertEqual(s.topThrownBy, s.discard.last.flatMap { threw[$0.id] })
            }
        }
        XCTAssertGreaterThan(taken, 50)
    }

    // MARK: Old saves, other versions of the app

    func testOlderSavesAndRoomsStillLoad() throws {
        let old = #"{"ruleSetId":"klasik-13","handOrder":"random","decks":2,"jokers":2,"cardsPerPlayer":13,"somethingNew":1}"#
        let c = try JSONDecoder().decode(RuleConfig.self, from: Data(old.utf8))
        XCTAssertEqual(c.ruleSetId, "klasik-13")
        XCTAssertEqual(c.handOrder, .random)
        XCTAssertEqual(c.notOpenedPenalty, 100)
        XCTAssertTrue(c.newGroupsAfterOpening)
        XCTAssertNil(c.handsToPlay)
        var full = RuleConfig()
        full.handsToPlay = 8
        full.newGroupsAfterOpening = false
        XCTAssertEqual(try JSONDecoder().decode(RuleConfig.self, from: JSONEncoder().encode(full)), full)

        // A game saved before moves existed.
        let players = (0..<4).map { PlayerState(id: $0, name: "P\($0)", isBot: $0 > 0) }
        let state = GameState(players: players, config: cfg, seed: 1)
        var json = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder().encode(state)) as? [String: Any])
        json.removeValue(forKey: "moves")
        var back = try JSONDecoder().decode(GameState.self, from: JSONSerialization.data(withJSONObject: json))
        XCTAssertNil(back.moves)
        try back.apply(.drawDeck, by: back.current)
        XCTAssertEqual(back.moves?.count, 1)

        let action = Action.newGroup(cards: [3, 1, 2])
        XCTAssertEqual(try JSONDecoder().decode(Action.self, from: JSONEncoder().encode(action)), action)
    }
}
