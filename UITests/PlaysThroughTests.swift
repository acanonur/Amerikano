import UIKit
import XCTest

/// Plays the iPhone app on a simulator the way a person does: it reads the screen and presses what it can read. The unit tests
/// check the rules and the photographs check the looks; only here do cards, buttons and screens have to work together.
/// `Tools/android_smoke.py` does the same for the Android app.
///
/// All words come from App/Localization/L10n.swift, so a changed text does not break it. With TEST_RUNNER_PICTURES=<folder>
/// every turn leaves a picture there, otherwise in the test report.
@MainActor
final class PlaysThroughTests: XCTestCase {
    /// Always asked for anew, and a problem is thrown: with the app kept in a property and `continueAfterFailure = false`,
    /// xcodebuild 26 can hang for good after a failure (developer.apple.com/forums/thread/818688).
    private var app: XCUIApplication { XCUIApplication() }
    private var pictures = 0

    /// Why it could not be played any further.
    private struct Stuck: Error, CustomStringConvertible { let description: String }

    private func check(_ fine: Bool, _ complaint: @autoclosure () -> String) throws {
        if !fine { picture("complaint"); throw Stuck(description: complaint()) }
    }

    // MARK: What is played

    /// The first day: a guest, the whole lesson, three turns with a finger on the cards, out to the home screen and back,
    /// the app closed and opened again.
    func testLessonFirstTurnsAndComingBack() throws {
        open(fresh: true)
        try press("login.guest", within: 90)
        picture("home")
        try press("home.rename")
        pause(1.5)
        app.typeText(" Nermin")                                 // the field is ready to type in
        picture("rename")
        try press("common.ok")
        pause(1)
        try check(look().contains { $0.words.contains("Nermin") }, "the new name is not on the home screen")
        try press("home.newGame")
        picture("new-game")
        try press("newgame.start")
        try playTheLesson()
        try wait("hand.title")
        try dragACard()
        try check(!play(turns: 3, hints: false, within: 240).over, "a hand that is over after three turns")
        let table = read()
        try check(table.contains { matches($0, "hand.title") }, "VoiceOver does not read the table: \(table)")

        try press("game.help")
        pause(1)
        picture("help")
        try onlyThePanelIsRead()
        try press("game.helpThisHand")
        pause(1)
        picture("what-this-hand-needs")
        try onlyThePanelIsRead()
        try press("common.close")
        pause(1)
        try press("game.help")
        try press("game.scoreboard")
        pause(1)
        picture("scores")
        try onlyThePanelIsRead()
        try press("common.close")
        pause(1)
        let hers = cards(look()).map(\.words)
        try press("game.exit")
        pause(1.5)
        picture("leave")
        try onlyThePanelIsRead("game.exitStay")
        try press("game.exit")
        try wait("home.continue")
        pause(1)
        picture("home-after-the-table")
        try press("home.continue")
        try wait("hand.title")
        try check(cards(look()).map(\.words) == hers, "other cards, or in another order, after leaving and coming back")
        app.terminate()

        open(fresh: false)
        picture("home-with-a-game")
        try press("home.continue", within: 90)
        try wait("hand.title")
        try check(cards(look()).map(\.words) == hers, "other cards, or in another order, after the app was closed")
        picture("continued")
    }

    /// One hand from the first card to the result by pressing "Hint" in every turn and doing what it says, then the next hand.
    func testAWholeHandWithHints() throws {
        open(fresh: true)
        try press("login.guest", within: 90)
        try press("home.newGame")
        try press("newgame.start")
        try press("common.skip")
        try wait("hand.title")
        let start = Date()
        let played = try play(turns: .max, hints: true, within: 900)
        print("PLAYED: \(played.turns) turns of hers in \(Int(Date().timeIntervalSince(start))) seconds, "
              + "\(played.openings) openings and new groups, \(played.added) cards added to groups, \(played.questions) questions")
        pause(2)
        picture("result")
        try onlyThePanelIsRead("result.next")
        try press("game.scoreboard")
        pause(1)
        picture("scores")
        let hand = Self.texts["score.hand"]!.replacingOccurrences(of: "%d", with: "1") + ": "
        guard let row = look().first(where: { $0.isButton && $0.words.hasPrefix(hand) }) else { throw Stuck(description: "the first hand is not among the scores") }
        tap(row)
        pause(1)
        picture("scores-of-one-hand")
        try press("common.close")                                   // back to all hands
        try press("common.close")
        try press("result.next")
        let second = Self.texts["game.handOf"]!.replacingOccurrences(of: "%1$d", with: "2").replacingOccurrences(of: "%2$d", with: "4")
        let end = Date().addingTimeInterval(20)
        while Date() < end, !look().contains(where: { $0.words == second }) { pause(0.5) }
        try check(look().contains { $0.words == second }, "the second hand does not begin")
        pause(2)
        picture("second-hand")
        let suits = cards(look()).map { $0.words.components(separatedBy: " ")[0] }
        try check(zip(suits, suits.dropFirst()).filter { $0 != $1 }.count == Set(suits).count - 1, "the new cards are not sorted: \(suits)")
    }

    // MARK: The lesson

    private func playTheLesson() throws {
        try wait("tutorial.step1")
        picture("lesson")
        try press("common.next")                                    // her cards
        try press("common.next")                                    // what this hand needs
        try press("game.drawDeck")
        try wait("tutorial.step3.done")
        picture("lesson-drawn")
        try press("common.next")
        try press("hand.autoArrange")
        try wait("tutorial.step4.done")
        pause(1)
        picture("lesson-arranged")
        try press("common.next")
        picture("lesson-opening")
        try press("coach.openReady")                                // the banner itself
        pause(1)
        picture("lesson-tray")
        try press("tray.put")
        try wait("tutorial.step6.done")
        picture("lesson-opened")
        try press("common.next")
        guard let card = cards(look()).last else { throw Stuck(description: "no cards in the lesson") }
        tap(card)
        pause(0.5)
        picture("lesson-throw")
        try press("game.discardCard")
        pause(1)
        picture("lesson-done")
        try press("tutorial.playReal")
    }

    // MARK: Turns

    private struct Played { var turns = 0, openings = 0, added = 0, questions = 0, over = false }

    /// One look, one action, until the hand is over or she has thrown `turns` cards.
    private func play(turns: Int, hints: Bool, within seconds: Double) throws -> Played {
        var played = Played()
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            let seen = look()
            if find("result.next", in: seen) != nil || find("result.finish", in: seen) != nil { played.over = true; return played }
            if played.turns >= turns { return played }

            if let put = find("tray.put", in: seen) ?? find("tray.finishHand", in: seen) {
                pause(0.8)
                picture("tray")
                tap(put)
                played.openings += 1
                pause(1)
            } else if let take = find("claim.take", in: seen), let pass = find("claim.pass", in: seen) {
                if played.questions == 0 { picture("question") }
                played.questions += 1
                tap(played.questions % 2 == 1 ? take : pass)
            } else if let front = find("table.toFront", in: seen) ?? find("table.toBack", in: seen) ?? find("table.swapJoker", in: seen) {
                tap(front)
                played.added += 1
            } else if let throwIt = find("game.discardCard", in: seen) {
                if says("coach.pickTarget", seen) { try addToGroup(&played) } else {
                    try everyCardIsThere()
                    picture("turn-\(played.turns + 1)")
                    tap(throwIt)
                    played.turns += 1
                }
            } else if let show = find("game.showOpening", in: seen) ?? find("game.showNewGroup", in: seen) {
                tap(show)
            } else if let deck = find("game.drawDeck", in: seen) {
                if !hints || says("coach.hintDeck", seen) {
                    tap(deck)
                    if played.turns == 0 { pause(1); picture("drawn") }                 // the new card says so for three seconds
                } else if says("coach.hintPile", seen), let pile = find("game.drawDiscard", in: seen) { tap(pile) } else { try press("hand.hint") }
            } else if Self.herMove.contains(where: { says($0, seen) }) {
                if hints, !says("coach.noHint", seen) { try press("hand.hint") } else if let card = cards(seen).last { tap(card) }
            }
            pause(0.4)
        }
        picture("stuck")
        throw Stuck(description: "only \(played.turns) turns in \(Int(seconds)) seconds. On the screen: \(look().map(\.words))")
    }

    /// What the banner says when she has drawn and has to do something with her cards.
    private static let herMove = ["coach.discardPrompt", "coach.missingToOpen", "coach.missingOneToOpen", "coach.openMissingOne", "coach.missingToFinish",
                                  "coach.cannotOpenYet", "coach.layOffWait", "coach.layOffAvailable", "coach.noHint"]

    /// As many cards can be seen as the line above them says: a drawn card has arrived in her hand.
    private func everyCardIsThere() throws {
        var told = "", count = 0
        for _ in 0..<8 {
            let seen = look()
            told = seen.first { matches($0.words, "hand.title") }?.words ?? ""
            count = cards(seen).count
            if told.contains("(\(count) ") { return }
            pause(0.4)
        }
        picture("card-missing")
        throw Stuck(description: "“\(told)”, but \(count) cards can be seen")
    }

    /// The picked card fits a group on the table: that group has to be in sight.
    private func addToGroup(_ played: inout Played) throws {
        for _ in 0..<8 {
            let seen = look()
            if let group = seen.first(where: { $0.isButton && isGroup($0.words) }) {
                let middle = CGPoint(x: group.frame.midX, y: group.frame.midY), pages = seen.filter { $0.type == .scrollView }
                if pages.isEmpty || pages.contains(where: { $0.frame.contains(middle) }) {
                    picture("add-to-group")
                    tap(group)
                    played.added += 1
                    return
                }
            } else if let line = seen.first(where: { $0.isButton && matches($0.words, "coach.pickTarget") }) {
                tap(line)                                       // a very full table only has room for a few letters; a tap opens the whole cards
                pause(1)
            }
            pause(0.4)
        }
        picture("group-out-of-sight")
        throw Stuck(description: "she is asked to tap a group that cannot be seen: \(look().map(\.words))")
    }

    /// Moves the first card to the place of the fourth with a finger.
    private func dragACard() throws {
        pause(2)                                                // the cards are dealt
        let before = cards(look())
        guard before.count > 4 else { throw Stuck(description: "she has no cards") }
        point(CGPoint(x: before[0].frame.minX + 12, y: before[0].frame.midY))
            .press(forDuration: 0.1, thenDragTo: point(CGPoint(x: before[3].frame.minX + 16, y: before[3].frame.midY)), withVelocity: .slow, thenHoldForDuration: 0.2)
        pause(1)
        try check(cards(look()).map(\.words) != before.map(\.words), "the card did not move")
        picture("card-moved")
    }

    /// With a panel or a question in front, the table behind it is not read, or she would look for "close" among all her cards.
    private func onlyThePanelIsRead(_ button: String = "common.close") throws {
        let panel = read()
        try check(panel.contains { matches($0, button) }, "VoiceOver does not read “\(Self.texts[button] ?? button)”: \(panel)")
        try check(!panel.contains { matches($0, "hand.title") }, "VoiceOver would also read the table behind the panel: \(panel)")
    }

    // MARK: Reading the screen

    /// Something on the screen: what it says and where it is.
    private struct Item {
        let words: String
        let frame: CGRect
        let type: XCUIElement.ElementType
        var isButton: Bool { type == .button }
    }

    /// What VoiceOver reads (App/Debug/WhatIsRead.swift). `look` also finds what is hidden from it.
    private func read() -> [String] {
        let teller = app.otherElements["what-is-read"]
        return teller.exists ? (teller.value as? String ?? "").components(separatedBy: "\n") : []
    }

    private func look() -> [Item] {
        if app.state != .runningForeground { app.activate() }   // a tap has hit a message of the system
        guard let screen = try? app.snapshot() else { return [] }
        var items: [Item] = []
        func collect(_ element: XCUIElementSnapshot) {
            if !element.label.isEmpty || element.elementType == .scrollView {
                items.append(Item(words: element.label, frame: element.frame, type: element.elementType))
            }
            for child in element.children { collect(child) }
        }
        collect(screen)
        return items
    }

    private func matches(_ words: String, _ key: String, whole: Bool = false) -> Bool {
        guard let text = Self.texts[key] else { XCTFail("there is no text called \(key)"); return false }
        let filled = NSRegularExpression.escapedPattern(for: text).replacingOccurrences(of: #"%([0-9]+\\\$)?[@d]"#, with: ".+", options: .regularExpression)
        // "Masaya aç" is not what "Masaya açalım mı?" says.
        return words.range(of: whole ? "^\(filled)$" : filled + #"(?!\p{L})"#, options: .regularExpression) != nil
    }

    private func says(_ key: String, _ items: [Item]) -> Bool { items.contains { matches($0.words, key) } }

    /// The button with exactly these words, or else one that has more to say ("Desteden çek. 71 kart kaldı"). What lies in front
    /// comes last: "Çık" in the question, not the one of the table behind it.
    private func find(_ key: String, in items: [Item]) -> Item? {
        let buttons = items.filter { $0.isButton && matches($0.words, key) }
        let exact = buttons.filter { matches($0.words, key, whole: true) }
        return exact.last ?? buttons.last
    }

    private func isCard(_ words: String) -> Bool {
        words == Self.texts["a11y.joker"] || ["suit.spades", "suit.hearts", "suit.clubs", "suit.diamonds"].contains { key in
            words.range(of: "^\(Self.texts[key]!) [^,.:]+$", options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    private func isGroup(_ words: String) -> Bool {
        guard let colon = words.range(of: ": ") else { return false }
        return words[colon.upperBound...].components(separatedBy: ", ").allSatisfy(isCard)
    }

    /// The cards she holds, in the order they are read: row by row.
    private func cards(_ items: [Item]) -> [Item] {
        let title = items.first { matches($0.words, "hand.title") }?.frame.maxY ?? 0
        let all = items.filter { isCard($0.words) && $0.frame.minY >= title - 1 }
        return all.sorted { abs($0.frame.minY - $1.frame.minY) > 30 ? $0.frame.minY < $1.frame.minY : $0.frame.minX < $1.frame.minX }
    }

    // MARK: Touching it

    private func point(_ p: CGPoint) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y))
    }

    private func tap(_ item: Item) { point(CGPoint(x: item.frame.midX, y: item.frame.midY)).tap() }

    /// Waits until the button is there and stands still, and presses it. Further down on a long page it rolls there.
    private func press(_ key: String, within seconds: Double = 30, line: UInt = #line) throws {
        let end = Date().addingTimeInterval(seconds)
        var before = CGRect.null
        while Date() < end {
            guard let item = find(key, in: look()) else { before = .null; pause(0.4); continue }
            if item.frame.midY > app.frame.maxY - 10 { app.swipeUp(velocity: .slow); continue }
            if item.frame == before { tap(item); pause(0.4); return }
            before = item.frame
            pause(0.2)
        }
        throw missing(key, line)
    }

    private func wait(_ key: String, within seconds: Double = 30, line: UInt = #line) throws {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { if says(key, look()) { return }; pause(0.4) }
        throw missing(key, line)
    }

    private func missing(_ key: String, _ line: UInt) -> Stuck {
        picture("missing")
        return Stuck(description: "line \(line): “\(Self.texts[key] ?? key)” did not appear. On the screen: \(look().map(\.words))")
    }

    private func pause(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    // MARK: Start and pictures

    /// `fresh`: as after the installation (App/Debug/ScreenshotMode.swift; Debug builds only).
    private func open(fresh: Bool) {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR", "-tellsWhatIsRead"] + (fresh ? ["-fresh"] : [])
        app.launch()
    }

    /// What can be seen as a file, and what VoiceOver says to it in the log.
    private func picture(_ name: String) {
        pictures += 1
        let shot = XCUIScreen.main.screenshot()
        let file = String(format: "%02d-%@.jpg", pictures, name)
        print("READ \(file): \(read().joined(separator: " | "))")
        if let folder = ProcessInfo.processInfo.environment["PICTURES"], let jpeg = shot.image.jpegData(compressionQuality: 0.8) {
            let test = self.name.contains("WholeHand") ? "hand" : "first-day"
            let place = URL(fileURLWithPath: folder).appendingPathComponent(test)
            try? FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            try? jpeg.write(to: place.appendingPathComponent(file))
        } else {
            let attachment = XCTAttachment(screenshot: shot, quality: .medium)
            attachment.name = file
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    /// The Turkish texts of the app. A simulator can read the files of the computer it runs on.
    private static let texts: [String: String] = {
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("App/Localization/L10n.swift")
        guard let all = try? String(contentsOf: source, encoding: .utf8), let start = all.range(of: "static let tr: [String: String] = ["),
              let end = all.range(of: "static let en: [String: String] = ["), let entry = try? NSRegularExpression(pattern: #"^\s*"([^"]+)":\s*"((?:[^"\\]|\\.)*)""#, options: .anchorsMatchLines)
        else { return [:] }
        let table = String(all[start.upperBound..<end.lowerBound])
        var texts: [String: String] = [:]
        for m in entry.matches(in: table, range: NSRange(table.startIndex..., in: table)) {
            guard let key = Range(m.range(at: 1), in: table), let value = Range(m.range(at: 2), in: table) else { continue }
            texts[String(table[key])] = table[value].replacingOccurrences(of: "\\\"", with: "\"").replacingOccurrences(of: "\\n", with: "\n")
        }
        return texts
    }()
}
