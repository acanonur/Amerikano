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
    private var app: XCUIApplication!
    private var pictures = 0

    // MARK: What is played

    /// The first day: a guest, the whole lesson, three turns with a finger on the cards, out to the home screen and back,
    /// the app closed and opened again.
    func testLessonFirstTurnsAndComingBack() {
        open(fresh: true)
        press("login.guest", within: 90)
        picture("home")
        press("home.rename")
        pause(1.5)
        app.typeText(" Nermin")                                 // the field is ready to type in
        picture("rename")
        press("common.ok")
        pause(1)
        XCTAssertTrue(look().contains { $0.words.contains("Nermin") }, "the new name is not on the home screen")
        press("home.newGame")
        picture("new-game")
        press("newgame.start")
        playTheLesson()
        wait("hand.title")
        dragACard()
        XCTAssertFalse(play(turns: 3, hints: false, within: 240).over, "a hand that is over after three turns")

        press("game.help")
        pause(1)
        picture("help")
        press("game.helpThisHand")
        pause(2)                                                // one page closes, the next one opens
        picture("what-this-hand-needs")
        press("common.close")
        pause(1)
        press("game.help")
        press("game.scoreboard")
        pause(2)
        picture("scores")
        press("common.close")
        pause(1)
        let hers = cards(look()).map(\.words)
        press("game.exit")
        pause(1.5)
        picture("leave")
        press("game.exit", lowest: true)                        // the same word in the question
        wait("home.continue")
        pause(1)
        picture("home-after-the-table")
        press("home.continue")
        wait("hand.title")
        XCTAssertEqual(cards(look()).map(\.words), hers, "other cards, or in another order, after leaving and coming back")
        app.terminate()

        open(fresh: false)
        picture("home-with-a-game")
        press("home.continue", within: 90)
        wait("hand.title")
        XCTAssertEqual(cards(look()).map(\.words), hers, "other cards, or in another order, after the app was closed")
        picture("continued")
    }

    /// One hand from the first card to the result by pressing "Hint" in every turn and doing what it says, then the next hand.
    func testAWholeHandWithHints() {
        open(fresh: true)
        press("login.guest", within: 90)
        press("home.newGame")
        press("newgame.start")
        press("common.skip")
        wait("hand.title")
        let start = Date()
        let played = play(turns: .max, hints: true, within: 900)
        XCTAssertTrue(played.over)
        print("PLAYED: \(played.turns) turns of hers in \(Int(Date().timeIntervalSince(start))) seconds, "
              + "\(played.openings) openings and new groups, \(played.added) cards added to groups, \(played.questions) questions")
        pause(2)
        picture("result")
        press("result.next")
        let second = Self.texts["game.handOf"]!.replacingOccurrences(of: "%1$d", with: "2").replacingOccurrences(of: "%2$d", with: "4")
        let end = Date().addingTimeInterval(20)
        while Date() < end, !look().contains(where: { $0.words == second }) { pause(0.5) }
        XCTAssertTrue(look().contains { $0.words == second }, "the second hand does not begin")
        pause(2)
        picture("second-hand")
    }

    // MARK: The lesson

    private func playTheLesson() {
        wait("tutorial.step1")
        picture("lesson")
        press("common.next")                                    // her cards
        press("common.next")                                    // what this hand needs
        press("game.drawDeck")
        press("common.next")
        press("hand.autoArrange")
        press("common.next")
        picture("lesson-opening")
        press("game.showOpening")
        pause(1)
        picture("lesson-tray")
        press("tray.put")
        press("common.next")
        guard let card = cards(look()).last else { return XCTFail("no cards in the lesson") }
        tap(card)
        press("game.discardCard")
        pause(1)
        picture("lesson-done")
        press("tutorial.playReal")
    }

    // MARK: Turns

    private struct Played { var turns = 0, openings = 0, added = 0, questions = 0, over = false }

    /// One look, one action, until the hand is over or she has thrown `turns` cards.
    private func play(turns: Int, hints: Bool, within seconds: Double) -> Played {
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
                if says("coach.pickTarget", seen) { addToGroup(&played) } else {
                    picture("turn-\(played.turns + 1)")
                    tap(throwIt)
                    played.turns += 1
                }
            } else if let show = find("game.showOpening", in: seen) ?? find("game.showNewGroup", in: seen) {
                tap(show)
            } else if let deck = find("game.drawDeck", in: seen) {
                if !hints || says("coach.hintDeck", seen) { tap(deck) } else if says("coach.hintPile", seen), let pile = find("game.drawDiscard", in: seen) { tap(pile) } else { press("hand.hint") }
            } else if Self.herMove.contains(where: { says($0, seen) }) {
                if hints, !says("coach.noHint", seen) { press("hand.hint") } else if let card = cards(seen).last { tap(card) }
            }
            pause(0.4)
        }
        picture("stuck")
        XCTFail("only \(played.turns) turns in \(Int(seconds)) seconds. On the screen: \(look().map(\.words))")
        return played
    }

    /// What the banner says when she has drawn and has to do something with her cards.
    private static let herMove = ["coach.discardPrompt", "coach.missingToOpen", "coach.missingOneToOpen", "coach.openMissingOne", "coach.missingToFinish",
                                  "coach.cannotOpenYet", "coach.layOffWait", "coach.layOffAvailable", "coach.noHint"]

    /// The picked card fits a group on the table: that group has to be in sight, wherever it was before.
    private func addToGroup(_ played: inout Played) {
        for _ in 0..<8 {
            let seen = look()
            if let group = seen.first(where: { $0.isButton && isGroup($0.words) }) {
                let middle = CGPoint(x: group.frame.midX, y: group.frame.midY)
                if seen.contains(where: { $0.type == .scrollView && $0.frame.contains(middle) }) {
                    picture("add-to-group")
                    tap(group)
                    played.added += 1
                    return
                }
            } else if let line = seen.first(where: { $0.isButton && matches($0.words, "coach.pickTarget") && $0.frame.height < 120 }) {
                tap(line)                                       // a small table shows one line; the groups open in a sheet
                pause(1)
            }
            pause(0.4)
        }
        picture("group-out-of-sight")
        XCTFail("she is asked to tap a group that cannot be seen: \(look().map(\.words))")
    }

    /// Moves the first card to the place of the fourth with a finger.
    private func dragACard() {
        pause(2)                                                // the cards are dealt
        let before = cards(look())
        guard before.count > 4 else { return XCTFail("she has no cards") }
        point(CGPoint(x: before[0].frame.minX + 12, y: before[0].frame.midY))
            .press(forDuration: 0.1, thenDragTo: point(CGPoint(x: before[3].frame.minX + 16, y: before[3].frame.midY)), withVelocity: .slow, thenHoldForDuration: 0.2)
        pause(1)
        XCTAssertNotEqual(cards(look()).map(\.words), before.map(\.words), "the card did not move")
        picture("card-moved")
    }

    // MARK: Reading the screen

    /// Something on the screen: what it says and where it is.
    private struct Item {
        let words: String
        let frame: CGRect
        let type: XCUIElement.ElementType
        var isButton: Bool { type == .button }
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
        return words.range(of: whole ? "^\(filled)$" : filled, options: .regularExpression) != nil
    }

    private func says(_ key: String, _ items: [Item]) -> Bool { items.contains { matches($0.words, key) } }

    /// The button with exactly these words, or else one that has more to say ("Desteden çek. 71 kart kaldı").
    private func find(_ key: String, in items: [Item], lowest: Bool = false) -> Item? {
        let buttons = items.filter { $0.isButton && matches($0.words, key) }
        let exact = buttons.filter { matches($0.words, key, whole: true) }
        let best = exact.isEmpty ? buttons : exact
        return lowest ? best.max { $0.frame.midY < $1.frame.midY } : best.first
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
        let lowest = all.map { $0.frame.minY }.max() ?? 0
        // In the lesson there is no title; the cards at the bottom are hers.
        let hers = title > 0 ? all : all.filter { $0.frame.minY > lowest - 2.5 * $0.frame.height }
        return hers.sorted { abs($0.frame.minY - $1.frame.minY) > 30 ? $0.frame.minY < $1.frame.minY : $0.frame.minX < $1.frame.minX }
    }

    // MARK: Touching it

    private func point(_ p: CGPoint) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y))
    }

    private func tap(_ item: Item) { point(CGPoint(x: item.frame.midX, y: item.frame.midY)).tap() }

    /// Waits until the button is there and stands still, and presses it. Further down on a long page it rolls there.
    private func press(_ key: String, lowest: Bool = false, within seconds: Double = 30, file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(seconds)
        var before = CGRect.null
        while Date() < end {
            guard let item = find(key, in: look(), lowest: lowest) else { before = .null; pause(0.4); continue }
            if item.frame.midY > app.frame.maxY - 10 { app.swipeUp(velocity: .slow); continue }
            if item.frame == before { tap(item); pause(0.4); return }
            before = item.frame
            pause(0.2)
        }
        missing(key, file, line)
    }

    private func wait(_ key: String, within seconds: Double = 30, file: StaticString = #filePath, line: UInt = #line) {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { if says(key, look()) { return }; pause(0.4) }
        missing(key, file, line)
    }

    private func missing(_ key: String, _ file: StaticString, _ line: UInt) {
        picture("missing")
        XCTFail("“\(Self.texts[key] ?? key)” did not appear. On the screen: \(look().map(\.words))", file: file, line: line)
    }

    private func pause(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    // MARK: Start and pictures

    /// `fresh`: as after the installation (App/Debug/ScreenshotMode.swift; Debug builds only).
    private func open(fresh: Bool) {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR"] + (fresh ? ["-fresh"] : [])
        app.launch()
    }

    private func picture(_ name: String) {
        pictures += 1
        let shot = XCUIScreen.main.screenshot()
        let file = String(format: "%02d-%@.jpg", pictures, name)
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
