import XCTest
@testable import AmerikanoCore

/// Who gets the thrown card, and who is asked: the player in turn first, then the others in turn order.
final class ClaimDeskTests: XCTestCase {
    private func card(_ id: Int, _ s: Suit?, _ r: Int) -> Card { Card(id: id, suit: s, rank: r) }

    /// Contract 1 (one set of three and one run of three). The nine of clubs has just been thrown by seat `from`.
    /// `needing` seats hold two nines and a run, so the card would let them open; the others have nothing to do with it.
    private func table(people: Set<Int>, needing: Set<Int>, from: Int, seats: Int = 4) -> GameState {
        let players = (0..<seats).map { PlayerState(id: $0, name: "P\($0)", uid: people.contains($0) ? "u\($0)" : nil, isBot: !people.contains($0), botLevel: .hard) }
        let hands = (0..<seats).map { seat -> [Card] in
            let b = 100 * (seat + 1)
            if needing.contains(seat) {
                return [card(b, .spades, 9), card(b + 1, .hearts, 9), card(b + 2, .hearts, 3), card(b + 3, .hearts, 4), card(b + 4, .hearts, 5), card(b + 5, .spades, 13)]
            }
            return [card(b, .spades, 2), card(b + 1, .diamonds, 6), card(b + 2, .hearts, 12), card(b + 3, .spades, 5), card(b + 4, .diamonds, 11), card(b + 5, .hearts, 1)]
        }
        var s = GameState.scripted(players: players, config: RuleConfig(), hands: hands,
                                   deck: [card(900, .hearts, 2), card(901, .spades, 8), card(902, .diamonds, 3)], discard: [card(910, .clubs, 9)], contractIndex: 0)
        for i in s.players.indices { s.players[i].turnsTaken = 2 }
        s.lastDiscardBy = from
        s.discardFresh = true
        s.current = (from + 1) % seats
        s.moves = [Move(seq: 1, seat: from, kind: .discard, card: card(910, .clubs, 9))]
        return s
    }

    private func desk(_ s: GameState, _ change: (inout ClaimDesk) -> Void = { _ in }) -> ClaimDesk {
        var d = ClaimDesk()
        d.sync(s)
        change(&d)
        return d
    }

    // MARK: Against the computer

    func testAPersonIsAskedOnlyWhenTheCardHelps() {
        // Seat 1 threw, computer 2 is in turn.
        XCTAssertEqual(desk(table(people: [0], needing: [0], from: 1)).step(table(people: [0], needing: [0], from: 1)), .ask([0]))
        XCTAssertEqual(desk(table(people: [0], needing: [], from: 1)).step(table(people: [0], needing: [], from: 1)), .nothing)
    }

    func testSheMayAskForAnyCard() {
        let s = table(people: [0], needing: [], from: 1)
        XCTAssertEqual(desk(s) { $0.ask(0) }.step(s), .ask([0]))
        XCTAssertEqual(desk(s) { $0.ask(0); $0.decline(0) }.step(s), .nothing)
    }

    func testYesTakesTheCardAndNoLetsTheGameGoOn() throws {
        var s = table(people: [0], needing: [0], from: 1)
        XCTAssertEqual(desk(s) { $0.want(0) }.step(s), .give(0))
        XCTAssertEqual(desk(s) { $0.decline(0) }.step(s), .nothing)
        try s.apply(.claim, by: 0)
        XCTAssertEqual(desk(s).step(s), .nothing, "the card is gone")
        XCTAssertNil(ClaimDesk.throwID(s))
    }

    /// The bug this type was written for: a computer used to take the card before the person in turn could decide.
    func testAComputerNeverTakesTheCardFromThePersonInTurn() {
        let s = table(people: [0], needing: [0, 2], from: 3)       // seat 0 is in turn, computer 2 wants the card too
        XCTAssertEqual(desk(s).step(s), .nothing)
        XCTAssertEqual(desk(s).step(s, timeIsUp: true), .nothing, "not even after a while")
        XCTAssertEqual(desk(s).step(s, inTurnPassed: true), .give(2), "once she draws from the deck the card is free")
    }

    func testAComputerInTurnTakesItFirst() {
        let s = table(people: [0], needing: [0, 2], from: 1)       // computer 2 is in turn and needs the card itself
        XCTAssertEqual(desk(s).step(s), .nothing, "nobody is asked for a card that is about to be taken")
        XCTAssertEqual(Bot.nextAction(state: s, seat: 2), .drawDiscard)
    }

    func testAPersonComesBeforeTheComputers() {
        let s = table(people: [0], needing: [0, 3], from: 1)       // computer 2 is in turn and does not need it; 3 does
        XCTAssertEqual(desk(s).step(s), .ask([0]))
        XCTAssertEqual(desk(s) { $0.decline(0) }.step(s), .give(3))
    }

    // MARK: With other people

    func testThePersonInTurnHasTheFirstRight() {
        let s = table(people: [0, 1, 2], needing: [2], from: 0)    // 1 is in turn, 2 would like the card
        XCTAssertEqual(desk(s).step(s), .ask([2]))
        let yes = desk(s) { $0.want(2) }
        XCTAssertEqual(yes.step(s), .nothing, "2 has to wait for 1's decision")
        XCTAssertEqual(yes.step(s, inTurnPassed: true), .give(2))
        XCTAssertEqual(yes.step(s, timeIsUp: true), .give(2), "but not for ever")
        XCTAssertEqual(desk(s).step(s, timeIsUp: true), .nothing, "no answer means no")
        XCTAssertEqual(desk(s).step(s, inTurnPassed: true), .ask([2]), "1's draw waits until 2 has answered")
        XCTAssertEqual(desk(s) { $0.decline(2) }.step(s, inTurnPassed: true), .nothing)
    }

    func testTurnOrderDecidesBetweenTwoPeople() {
        let s = table(people: [0, 2, 3], needing: [0, 3], from: 0, seats: 5)   // computer 1 in turn; 3 comes first; 0 threw it
        XCTAssertEqual(desk(s).step(s), .ask([3]), "who threw the card cannot take it back")
        let t = table(people: [0, 2, 3], needing: [2, 3], from: 0, seats: 5)
        XCTAssertEqual(desk(t).step(t), .ask([2, 3]))
        XCTAssertEqual(desk(t) { $0.want(3) }.step(t), .ask([2]), "2 comes before 3 and has not answered")
        XCTAssertEqual(desk(t) { $0.want(3); $0.want(2) }.step(t), .give(2))
        XCTAssertEqual(desk(t) { $0.want(3); $0.decline(2) }.step(t), .give(3))
        XCTAssertEqual(desk(t) { $0.want(3) }.step(t, timeIsUp: true), .give(3))
    }

    func testSomebodyWhoIsAwayIsNotAsked() {
        var s = table(people: [0, 2], needing: [0], from: 1)
        s.setAway(0, true)
        XCTAssertEqual(desk(s).step(s), .nothing)
    }

    /// What travels to the other phones: whether they are asked, never who else is, and never the seed of the deal.
    func testOnlyTheAskedPersonLearnsAboutTheQuestion() throws {
        var s = table(people: [0, 2, 3], needing: [2, 3], from: 0, seats: 5)
        s.seed = 42
        s.asking = [2, 3]
        XCTAssertEqual(s.redacted(for: 2).asking, [2])
        XCTAssertNil(s.redacted(for: 0).asking)
        XCTAssertNil(s.redacted(for: 2).seed)
        XCTAssertEqual(ClaimDesk.throwID(s.redacted(for: 2)), ClaimDesk.throwID(s), "both phones talk about the same card")
        try s.apply(.claim, by: 2)
        XCTAssertNil(s.asking, "the question ends with the card")
    }

    // MARK: Bookkeeping

    func testAnswersBelongToOneCard() throws {
        var s = table(people: [0], needing: [0], from: 1)
        var d = desk(s) { $0.decline(0) }
        try s.apply(.drawDeck, by: 2)
        d.sync(s)
        XCTAssertEqual(d, desk(s), "forgotten as soon as the card can no longer be taken")
        s.players[2].hand = [card(920, .diamonds, 9), card(921, .spades, 1)]
        try s.apply(.discard(card: 920), by: 2)
        d.sync(s)
        XCTAssertEqual(d.step(s), .ask([0]), "another nine: she is asked again")
    }

    func testNobodyIsAskedWithoutClaimsLeft() {
        var s = table(people: [0], needing: [0], from: 1)
        s.players[0].claimsUsed = s.config.outOfTurnPickLimit
        XCTAssertEqual(desk(s).step(s), .nothing)
    }

    /// Whole games through the desk: always a legal move, never stuck, and she is asked about twice a hand.
    func testWholeGamesThroughTheDesk() throws {
        var asked = 0, hands = 0, stolen = 0
        for g in 0..<8 {
            var config = RuleConfig()
            config.handsToPlay = 2
            let players = (0..<4).map { PlayerState(id: $0, name: "P\($0)", isBot: $0 > 0, botLevel: .normal) }
            var s = GameState(players: players, config: config, seed: UInt64(g + 1))
            var d = ClaimDesk()
            var steps = 0
            while s.phase != .gameOver {
                steps += 1
                XCTAssertLessThan(steps, 5_000)
                if s.phase == .handOver { hands += 1; try s.apply(.nextHand, by: 0); continue }
                d.sync(s)
                let action = Bot.nextAction(state: s, seat: s.current)
                switch d.step(s, inTurnPassed: s.current == 0 && action == .drawDeck) {
                case .ask(let who): XCTAssertEqual(who, [0]); asked += 1; if asked % 2 == 0 { d.want(0) } else { d.decline(0) }
                case .give(let seat): if s.current == 0 && action == .drawDiscard { stolen += 1 }; try s.apply(.claim, by: seat)
                case .nothing: try s.apply(action, by: s.current)
                }
            }
        }
        XCTAssertEqual(stolen, 0)
        XCTAssertGreaterThan(asked, hands / 2)
        XCTAssertLessThan(asked, hands * 5)
    }
}
