import XCTest

/// A real iPhone app at one online table with an Android phone. They meet in Google's emulator of Firebase on this computer, which
/// knows our firestore.rules. The other phone has the lobby, the referee and the guest of the Android app, but no screen
/// (android/app/src/test/kotlin/com/amerikano/kut/OtherPhone.kt, where the same meeting stands for Berta). Tools/ios_together.py
/// starts everything; alone this test is skipped.
///
/// What only the other phone can know (the code of the table, "I have closed the app") they tell each other with small files.
@MainActor
final class PlaysTogetherTests: PlaysTheApp {
    private let me = "Anna", other = "Berta"
    override var album: String { "anna" }

    func testAnIPhoneAndAnAndroidPhoneAtOneTable() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["TOGETHER"] != nil, "needs the other phone (Tools/ios_together.py)")
        do {
            open(fresh: true, with: ["-together", me])
            try wait("home.online", within: 180)
            picture("home")
            try strangersPlayAWholeHand()
            try friends(atTheTableOf: me)
            try friends(atTheTableOf: other)
            print("PLAYED: \(me) has met \(other) at three tables")
        } catch {
            tell("has given up", "\(error)")                    // so that the other one does not wait for nothing
            throw error
        }
    }

    // MARK: A random table

    /// Anna opens it, Berta finds it, it starts by itself. They play a hand; then Berta leaves and Anna is told.
    private func strangersPlayAWholeHand() throws {
        try press("home.online")
        try press("online.quick")
        try people(1)
        tell("waits at a random table")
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

        try press("result.next")
        let second = Self.texts["game.handOf"]!.replacingOccurrences(of: "%1$d", with: "2").replacingOccurrences(of: "%2$d", with: "4")
        try see("the second hand") { $0.contains { $0.words == second } }
        let sentence = Self.texts["online.someoneLeft"]!.replacingOccurrences(of: "%@", with: other)
        try goOn { $0.contains { $0.words.contains(sentence) } }
        picture("told-who-has-left")
        try leave()
    }

    // MARK: A table with a code

    /// The host opens it, the guest types the code. Both phones close the app in the middle of the game and come back. At her own
    /// table Anna leaves in the end; at Berta's she blocks her, and Berta closes the table.
    private func friends(atTheTableOf host: String) throws {
        let here = "at the table of \(host)"
        try press("home.online")
        if me == host {
            try press("online.createRoom")
            try press("online.openTable")
            try people(1)
            let code = try codeOfTheTable()
            try press("common.back")                            // by mistake: nobody could come with this code any more
            try wait("online.closeTitle")
            picture("close-the-table")
            try press("online.closeStay")
            closeTheApp()                                       // while she sends the code to her friend
            try openTheAppAgain()
            try people(1)
            try check(try codeOfTheTable() == code, "this is not the table with the code \(code)")
            tell("has opened a table", code)
        } else {
            let code = try hear("\(host) has opened a table", within: 240)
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
        if me == host { try press("online.start") }
        try sitTogether()
        try goOn(turns: 1)

        for person in [host, host == me ? other : me] {
            if person == me {
                closeTheApp()
                tell("has closed the app \(here)")
                if me == host { _ = try hear("\(other) cannot reach the host", within: 200) }
                try openTheAppAgain()
                try wait("hand.title", within: 60)
                tell("is back \(here)")
            } else {
                try goOn { _ in self.heard("\(person) has closed the app \(here)") != nil }
                if person == host {
                    try wait("online.hostSilent", within: 150)
                    picture("the-host-is-silent")
                    tell("cannot reach the host")
                }
                _ = try hear("\(person) is back \(here)", within: 240)
                try see("a table that goes on", within: 120) { !self.says("online.hostSilent", $0) && self.plate(self.other, $0) != nil }
            }
            try sitTogether()
            try goOn(turns: 1)
        }

        guard me != host else { return try leave() }
        try wait("hand.title", within: 90)
        try press("game.help")
        try press("game.reportPlayer")                          // there is only one other person, so nobody to choose from
        pause(1)
        picture("report")
        try press("report.confirm")
        try press("common.ok")
        try see("another name for her", within: 20) { $0.contains { $0.words.hasPrefix(Self.texts["common.player"]! + " ") } && self.plate(self.other, $0) == nil }
        picture("blocked")
        tell("has blocked her")
        try goOn { self.says("online.hostLeftTitle", $0) }
        picture("the-host-has-left")
        try press("common.ok")
        try wait("home.online")
    }

    /// In the background, for want of memory. Nobody at the table is told anything.
    private func closeTheApp() {
        XCUIDevice.shared.press(.home)
        pause(2)
        app.terminate()
    }

    /// The way back is on the home screen.
    private func openTheAppAgain() throws {
        open(fresh: false, with: ["-together", me])
        try wait("home.backToTable", within: 60)
        picture("way-back")
        try press("home.backToTable")
    }

    private func codeOfTheTable() throws -> String {
        let label = Self.texts["online.code"]! + " "
        guard let code = look().first(where: { $0.words.range(of: "^\(label)([A-Z0-9] ){4}[A-Z0-9]$", options: .regularExpression) != nil }) else {
            throw Stuck(description: "the table has no code: \(look().map(\.words))")
        }
        return code.words.dropFirst(label.count).replacingOccurrences(of: " ", with: "")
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

    /// So many turns, or until it is enough. When the hand ends before that, the next one begins by itself.
    private func goOn(turns: Int = .max, until enough: ([Item]) throws -> Bool = { _ in false }) throws {
        let end = Date().addingTimeInterval(400)
        var left = turns, done = false
        while left > 0, !done {
            let played = try play(turns: left, hints: true, within: max(1, end.timeIntervalSinceNow)) { done = try enough($0); return done }
            left -= played.turns
            if !done, played.over { try wait("hand.title", within: 90) }
        }
    }

    private func leave() throws {
        try wait("hand.title", within: 90)                      // not in the middle of the result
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
