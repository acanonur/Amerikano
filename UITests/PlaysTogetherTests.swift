import XCTest

/// Two people at one online table. The same test runs at the same time on two simulators that are called Anna and Berta: each
/// presses only what is on its own screen, and they meet in Google's emulator of Firebase on this computer, which knows our
/// firestore.rules. Tools/ios_together.py starts everything; alone this test is skipped.
///
/// What only the other phone can know (the code of the table, "I have left") they tell each other with small files.
@MainActor
final class PlaysTogetherTests: PlaysTheApp {
    private let me = ProcessInfo.processInfo.environment["SIMULATOR_DEVICE_NAME"] ?? ""
    private var other: String { me == "Anna" ? "Berta" : "Anna" }
    override var album: String { me.lowercased() }

    func testTwoPhonesAtOneTable() throws {
        try XCTSkipUnless(["Anna", "Berta"].contains(me), "needs two simulators that are called Anna and Berta (Tools/ios_together.py)")
        do {
            open(fresh: true, with: ["-together", me])
            try wait("home.online", within: 180)
            picture("home")
            try strangersPlayAWholeHand()
            try friendsWithACode()
            print("PLAYED: \(me) has met \(other) at two tables")
        } catch {
            tell("has given up", "\(error)")                    // so that the other one does not wait for nothing
            throw error
        }
    }

    // MARK: A random table

    /// Anna opens it, Berta finds it, it starts by itself. They play a hand; then Berta leaves and Anna is told.
    private func strangersPlayAWholeHand() throws {
        try press("home.online")
        try wait("online.quick")
        if me == "Berta" { _ = try hear("Anna waits at a random table", within: 240) }
        try press("online.quick")
        if me == "Anna" {
            try people(1)
            tell("waits at a random table")
        }
        try people(2)
        picture("random-table")
        try sitTogether()

        let hand = try play(turns: .max, hints: true, within: 1800, until: watchTheOther)
        try check(hand.over, "the hand does not end")
        pause(1)
        picture("result")
        let hers = winner(), others = try exchange("winner", hers)
        try check(hers == others, "\(me) reads that \(hers) has won, \(other) reads \(others)")
        // The last card can lie on the table so briefly that nobody sees it before the result.
        let thrown = try exchange("thrown", hand.thrown.map(spoken).joined(separator: "\n")).components(separatedBy: "\n")
        for card in thrown.dropLast() {
            try check(seen.contains(card), "\(other) has thrown \(card), but \(me) has never seen it: \(seen)")
        }
        print("PLAYED: \(me) \(hand.turns) turns, \(hers) went out, \(thrown.count - 1) cards of \(other) have arrived")

        if me == "Anna" { try press("result.next") }
        let second = Self.texts["game.handOf"]!.replacingOccurrences(of: "%1$d", with: "2").replacingOccurrences(of: "%2$d", with: "4")
        try see("the second hand") { $0.contains { $0.words == second } }
        _ = try play(turns: 1, hints: true, within: 300)
        if me == "Berta" {
            try leave()
        } else {
            let sentence = Self.texts["online.someoneLeft"]!.replacingOccurrences(of: "%@", with: other)
            var told = false
            _ = try play(turns: .max, hints: true, within: 300) { seen in
                told = seen.contains { $0.words.contains(sentence) }
                return told
            }
            try check(told, "nobody tells Anna that Berta has left")
            picture("told-who-has-left")
            try leave()
        }
    }

    // MARK: A table with a code

    /// Berta opens it and Anna types the code. Berta's phone goes to sleep for a while, Anna blocks her, Berta closes the table.
    private func friendsWithACode() throws {
        try press("home.online")
        if me == "Berta" {
            try press("online.createRoom")
            try press("online.openTable")
            try people(1)
            let label = Self.texts["online.code"]! + " "
            guard let code = look().first(where: { $0.words.range(of: "^\(label)([A-Z0-9] ){4}[A-Z0-9]$", options: .regularExpression) != nil }) else {
                throw Stuck(description: "the table has no code: \(look().map(\.words))")
            }
            tell("has opened a table", code.words.dropFirst(label.count).replacingOccurrences(of: " ", with: ""))
        } else {
            let code = try hear("Berta has opened a table", within: 240)
            try press("online.joinRoom")
            pause(1)
            guard let field = look().last(where: { $0.type == .textField }) else { throw Stuck(description: "there is no place for the code") }
            tap(field)
            pause(1)
            app.typeText(code.lowercased())
            pause(1)
            picture("code")
            let keyboard = app.keyboards.firstMatch, join = find("online.joinRoom", in: look())
            try check(join != nil && (!keyboard.exists || join!.frame.maxY <= keyboard.frame.minY), "the button is behind the keyboard")
            try press("online.joinRoom")
        }
        try people(2)
        picture("friends-table")
        if me == "Berta" { try press("online.start") }
        try sitTogether()
        _ = try play(turns: 1, hints: true, within: 400)

        if me == "Berta" {
            XCUIDevice.shared.press(.home)
            tell("puts the phone away")                         // Tools/ios_together.py now stops the app, as iOS does after a while
            _ = try hear("Anna cannot reach the host", within: 240)
            tell("takes the phone again")
            pause(3)
            app.activate()
            try wait("hand.title", within: 60)
            picture("back-at-the-table")
        } else {
            _ = try hear("Berta puts the phone away", within: 400)
            try wait("online.hostSilent", within: 150)
            picture("the-host-is-silent")
            tell("cannot reach the host")
            try see("the host again", within: 120) { !self.says("online.hostSilent", $0) && self.plate(self.other, $0) != nil }
        }
        _ = try play(turns: 1, hints: true, within: 400)

        if me == "Anna" {
            try press("game.help")
            try press("game.reportPlayer")                      // there is only one other person, so nobody to choose from
            pause(1)
            picture("report")
            try press("report.confirm")
            try press("common.ok")
            try see("another name for her", within: 20) { $0.contains { $0.words.hasPrefix(Self.texts["common.player"]! + " ") } && self.plate(self.other, $0) == nil }
            picture("blocked")
            tell("has blocked her")
            _ = try play(turns: .max, hints: true, within: 400) { self.says("online.hostLeftTitle", $0) }
            picture("the-host-has-left")
            try press("common.ok")
            try wait("home.online")
        } else {
            _ = try play(turns: .max, hints: true, within: 400) { _ in self.heard("Anna has blocked her") != nil }
            try leave()
        }
    }

    // MARK: The other one

    /// The cards that the other has thrown, as this phone tells it.
    private var seen: [String] = []

    private func plate(_ name: String, _ items: [Item]) -> Item? {
        items.first { $0.words.hasPrefix(name + ", ") && matches($0.words, "common.cards") }
    }

    private func watchTheOther(_ items: [Item]) -> Bool {
        guard let words = plate(other, items)?.words, let verb = words.range(of: Self.texts["move.discard"]! + " ") else { return false }
        let card = words[verb.upperBound...].lowercased()
        if seen.last != card { seen.append(card) }
        return false
    }

    /// Both have cards and see each other, but nothing else about the other than the first name.
    private func sitTogether() throws {
        try wait("hand.title", within: 90)
        pause(2)
        picture("at-the-table")
        let items = look()
        try check(plate(other, items) != nil, "\(other) does not sit at \(me)’s table: \(items.map(\.words))")
        try check(!items.contains { $0.words.contains("Familyname") || $0.words.contains("@") }, "strangers see more than the first name")
    }

    private func people(_ number: Int) throws {
        let line = Self.texts["online.players"]!.replacingOccurrences(of: "%1$d", with: "\(number)").replacingOccurrences(of: "%2$d", with: "4")
        try see(line, within: 60) { $0.contains { $0.words == line } }
    }

    private func leave() throws {
        try press("game.exit")
        pause(1)
        picture("leave")
        try press("game.exit")
        try wait("home.online")
    }

    private func winner() -> String {
        let items = look()
        if says("result.winnerYou", items) { return me }
        let sentence = Self.texts["result.winner"]!.replacingOccurrences(of: "%@", with: "")
        return items.first { $0.words.hasSuffix(sentence) }.map { String($0.words.dropLast(sentence.count)) } ?? "nobody"
    }

    /// "9♠ kartını at" → "maça dokuz", which is how the other phone says it.
    private func spoken(_ button: String) -> String {
        let signs = ["♠": "suit.spades", "♥": "suit.hearts", "♣": "suit.clubs", "♦": "suit.diamonds"]
        let ranks = ["A": "as", "2": "iki", "3": "üç", "4": "dört", "5": "beş", "6": "altı", "7": "yedi", "8": "sekiz", "9": "dokuz", "10": "on", "J": "vale", "Q": "kız", "K": "papaz"]
        for (sign, suit) in signs {
            if let at = button.range(of: sign), let rank = ranks[String(button[..<at.lowerBound])] { return "\(Self.texts[suit]!) \(rank)" }
        }
        return Self.texts["a11y.joker"]!.lowercased()
    }

    // MARK: Telling each other

    private func see(_ what: String, within seconds: Double = 60, _ there: ([Item]) -> Bool) throws {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { if there(look()) { return }; pause(0.5) }
        picture("missing")
        throw Stuck(description: "\(me) does not see \(what). On the screen: \(look().map(\.words))")
    }

    private var letters: URL { URL(fileURLWithPath: ProcessInfo.processInfo.environment["PICTURES"] ?? NSTemporaryDirectory()).appendingPathComponent("letters") }

    private func tell(_ what: String, _ more: String = "") {
        print("PLAYED: \(me) \(what) \(more.replacingOccurrences(of: "\n", with: ", "))")
        try? FileManager.default.createDirectory(at: letters, withIntermediateDirectories: true)
        try? more.write(to: letters.appendingPathComponent("\(me) \(what)"), atomically: true, encoding: .utf8)
    }

    private func heard(_ letter: String) -> String? { try? String(contentsOf: letters.appendingPathComponent(letter), encoding: .utf8) }

    private func hear(_ letter: String, within seconds: Double) throws -> String {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            if let words = heard(letter) { return words }
            if heard("\(other) has given up") != nil { break }
            pause(0.5)
        }
        throw Stuck(description: "\(me) waits in vain for: \(letter)")
    }

    /// Each tells the other the same kind of thing.
    private func exchange(_ what: String, _ words: String) throws -> String {
        tell(what, words)
        return try hear("\(other) \(what)", within: 120)
    }
}
