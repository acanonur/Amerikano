import XCTest
@testable import AmerikanoCore

final class TrayTests: XCTestCase {
    private func c(_ id: Int, _ s: Suit?, _ r: Int) -> Card { Card(id: id, suit: s, rank: r) }
    private let people = (0..<3).map { PlayerState(id: $0, name: "P\($0)", isBot: false) }

    /// Seat 0 holds `hand`; the contract is hand `index` of the rule set.
    private func table(_ hand: [Card], ruleSet: String = "kolay-set-16", index: Int = 0) -> GameState {
        var config = RuleConfig(); config.ruleSetId = ruleSet
        return GameState.scripted(players: people, config: config, hands: [hand, [], []], deck: [], discard: [], contractIndex: index)
    }

    func testEveryCardGoesWhereItFits() {
        // A set of three and a run of three, tapped all mixed up.
        let hand = [c(1, .spades, 11), c(2, .hearts, 6), c(3, .hearts, 11), c(4, .hearts, 8), c(5, .clubs, 11), c(6, .hearts, 7), c(7, .diamonds, 2)]
        let rules = TrayRules(state: table(hand), opened: false)
        var tray = rules.emptyTray
        XCTAssertEqual(tray.plates.count, 2)
        for id in [1, 2, 3, 4, 5] { tray.tap(id, hand: hand, rules: rules) }
        XCTAssertEqual(tray.plates, [[1, 3, 5], [2, 4]])
        var check = rules.check(tray, hand: hand)
        XCTAssertEqual(check.plates, [.complete(kind: .set, size: 3), .unfinished])
        XCTAssertEqual(check.missing.map { $0.kind }, [.run])
        XCTAssertFalse(check.ready)
        tray.tap(6, hand: hand, rules: rules)
        check = rules.check(tray, hand: hand)
        XCTAssertEqual(tray.plates[1], [2, 6, 4], "a run is shown in order")
        XCTAssertTrue(check.ready)
        XCTAssertEqual(check.left, [7])
    }

    func testAGroupThatIsFineIsNeverSpoiled() {
        let hand = [c(1, .spades, 11), c(2, .hearts, 11), c(3, .clubs, 11), c(4, .diamonds, 11), c(5, .hearts, 3)]
        let rules = TrayRules(state: table(hand), opened: false)
        var tray = rules.emptyTray
        for id in [1, 2, 3, 4, 5] { tray.tap(id, hand: hand, rules: rules) }
        // The contract asks for exactly three: the fourth jack starts something new, and so does a card that fits nothing.
        XCTAssertEqual(tray.plates, [[1, 2, 3], [4], [5]])
        tray.tap(4, hand: hand, rules: rules)
        XCTAssertEqual(tray.plates, [[1, 2, 3], [], [5]], "a second tap takes the card off again")
    }

    func testFourCardRunsMayBeTappedInAnyOrder() {
        // "Kolay Set" has a run of four somewhere; the ace may be above the king.
        let index = RuleSets.find("kolay-set-16").hands.firstIndex { $0.expanded.contains { $0.kind == .run && $0.size == 4 } }!
        let hand = [c(1, .clubs, 1), c(2, .clubs, 11), c(3, .clubs, 13), c(4, .clubs, 12), c(5, .clubs, 5)]
        let rules = TrayRules(state: table(hand, index: index), opened: false)
        var tray = rules.emptyTray
        for id in [1, 2, 3] { tray.tap(id, hand: hand, rules: rules) }
        XCTAssertEqual(tray.plates[0], [2, 3, 1])
        XCTAssertEqual(rules.status([1, 2, 3], hand: hand), .unfinished)
        XCTAssertEqual(rules.status([1, 5], hand: hand), .impossible(setLike: false))
        tray.tap(4, hand: hand, rules: rules)
        XCTAssertEqual(rules.status(tray.plates[0], hand: hand), .complete(kind: .run, size: 4))
    }

    func testAfterTheOpeningAnyGroupOfThreeAndJokers() {
        let hand = [c(1, .spades, 4), c(2, nil, 0), c(3, .hearts, 4), c(4, .hearts, 5), c(5, .hearts, 9)]
        let rules = TrayRules(state: table(hand), opened: true)
        var tray = rules.emptyTray
        XCTAssertEqual(tray.plates.count, 1)
        for id in [1, 2] { tray.tap(id, hand: hand, rules: rules) }
        XCTAssertEqual(rules.check(tray, hand: hand).plates, [.unfinished])
        tray.tap(3, hand: hand, rules: rules)
        XCTAssertTrue(rules.check(tray, hand: hand).ready)
        tray.tap(4, hand: hand, rules: rules)
        XCTAssertEqual(tray.plates.count, 2)
        XCTAssertFalse(rules.check(tray, hand: hand).ready, "a card on its own is not a group")
        // Before the opening a joker fits nothing.
        XCTAssertEqual(TrayRules(state: table(hand), opened: false).status([1, 2], hand: hand), .impossible(setLike: true))
    }

    func testKeepsOnlyWhatIsStillInTheHand() {
        let hand = [c(1, .spades, 4), c(2, .hearts, 4)]
        var tray = Tray(groups: [[1, 2], [3]])
        tray.keepOnly(hand)
        XCTAssertEqual(tray.plates, [[1, 2], []])
        XCTAssertTrue(tray.hasEmptyPlate)
        tray.addPlate()
        XCTAssertEqual(tray.plates.count, 2, "an empty plate is used before a new one is added")
        XCTAssertEqual(tray.active, 1)
    }

    /// Whatever the coach finds can also be tapped together card by card (an opening in any order), and the engine then
    /// accepts it: over whole games with every rule set, so every kind of contract is in the test.
    func testWhateverCanBeOpenedCanBeTappedTogether() throws {
        var openings = 0, later = 0
        for (n, set) in RuleSets.all.enumerated() {
            var config = RuleConfig(); config.ruleSetId = set.id
            let players = (0..<4).map { PlayerState(id: $0, name: "B\($0)", isBot: true, botLevel: .hard) }
            var s = GameState(players: players, config: config, seed: UInt64(500 + n))
            var rng = SeededRNG(seed: UInt64(n))
            while s.phase != .gameOver {
                if s.phase == .handOver { try s.apply(.nextHand, by: 0); continue }
                let me = s.players[s.current]
                if s.phase == .play, let groups = me.opened ? Advisor.newGroupsNow(state: s, seat: me.id) : Advisor.canOpenNow(state: s, seat: me.id), !groups.isEmpty {
                    let rules = TrayRules(state: s, opened: me.opened)
                    var tray = rules.emptyTray
                    for (i, g) in groups.enumerated() {
                        if rules.mode == .opening {
                            for id in g.shuffled(using: &rng) { tray.tap(id, hand: me.hand, rules: rules) }
                        } else {
                            // Groups can have any size here: a new one is started by hand ("Yeni grup"), and a run grows
                            // from its neighbours (its two ends alone would count as two groups).
                            if i > 0 { tray.addPlate() }
                            for id in Bool.random(using: &rng) ? g : g.reversed() { tray.tap(id, hand: me.hand, rules: rules) }
                        }
                    }
                    let check = rules.check(tray, hand: me.hand)
                    XCTAssertTrue(check.ready, "\(set.id) \(s.contract.name): \(groups) became \(tray.plates) \(check.plates)")
                    var t = s
                    if me.opened { for g in tray.groups { XCTAssertNoThrow(try t.apply(.newGroup(cards: g), by: me.id)); later += 1 } }
                    else { XCTAssertNoThrow(try t.apply(.open(groups: tray.groups, discard: rules.mode == .goOut ? check.left.first : nil), by: me.id)); openings += 1 }
                }
                try s.apply(Bot.nextAction(state: s, seat: s.current), by: s.current)
            }
        }
        XCTAssertGreaterThan(openings, 100)
        XCTAssertGreaterThan(later, 20)
    }
}
