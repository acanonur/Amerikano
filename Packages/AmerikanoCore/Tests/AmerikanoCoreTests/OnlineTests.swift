import XCTest
@testable import AmerikanoCore

final class OnlineTests: XCTestCase {
    private func table(humans: Int, total: Int = 4, seed: UInt64 = 7) -> GameState {
        let players = (0..<total).map { i in
            PlayerState(id: i, name: "P\(i)", uid: i < humans ? "uid\(i)" : nil, isBot: i >= humans)
        }
        return GameState(players: players, config: RuleConfig(), seed: seed)
    }

    // MARK: Lobby policy

    func testBotOptionsKeepTheTableBetweenThreeAndFive() {
        XCTAssertEqual(LobbyPolicy.botOptions(humans: 1), [2, 3, 4])
        XCTAssertEqual(LobbyPolicy.botOptions(humans: 2), [1, 2, 3])
        XCTAssertEqual(LobbyPolicy.botOptions(humans: 3), [0, 1, 2])
        XCTAssertEqual(LobbyPolicy.botOptions(humans: 4), [0, 1])
        XCTAssertEqual(LobbyPolicy.botOptions(humans: 5), [0])
        XCTAssertEqual(LobbyPolicy.botOptions(humans: 0), [])
        XCTAssertEqual(LobbyPolicy.botOptions(humans: 6), [])
    }

    func testTableSizeIsClamped() {
        XCTAssertEqual(LobbyPolicy.tableSize(humans: 2, bots: 2), 4)
        XCTAssertEqual(LobbyPolicy.tableSize(humans: 2, bots: 3), 5)
        XCTAssertEqual(LobbyPolicy.tableSize(humans: 1, bots: 0), 3)
        XCTAssertEqual(LobbyPolicy.tableSize(humans: 4, bots: 4), 5)
        XCTAssertEqual(LobbyPolicy.tableSize(humans: 2, bots: -3), 3)
    }

    func testBotsNeededFillTheTable() {
        XCTAssertEqual(LobbyPolicy.botsNeeded(humans: 1, tableSize: 4), 3)
        XCTAssertEqual(LobbyPolicy.botsNeeded(humans: 2, tableSize: 4), 2)
        XCTAssertEqual(LobbyPolicy.botsNeeded(humans: 4, tableSize: 4), 0)
        XCTAssertEqual(LobbyPolicy.botsNeeded(humans: 5, tableSize: 4), 0)
        // A table never starts with fewer than three players.
        XCTAssertEqual(LobbyPolicy.botsNeeded(humans: 1, tableSize: 2), 2)
        XCTAssertEqual(LobbyPolicy.botsNeeded(humans: 2, tableSize: 2), 1)
    }

    func testRandomTableStartsWhenFullOrWhenTheWaitIsOver() {
        let now = Date(timeIntervalSince1970: 1_000)
        let later = now.addingTimeInterval(15)
        XCTAssertFalse(LobbyPolicy.shouldStart(now: now, startsAt: later, humans: 1, tableSize: 4))
        XCTAssertFalse(LobbyPolicy.shouldStart(now: now, startsAt: later, humans: 3, tableSize: 4))
        XCTAssertTrue(LobbyPolicy.shouldStart(now: now, startsAt: later, humans: 4, tableSize: 4), "full of people: no reason to wait")
        XCTAssertTrue(LobbyPolicy.shouldStart(now: later, startsAt: later, humans: 1, tableSize: 4))
        XCTAssertTrue(LobbyPolicy.shouldStart(now: later.addingTimeInterval(1), startsAt: later, humans: 2, tableSize: 4))
    }

    func testJoiningNeverShortensTheWaitAndNeverRushesTheNewcomer() {
        let opened = Date(timeIntervalSince1970: 5_000)
        let start = LobbyPolicy.quickStartDate(opened: opened)
        XCTAssertEqual(start.timeIntervalSince(opened), LobbyPolicy.quickWait)
        // Joined early: the table still starts when it was going to.
        XCTAssertEqual(LobbyPolicy.startDate(afterJoinAt: opened.addingTimeInterval(2), current: start), start)
        // Joined at the last moment: the newcomer still gets the short extra wait.
        let late = opened.addingTimeInterval(LobbyPolicy.quickWait - 1)
        XCTAssertEqual(LobbyPolicy.startDate(afterJoinAt: late, current: start),
                       late.addingTimeInterval(LobbyPolicy.quickWaitAfterJoin))
    }

    func testTheCodeIsFoundInWhatWasTypedOrPasted() {
        for typed in ["PANA7", "pana7", " PANA7\n", "PANA 7", "pa-na/7", "Kod: PANA7", "Bir El Daha’da masama katıl! Kod: PANA7",
                      "[27.12.2026 14:05] Anna: Join my table in Bir El Daha! Code: PANA7 \n", "Kod: PANA7 https://example.com/PANA hadi gel"] {
            XCTAssertEqual(LobbyPolicy.tableCode(from: typed), "PANA7", typed)
        }
        XCTAssertEqual(LobbyPolicy.tableCode(from: "Pan"), "PAN", "not finished yet")
        XCTAssertEqual(LobbyPolicy.tableCode(from: "PANA77"), "PANA77", "a letter too many stays in sight")
        XCTAssertEqual(LobbyPolicy.tableCode(from: "PANA7777X"), "PANA7777", "but the field has an end")
        XCTAssertEqual(LobbyPolicy.tableCode(from: " / "), "")
    }

    func testBotNamesAreUniqueAndNeverTakenByPeople() {
        let names = LobbyPolicy.botNames(count: 3, avoiding: ["Ayşe", "Mehmet"], pool: LobbyPolicy.botNamePool)
        XCTAssertEqual(names.count, 3)
        XCTAssertEqual(Set(names).count, 3)
        XCTAssertFalse(names.contains("Ayşe"))
        XCTAssertFalse(names.contains("Mehmet"))
        XCTAssertEqual(names, ["Zeynep", "Kemal", "Elif"])
        // More computers than names in the pool: numbered, still unique.
        let many = LobbyPolicy.botNames(count: 12, avoiding: [], pool: ["A", "B"])
        XCTAssertEqual(many.count, 12)
        XCTAssertEqual(Set(many).count, 12)
        XCTAssertEqual(LobbyPolicy.botNames(count: 0, avoiding: []), [])
        // The default pool is shuffled but still valid.
        XCTAssertEqual(Set(LobbyPolicy.botNames(count: 4, avoiding: ["Elif"])).count, 4)
    }

    func testTurnLimitsAreShorterAtRandomTablesAndAfterAMiss() {
        XCTAssertEqual(LobbyPolicy.turnLimit(quick: false), 180)
        XCTAssertEqual(LobbyPolicy.turnLimit(quick: true), 90)
        XCTAssertEqual(LobbyPolicy.turnLimit(quick: true, missedTurns: 0), 90)
        XCTAssertEqual(LobbyPolicy.turnLimit(quick: true, missedTurns: 1), LobbyPolicy.turnLimitAfterMiss)
        XCTAssertEqual(LobbyPolicy.turnLimit(quick: false, missedTurns: 1), LobbyPolicy.turnLimitAfterMiss)
    }

    /// Whoever does something in their turn gets more time without asking, twice. Whoever does nothing is reminded.
    func testNobodyWhoIsBusyIsHurried() {
        var watch = TurnWatch()
        func step(_ now: Double, _ deadline: Double, turn: String = "0-1-1", drawing: Bool = false) -> TurnWatch.Step {
            watch.step(turn: turn, deadline: deadline, full: 90, drawing: drawing, now: now)
        }
        XCTAssertEqual(step(1000, 1090, drawing: true), .wait(70))
        XCTAssertEqual(step(1010, 1090), .wait(50), "she has drawn a card")
        watch.touched(at: 1045)
        XCTAssertEqual(step(1060, 1090), .ask)
        XCTAssertEqual(step(1061, 1090), .wait(7), "the answer is on its way: do not ask again, and do not frighten her")
        XCTAssertEqual(step(1062, 1150), .wait(58))
        XCTAssertEqual(step(1120, 1150), .remind(seconds: 30, wait: 10), "she has done nothing for a while")
        XCTAssertTrue(watch.canAsk)
        watch.touched(at: 1125)
        XCTAssertEqual(step(1125, 1150), .ask, "any touch is an answer to the reminder")
        watch.touched(at: 1185)
        XCTAssertEqual(step(1190, 1210), .remind(seconds: 20, wait: 10), "the others have waited long enough")
        XCTAssertFalse(watch.canAsk)
        XCTAssertEqual(step(1200.5, 1210), .remind(seconds: 10, wait: 9.5))
        XCTAssertEqual(step(1211, 1210), .remind(seconds: 10, wait: 10))

        XCTAssertEqual(step(1300, 1330, turn: "0-1-2", drawing: true), .wait(10), "a short turn: first she reads that it is her turn")
        XCTAssertTrue(watch.canAsk, "another turn, another chance")
        XCTAssertEqual(step(1310, 1330, turn: "0-1-2", drawing: true), .remind(seconds: 20, wait: 10), "what she did in the turn before does not count")
        watch.touched(at: 1311, reading: true)
        XCTAssertEqual(step(1360, 1390, turn: "0-1-2"), .ask, "she is looking at the tray")
    }

    /// Clocks that somebody has set by hand are often an hour wrong.
    func testAWrongClockDoesNotFrightenAnybody() {
        for hours in [-1.0, 1, 24] {
            var watch = TurnWatch()
            let now = 5_000_000 + hours * 3_600
            XCTAssertEqual(watch.step(turn: "a", deadline: 5_000_090, full: 90, drawing: false, now: now), .wait(60))
            XCTAssertEqual(watch.step(turn: "a", deadline: 5_000_090, full: 90, drawing: false, now: now + 65), .remind(seconds: 30, wait: 5))
        }
    }

    func testTheTimeForATurnEndsWithTheTurn() throws {
        var state = table(humans: 4, seed: 5)
        let first = state.turnName
        state.turnDeadline = Date()
        try state.apply(.drawDeck, by: state.current)
        XCTAssertEqual(state.turnName, first, "drawing a card is not another turn")
        XCTAssertNotNil(state.turnDeadline)
        try state.apply(.discard(card: state.players[state.current].hand[0].id), by: state.current)
        XCTAssertNotEqual(state.turnName, first)
        XCTAssertNil(state.turnDeadline, "the next one has a time of their own")
    }

    // MARK: Away tracking

    func testSecondMissedTurnPutsTheSeatOnAutopilotAndActingResets() {
        var tracker = AwayTracker()
        XCTAssertEqual(tracker.missedTurns(2), 0)
        XCTAssertFalse(tracker.timedOut(2))
        XCTAssertEqual(tracker.missedTurns(2), 1)
        XCTAssertTrue(tracker.timedOut(2))
        // Other seats are not affected.
        XCTAssertEqual(tracker.missedTurns(1), 0)
        XCTAssertFalse(tracker.timedOut(1))
        tracker.acted(2)
        XCTAssertEqual(tracker.missedTurns(2), 0)
        XCTAssertFalse(tracker.timedOut(2), "one missed turn after coming back is not enough for autopilot")
    }

    // MARK: Table management in the state

    func testLeavingGivesTheSeatToAComputerAndTheGameGoesOn() throws {
        var state = table(humans: 3)
        state.replaceWithBot(seat: 1)
        XCTAssertTrue(state.players[1].isBot)
        XCTAssertNil(state.players[1].uid, "a person who left must not be able to move this seat any more")
        XCTAssertEqual(state.players[1].name, "P1")
        XCTAssertEqual(state.players[0].uid, "uid0")
        // Replacing a computer again changes nothing.
        let before = state.eventSeq
        state.replaceWithBot(seat: 1)
        XCTAssertEqual(state.eventSeq, before)
        // The computer can play out the whole game from here, whoever was sitting there.
        var steps = 0
        while state.phase != .gameOver && steps < 100_000 {
            steps += 1
            if state.phase == .handOver { try state.apply(.nextHand, by: 0); continue }
            let seat = state.current
            try state.apply(Bot.nextAction(state: state, seat: seat), by: seat)
        }
        XCTAssertEqual(state.phase, .gameOver)
    }

    func testAwayAndBackAreVisibleInTheStateAndOnlyForPeople() {
        var state = table(humans: 2)
        state.setAway(1, true)
        XCTAssertTrue(state.players[1].isAway)
        XCTAssertFalse(state.players[0].isAway)
        state.setAway(1, false)
        XCTAssertFalse(state.players[1].isAway)
        XCTAssertNil(state.players[1].away)
        // A computer cannot be away.
        state.setAway(3, true)
        XCTAssertFalse(state.players[3].isAway)
        // Out-of-range seats are ignored rather than crashing.
        state.setAway(9, true)
        state.replaceWithBot(seat: -1)
    }

    func testGamesSavedBeforeTheAwayFlagStillLoad() throws {
        var state = table(humans: 2)
        let old = try JSONEncoder().encode(state)
        let json = String(decoding: old, as: UTF8.self)
        XCTAssertFalse(json.contains("\"away\""), "the flag is not written until somebody is away, so old and new games read alike")
        XCTAssertNoThrow(try JSONDecoder().decode(GameState.self, from: old))

        state.setAway(1, true)
        let data = try JSONEncoder().encode(state)
        let back = try JSONDecoder().decode(GameState.self, from: data)
        XCTAssertTrue(back.players[1].isAway)
        // The hidden view other players get keeps the flag (they show "away" next to the name).
        XCTAssertTrue(state.redacted(for: 0).players[1].isAway)
    }

    func testTableActionsAreNotEngineMovesAndSurviveTheWire() throws {
        var state = table(humans: 2)
        XCTAssertThrowsError(try state.apply(.leaveTable, by: 0))
        XCTAssertThrowsError(try state.apply(.imBack, by: 0))
        XCTAssertThrowsError(try state.apply(.moreTime, by: 0))
        for action in [Action.leaveTable, .imBack, .moreTime, .drawDeck, .discard(card: 5)] {
            let data = try JSONEncoder().encode(action)
            XCTAssertEqual(try JSONDecoder().decode(Action.self, from: data), action)
        }
    }

    // MARK: What the host plays when time runs out

    func testTimeoutPlaysTheDrawThenOnlyADiscard() throws {
        var state = table(humans: 4, seed: 11)
        let seat = state.current
        XCTAssertEqual(Bot.timeoutAction(state: state, seat: seat), .drawDeck)
        // Not the seat's turn: nothing to play.
        XCTAssertNil(Bot.timeoutAction(state: state, seat: (seat + 1) % 4))

        try state.apply(.drawDeck, by: seat)
        XCTAssertEqual(state.phase, .play)
        guard case .discard(let id)? = Bot.timeoutAction(state: state, seat: seat) else {
            return XCTFail("after the draw the host may only discard")
        }
        XCTAssertTrue(state.players[seat].hand.contains { $0.id == id }, "it must discard a card the person really holds")
        try state.apply(.discard(card: id), by: seat)
        XCTAssertEqual(state.phase, .draw)
        XCTAssertNotEqual(state.current, seat, "the turn moved on, the table is not stuck")

        state.phase = .gameOver
        XCTAssertNil(Bot.timeoutAction(state: state, seat: state.current))
    }

    func testTimeoutNeverThrowsAwayAJokerWhenSomethingElseIsInTheHand() throws {
        var state = table(humans: 4, seed: 3)
        let seat = state.current
        try state.apply(.drawDeck, by: seat)
        // Give the seat a joker among ordinary cards.
        let joker = Card(id: 9_001, suit: nil, rank: 0)
        state.players[seat].hand.append(joker)
        guard case .discard(let id)? = Bot.timeoutAction(state: state, seat: seat) else { return XCTFail("expected a discard") }
        XCTAssertNotEqual(id, joker.id)
    }

    func testPlayTimeoutDrawsAndDiscardsThenTheTurnMovesOn() {
        var state = table(humans: 4, seed: 5)
        var tracker = AwayTracker()
        let seat = state.current
        let handBefore = state.players[seat].hand.count

        XCTAssertTrue(state.playTimeout(seat: seat, tracker: &tracker))
        XCTAssertNotEqual(state.current, seat, "the turn moved on")
        XCTAssertEqual(state.players[seat].hand.count, handBefore, "one card drawn, one thrown away")
        XCTAssertFalse(state.players[seat].isAway, "the first missed turn is only a missed turn")
        XCTAssertEqual(tracker.missedTurns(seat), 1)
        XCTAssertFalse(state.players[seat].opened, "the host never opens for somebody")
    }

    func testPlayTimeoutIgnoresSeatsThatAreNotUpOrNotPeople() {
        var state = table(humans: 3, seed: 9)
        var tracker = AwayTracker()
        // A person whose turn it is not.
        let waiting = state.players.indices.first { $0 != state.current && !state.players[$0].isBot }!
        let before = state.eventSeq
        XCTAssertFalse(state.playTimeout(seat: waiting, tracker: &tracker), "not that seat's turn")
        XCTAssertFalse(state.playTimeout(seat: 17, tracker: &tracker), "no such seat")
        XCTAssertEqual(state.eventSeq, before)
        XCTAssertEqual(tracker.missedTurns(waiting), 0, "a seat that was not up cannot have missed anything")

        // A computer's turn is never timed out.
        var botTurn = table(humans: 0, seed: 9)
        XCTAssertFalse(botTurn.playTimeout(seat: botTurn.current, tracker: &tracker))
    }

    /// Real names must never be hidden, however close they come to a rude word; tricks with letters must not help.
    func testRudeNamesAreFoundAndRealNamesAreNot() {
        for name in ["Ayşe", "Göktuğ", "Nigâr", "Nazife", "Nazire Hanım", "Amina", "Pınar Işık", "Şıkel", "Dick", "Ali Can", "Çiğdem", "Musiker", "",
                     "Hatice Teyze", "José", "Siker", "Pıçak", "Gotthard", "Kaltakkıran", "A. Q.", "Ömer 53"] {
            XCTAssertTrue(NameRules.isPolite(name), name)
        }
        for name in ["GÖT", "S1KTİR", "sıktır git", "Orospuçocuğu", "ｆｕｃｋ", "P\u{200D}iç", "AMK", "ali.aq", "h1tler"] {
            XCTAssertFalse(NameRules.isPolite(name), name)
        }
    }

    /// A Google account brings the full name along. Strangers get to see the first name only.
    func testStrangersSeeOnlyTheFirstName() {
        XCTAssertEqual(NameRules.firstName("Hatice Yılmaz"), "Hatice")
        XCTAssertEqual(NameRules.firstName("  Fatma Nur Kaya "), "Fatma")
        XCTAssertEqual(NameRules.firstName("Dr. Ayşe Yılmaz"), "Ayşe")
        XCTAssertEqual(NameRules.firstName("J. Smith"), "J.", "the family name stays private")
        XCTAssertEqual(NameRules.firstName(""), "", "then the app writes \"Player\"")
    }

    /// A table where one person never answers: every turn of theirs is played by the timeout rule, and the game
    /// still reaches its end (it must not stall).
    func testAFullGameWithAnAbsentPersonFinishes() throws {
        var state = table(humans: 4, seed: 21)
        var tracker = AwayTracker()
        let absent = 2
        var steps = 0
        var wentAwayAt: Int?
        while state.phase != .gameOver && steps < 200_000 {
            steps += 1
            if state.phase == .handOver { try state.apply(.nextHand, by: 0); continue }
            let seat = state.current
            if seat == absent && !state.players[seat].isAway {
                XCTAssertTrue(state.playTimeout(seat: seat, tracker: &tracker))
                if state.players[seat].isAway && wentAwayAt == nil { wentAwayAt = tracker.missedTurns(seat) }
                continue
            }
            // Everybody else plays normally; an away person's seat is played by the computer.
            try state.apply(Bot.nextAction(state: state, seat: seat), by: seat)
        }
        XCTAssertEqual(state.phase, .gameOver, "an absent person must not stall the table")
        XCTAssertTrue(state.players[absent].isAway)
        XCTAssertEqual(wentAwayAt, AwayTracker.autopilotAfter, "autopilot starts with the second missed turn in a row")
    }
}
