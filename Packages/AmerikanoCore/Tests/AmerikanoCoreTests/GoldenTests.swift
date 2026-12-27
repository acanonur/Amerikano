import XCTest
@testable import AmerikanoCore

/// The Android app has its own copy of this engine, written in Kotlin (android/core). The recordings in
/// `Packages/AmerikanoCore/Golden` keep the two in step: both test suites replay the same games and must reach the same
/// positions, give the same advice and read the same JSON (people on an iPhone and on an Android phone sit at one table).
///
/// After an intended change of the rules or the computers, record again and then port the change to Kotlin:
///
///     UPDATE_GOLDEN=1 swift test --package-path Packages/AmerikanoCore --filter GoldenTests
final class GoldenTests: XCTestCase {

    private static let folder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Golden")
    private static var updating: Bool { ProcessInfo.processInfo.environment["UPDATE_GOLDEN"] == "1" }

    private func check(_ lines: [String], _ file: String) throws {
        let url = Self.folder.appendingPathComponent(file)
        let text = lines.joined(separator: "\n") + "\n"
        if Self.updating { try text.write(to: url, atomically: true, encoding: .utf8); return }
        let recorded = try String(contentsOf: url, encoding: .utf8).split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        for (i, (a, b)) in zip(lines, recorded).enumerated() where a != b {
            return XCTFail("\(file):\(i + 1)\nnow      \(a)\nrecorded \(b)\nIntended? See the comment at the top of GoldenTests.swift.")
        }
        XCTAssertEqual(lines.count, recorded.count, file)
    }

    // MARK: Games

    struct Setup {
        var name: String, seed: UInt64, levels: [BotLevel], people: Set<Int>, config: RuleConfig
    }

    static var setups: [Setup] {
        var out: [Setup] = []
        for (i, set) in RuleSets.all.enumerated() {
            var c = RuleConfig(); c.ruleSetId = set.id; c.handsToPlay = 4
            out.append(Setup(name: set.id, seed: 100 + UInt64(i), levels: [.normal, .hard, .easy, .normal], people: [0], config: c))
        }
        var three = RuleConfig(); three.handsToPlay = 3
        out.append(Setup(name: "three", seed: 7, levels: [.hard, .hard, .hard], people: [0, 1], config: three))
        var five = RuleConfig(); five.handsToPlay = 3; five.handOrder = .random
        out.append(Setup(name: "five-random", seed: 8, levels: [.hard, .easy, .normal, .hard, .normal], people: [0, 2, 3], config: five))
        var odd = RuleConfig()                       // every option the other way round
        odd.handOrder = .random; odd.noOpenOnFirstRound = false; odd.jokerInFirstMeld = true; odd.jokerInGoOut = false
        odd.jokerInPairs = true; odd.jokerSwap = false; odd.jokerSwapWaitTurns = 0; odd.layOffDelayTurns = 0
        odd.setAllowDuplicateSuit = true; odd.outOfTurnPickLimit = 2; odd.outOfTurnPickExtraCard = false
        odd.notOpenedPenalty = 50; odd.doubleIfNobodyOpened = false; odd.doubleIfJokerFinish = false
        odd.doubleIfGoOutFromHand = false; odd.handsToPlay = 5
        out.append(Setup(name: "all-options", seed: 9, levels: [.hard, .normal, .hard, .normal], people: [1], config: odd))
        var old = RuleConfig(); old.newGroupsAfterOpening = false; old.decks = 1; old.jokers = 4; old.handsToPlay = 2
        out.append(Setup(name: "one-deck", seed: 10, levels: [.hard, .hard, .normal, .easy], people: [], config: old))
        var hard = RuleConfig(); hard.ruleSetId = "zor-set-1"; hard.handsToPlay = nil      // all fourteen: pairs, full sets, long runs
        out.append(Setup(name: "hard-list", seed: 11, levels: [.hard, .normal, .hard, .hard], people: [2], config: hard))
        return out
    }

    static func newGame(_ g: Setup) -> GameState {
        let players = g.levels.enumerated().map { i, l in
            PlayerState(id: i, name: "P\(i)", uid: g.people.contains(i) ? "u\(i)" : nil, isBot: !g.people.contains(i), botLevel: l)
        }
        return GameState(players: players, config: g.config, seed: g.seed)
    }

    func testGames() throws {
        var lines: [String] = []
        for g in Self.setups {
            var s = Self.newGame(g)
            lines.append("game \(g.name) \(s.contracts.map { String($0.id) }.joined(separator: ","))")
            lines.append("deal \(Golden.digest(Golden.text(s))) \(s.players[0].hand.map { String($0.id) }.joined(separator: ","))")
            var desk = ClaimDesk()
            var steps = 0
            while s.phase != .gameOver && steps < 3000 {
                steps += 1
                desk.sync(s)
                var note = "-"
                var seat = s.current
                var action = Bot.nextAction(state: s, seat: seat)
                if ClaimDesk.throwID(s) != nil {
                    // The same order of events as at a real table (GameSession): ask, answer, then the player in turn.
                    func settle(_ passed: Bool) -> Int? {
                        while true {
                            let step = desk.step(s, inTurnPassed: passed)
                            note += Golden.text(step)
                            switch step {
                            case .nothing: return nil
                            case .give(let who): return who
                            case .ask(let who):
                                for w in who { if (s.eventSeq + w) % 3 == 0 { desk.want(w) } else { desk.decline(w) } }
                            }
                        }
                    }
                    if let taker = settle(false) ?? (action == .drawDeck && !s.players[seat].isBot ? settle(true) : nil) {
                        seat = taker; action = .claim
                    }
                }
                let advice = s.players.indices.map { Golden.advice(s, $0) }.joined(separator: "/")
                do { try s.apply(action, by: seat) } catch { XCTFail("\(g.name): \(action) by \(seat): \(error)"); break }
                lines.append("\(seat) \(Golden.text(action)) \(note) \(Golden.digest(advice)) \(Golden.digest(Golden.text(s)))")
            }
            lines.append("end \(s.players.map { String($0.totalScore) }.joined(separator: ",")) \(s.standings.map { String($0.id) }.joined(separator: ","))")
        }
        try check(lines, "games.txt")
    }

    // MARK: JSON

    func testJSON() throws {
        let e = JSONEncoder(); e.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        func json<T: Encodable>(_ v: T) throws -> String { String(decoding: try e.encode(v), as: UTF8.self) }
        var lines: [String] = []
        var odd = Self.setups[6]; odd.config.handsToPlay = nil
        for c in [RuleConfig(), LobbyPolicy.quickConfig, odd.config] { lines.append("config \(try json(c))") }
        let actions: [Action] = [.drawDeck, .drawDiscard, .claim, .open(groups: [[1, 2, 3], [7, 8, 9]], discard: nil), .open(groups: [[4, 5, 6]], discard: 11),
                                 .layOff(card: 3, meld: 2, option: .runLow), .layOff(card: 3, meld: 2, option: .runHigh), .layOff(card: 3, meld: 2, option: .setAdd),
                                 .layOff(card: 3, meld: 2, option: .swap(joker: 104)), .newGroup(cards: [5, 6, 7]), .discard(card: 12), .nextHand,
                                 .moreTime, .leaveTable, .imBack, .passClaim]
        for a in actions { lines.append("action \(try json(a))") }
        for (i, g) in Self.setups.enumerated() {
            var s = Self.newGame(g)
            var n = 0
            while s.phase != .gameOver && n < 400 {
                if n % 90 == 40 + i || (s.phase == .handOver && n > 60) {
                    s.turnDeadline = Date(timeIntervalSinceReferenceDate: 820_000_000.25 + Double(n))
                    if n % 2 == 0 { s.asking = [0, 1] }
                    if n % 180 == 40 + i { lines.append("state \(try json(s))") }
                    lines.append("view \(try json(s.redacted(for: 0)))")
                }
                try s.apply(Bot.nextAction(state: s, seat: s.current), by: s.current)
                n += 1
            }
        }
        try check(lines, "json.txt")
    }

    // MARK: The tray

    /// Cards are tapped at random during real games; the tray must end up the same on both phones.
    func testTray() throws {
        var lines: [String] = []
        for g in Self.setups {
            var s = Self.newGame(g)
            var rng = SeededRNG(seed: g.seed), n = 0
            while s.phase != .gameOver && n < 600 {
                n += 1
                let me = s.players[s.current]
                if s.phase == .play && n % 7 == 0 {
                    let rules = TrayRules(state: s, opened: me.opened)
                    var tray = rules.emptyTray, taps: [Int] = []
                    for _ in 0..<12 {
                        let k = Int(rng.next() % UInt64(me.hand.count + 1))
                        taps.append(k < me.hand.count ? me.hand[k].id : -1)
                        if k < me.hand.count { tray.tap(me.hand[k].id, hand: me.hand, rules: rules) } else { tray.addPlate() }
                    }
                    lines.append("\(n) \(rules.mode.rawValue) \(Golden.ids(taps)) \(Golden.text(tray, rules.check(tray, hand: me.hand)))")
                }
                try s.apply(Bot.nextAction(state: s, seat: s.current), by: s.current)
            }
        }
        try check(lines, "tray.txt")
    }

    // MARK: Small rules

    func testLobbyAndTutorial() throws {
        var lines: [String] = []
        for h in 0...6 { lines.append("bots \(h) \(LobbyPolicy.botOptions(humans: h)) \((0...5).map { LobbyPolicy.tableSize(humans: h, bots: $0) }) \((3...5).map { LobbyPolicy.botsNeeded(humans: h, tableSize: $0) })") }
        lines.append("names \(LobbyPolicy.botNames(count: 9, avoiding: ["Ayşe", "Can"], pool: LobbyPolicy.botNamePool).joined(separator: ","))")
        lines.append("limits \(LobbyPolicy.turnLimit(quick: true, missedTurns: 0)) \(LobbyPolicy.turnLimit(quick: false, missedTurns: 0)) \(LobbyPolicy.turnLimit(quick: true, missedTurns: 1))")
        lines.append("lobby \(LobbyPolicy.minPlayers) \(LobbyPolicy.maxPlayers) \(LobbyPolicy.quickTableSize) \(LobbyPolicy.quickWait) \(LobbyPolicy.quickWaitAfterJoin) \(LobbyPolicy.claimWindow) \(LobbyPolicy.quickHands) \(AwayTracker.autopilotAfter)")
        for set in RuleSets.all {
            lines.append("rules \(set.id) \(set.hands.map { h in "\(h.id):" + h.expanded.map { "\($0.kind.rawValue)\($0.size)" }.joined(separator: "+") + (h.goOutFromHand ? "!" : "") }.joined(separator: " "))")
            for n in [1, 2, 4, 8, 30] {
                var c = RuleConfig(); c.ruleSetId = set.id; c.handsToPlay = n
                lines.append("schedule \(set.id) \(n) \(RuleSets.schedule(c).map { String($0.id) }.joined(separator: ","))")
            }
        }
        let t = Tutorial.scriptedState(playerName: "Siz", botNames: [])
        lines.append("tutorial \(Golden.text(t))")
        lines.append("lesson \(Golden.text(Tutorial.lessonState(playerName: "Siz", botNames: [])))")
        var s = Self.newGame(Self.setups[0]), tracker = AwayTracker()
        while s.current != 0 { try s.apply(Bot.nextAction(state: s, seat: s.current), by: s.current) }
        s.playTimeout(seat: 0, tracker: &tracker)
        lines.append("timeout \(tracker.missedTurns(0)) \(s.players[0].isAway) \(Golden.digest(Golden.text(s)))")
        while s.current != 0 { try s.apply(Bot.nextAction(state: s, seat: s.current), by: s.current) }
        s.playTimeout(seat: 0, tracker: &tracker)
        lines.append("timeout \(tracker.missedTurns(0)) \(s.players[0].isAway) \(Golden.digest(Golden.text(s)))")
        s.replaceWithBot(seat: 0)
        lines.append("left \(s.players[0].isBot) \(s.players[0].uid ?? "-") \(s.log.last ?? "")")
        for name in ["Ayşe", "Göktuğ", "Nigâr", "Nazife", "Amina", "Musiker", "Pınar Işık", "Dick Got", "GÖT", "S1KTİR git", "Orospuçocuğu", "ｆｕｃｋ you", "a.q", "A Q", "Pic\u{200D}", "çok $hit"] {
            lines.append("name \(name) \(NameRules.isPolite(name))")
        }
        for name in ["Hatice Yılmaz", "Dr. Ayşe Yılmaz", "Fatma\u{00A0}Nur Kaya", "  Ali  ", "Ömer", "", "53 Ömer Kaya", "...", "J. R. Smith"] {
            lines.append("first \(name) > \(NameRules.firstName(name))")
        }
        // The clock of a turn: 400 steps with touches, questions and turns at random moments. Written in thousandths of a second.
        var watch = TurnWatch(), random = SeededRNG(seed: 7), now = 1000.0, deadline = 1090.0, turn = 0
        func whole(_ x: Double) -> Int { Int((x * 1000).rounded()) }
        for _ in 0..<400 {
            now += Double(random.next() % 120) / 8
            switch random.next() % 20 {
            case 0: turn += 1; deadline = now + [30, 90, 180, 5000, -40][Int(random.next() % 5)]
            case 1...5: watch.touched(at: now, reading: random.next() % 3 == 0)
            default: break
            }
            switch watch.step(turn: "\(turn)", deadline: deadline, full: turn % 2 == 0 ? 90 : 180, drawing: random.next() % 2 == 0, now: now) {
            case .wait(let s): lines.append("watch \(whole(now)) \(turn) wait \(whole(s))")
            case .ask: if random.next() % 4 > 0 { deadline += 60 }; lines.append("watch \(whole(now)) \(turn) ask \(watch.canAsk)")
            case .remind(let n, let s): lines.append("watch \(whole(now)) \(turn) remind \(n) \(whole(s))")
            }
        }
        try check(lines, "lobby.txt")
    }
}

/// Everything about a position as one line of text, written the same way in Kotlin (`Golden.kt`).
enum Golden {
    static func ids(_ c: [Card]) -> String { c.map { String($0.id) }.joined(separator: ",") }
    static func ids(_ c: [Int]) -> String { c.map(String.init).joined(separator: ",") }
    static func groups(_ g: [[Int]]) -> String { g.map(ids).joined(separator: ";") }

    static func text(_ s: GameState) -> String {
        var out = "\(s.handIndex) \(s.dealer) \(s.current) \(s.phase.rawValue) \(s.nextMeldID) \(s.lastDiscardBy ?? -1) \(s.discardFresh) \(s.reshuffles) \(s.eventSeq) \(s.lastCardWasJoker) \(s.lastWinnerSeat ?? -1)"
        out += "|" + s.contracts.map { String($0.id) }.joined(separator: ",")
        for p in s.players {
            out += "|\(p.id) \(p.isBot) \(p.botLevel.rawValue) \(ids(p.hand)) \(p.opened) \(p.openedTurn) \(p.turnsTaken) \(p.claimsUsed) [\(ids(p.frozenJokers))] \(p.totalScore) \(p.handsWon) [\(ids(p.handScores))]"
        }
        out += "|deck \(ids(s.deck))|pile \(ids(s.discard))"
        for m in s.melds { out += "|\(m.id) \(m.owner) \(m.kind.rawValue) \(ids(m.cards)) \(m.suit?.rawValue ?? -1) \(m.low) \(m.rank)" }
        if let r = s.lastResult { out += "|result \(r.winnerSeat ?? -1) \(ids(r.points)) \(r.multiplier) \(r.reason) \(r.remainingHands.map(ids).joined(separator: ";"))" }
        out += "|moves"
        for m in s.moves ?? [] { out += " \(m.seq):\(m.seat):\(m.kind.rawValue):\(m.card?.id ?? -1):\(m.count ?? -1)" }
        out += "|\(s.log.last ?? "")"
        return out
    }

    static func text(_ o: LayOffOption) -> String {
        switch o { case .runLow: return "low"; case .runHigh: return "high"; case .setAdd: return "set"; case .swap(let j): return "swap\(j)" }
    }

    static func text(_ a: Action) -> String {
        switch a {
        case .drawDeck: return "deck"
        case .drawDiscard: return "pile"
        case .claim: return "claim"
        case .open(let g, let d): return "open(\(groups(g)))\(d.map(String.init) ?? "")"
        case .layOff(let c, let m, let o): return "add(\(c),\(m),\(text(o)))"
        case .newGroup(let c): return "new(\(ids(c)))"
        case .discard(let c): return "throw(\(c))"
        case .nextHand: return "next"
        case .moreTime, .leaveTable, .imBack, .passClaim: return "table"
        }
    }

    static func text(_ s: ClaimDesk.Step) -> String {
        switch s { case .nothing: return "0"; case .ask(let w): return "?" + ids(w); case .give(let w): return "!\(w)" }
    }

    static func text(_ t: Tray, _ c: TrayRules.Check) -> String {
        let plates = c.plates.map { p -> String in
            switch p {
            case .empty: return "empty"
            case .complete(let kind, let size): return "\(kind.rawValue)\(size)"
            case .unfinished: return "unfinished"
            case .impossible(let setLike): return setLike ? "noSet" : "noRun"
            }
        }
        return "\(t.active) \(groups(t.plates)) \(plates.joined(separator: ",")) \(c.needs.map { "\($0.kind.rawValue)\($0.size):\(ids($0.cards))" }.joined(separator: "+")) \(c.ready)"
    }

    /// What the hints, the goal line and "arrange my cards" say to one seat.
    static func advice(_ s: GameState, _ seat: Int) -> String {
        let h = Advisor.hint(state: s, seat: seat), p = s.players[seat]
        var out = "\(h.kind.rawValue) \(ids(h.cardIDs)) \(groups(h.groups)) \(h.meldID ?? -1) \(h.option.map(text) ?? "-") \(h.discardID ?? -1) \(h.action.map(text) ?? "-")"
        out += " " + h.missing.map { "\($0.kind.rawValue)\($0.size):\($0.have)" }.joined(separator: "+")
        out += "|" + Advisor.contractProgress(state: s, seat: seat).map { "\($0.kind.rawValue)\($0.size):\($0.satisfied):\($0.have):\(ids($0.cardIDs))" }.joined(separator: "+")
        out += "|" + groups(Advisor.newGroupsNow(state: s, seat: seat)) + "|" + groups(Advisor.canOpenNow(state: s, seat: seat) ?? [])
        out += "|\(Advisor.claimWouldHelp(state: s, seat: seat)) \(Bot.wantsClaim(state: s, seat: seat)) \(Planner.missing(p.hand, contract: s.contract, config: s.config))"
        let a = Solver.arrangeHand(hand: p.hand, contract: s.contract, config: s.config)
        out += "|" + a.groups.map { "\($0.id):\($0.kind?.rawValue ?? "-"):\(ids($0.cardIDs)):\($0.complete):\($0.missing):\($0.contractRelevant)" }.joined(separator: "+")
        out += "|" + ids(Solver.sortedByRank(p.hand)) + "|" + ids(Solver.sortedBySuit(p.hand))
        if let first = p.hand.first {
            out += "|" + Advisor.legalTargets(state: s, seat: seat, card: first.id).map { "\($0.meld):" + $0.options.map(text).joined(separator: ",") }.joined(separator: "+")
        }
        return out
    }

    /// FNV-1a over the UTF-8 bytes, as 16 hexadecimal digits.
    static func digest(_ s: String) -> String {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325
        for b in s.utf8 { h = (h ^ UInt64(b)) &* 0x0000_0100_0000_01B3 }
        let hex = String(h, radix: 16)
        return String(repeating: "0", count: 16 - hex.count) + hex
    }
}
