import UIKit
import XCTest

/// Plays the iPhone app on a simulator the way a person does: it reads the screen and presses what it can read. The unit tests
/// check the rules and the photographs check the looks; only here do cards, buttons and screens have to work together.
/// `Tools/android_smoke.py` does the same for the Android app. What is played stands in PlaysThroughTests and PlaysTogetherTests.
///
/// All words come from App/Localization/L10n.swift, so a changed text does not break it. With TEST_RUNNER_PICTURES=<folder>
/// every turn leaves a picture there, otherwise in the test report.
@MainActor
class PlaysTheApp: XCTestCase {
    /// Always asked for anew, and a problem is thrown: with the app kept in a property and `continueAfterFailure = false`,
    /// xcodebuild 26 can hang for good after a failure (developer.apple.com/forums/thread/818688).
    var app: XCUIApplication { XCUIApplication() }
    private var pictures = 0

    /// Why it could not be played any further.
    struct Stuck: Error, CustomStringConvertible { let description: String }

    func check(_ fine: Bool, _ complaint: @autoclosure () -> String) throws {
        if !fine { picture("complaint"); throw Stuck(description: complaint()) }
    }

    // MARK: Turns

    struct Played { var turns = 0, openings = 0, added = 0, questions = 0, thrown: [String] = [], over = false }

    /// One look, one action, until the hand is over, she has thrown `turns` cards or it is `enough`, which sees every look.
    func play(turns: Int, hints: Bool, within seconds: Double, until enough: ([Item]) throws -> Bool = { _ in false }) throws -> Played {
        var played = Played()
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            let seen = look()
            let done = try enough(seen)
            played.over = find("result.next", in: seen) != nil || find("result.finish", in: seen) != nil || says("result.waitHost", seen)
            if done || played.over || played.turns >= turns { return played }

            if let back = find("online.awayBack", in: seen) {              // nobody has touched it for two turns
                tap(back)
            } else if let put = find("tray.put", in: seen) ?? find("tray.finishHand", in: seen) {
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
                    played.thrown.append(throwIt.words)
                }
            } else if let show = find("game.showOpening", in: seen) ?? find("game.showNewGroup", in: seen) {
                tap(show)
            } else if let deck = find("game.drawDeck", in: seen) ?? find("game.endHand", in: seen) {
                if !hints || says("coach.hintDeck", seen) || says("coach.deckOver", seen) {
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
    static let herMove = ["coach.discardPrompt", "coach.missingToOpen", "coach.missingOneToOpen", "coach.openMissingOne", "coach.missingToFinish",
                                  "coach.cannotOpenYet", "coach.layOffWait", "coach.layOffAvailable", "coach.lastCard", "coach.noHint",
                                  "online.timeLeft", "online.timeEnds"]       // nobody has touched it for a while: any touch gives more time

    /// As many cards can be seen as the line above them says: a drawn card has arrived in her hand.
    func everyCardIsThere() throws {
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
    func addToGroup(_ played: inout Played) throws {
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

    /// With a panel or a question in front, the table behind it is not read, or she would look for "close" among all her cards.
    func onlyThePanelIsRead(_ button: String = "common.close") throws {
        let panel = read()
        try check(panel.contains { matches($0, button) }, "VoiceOver does not read “\(Self.texts[button] ?? button)”: \(panel)")
        try check(!panel.contains { matches($0, "hand.title") }, "VoiceOver would also read the table behind the panel: \(panel)")
    }

    // MARK: Reading the screen

    /// Something on the screen: what it says and where it is.
    struct Item {
        let words: String
        let frame: CGRect
        let type: XCUIElement.ElementType
        var isButton: Bool { type == .button }
    }

    /// What VoiceOver reads (App/Debug/WhatIsRead.swift). `look` also finds what is hidden from it.
    func read() -> [String] {
        let teller = app.otherElements["what-is-read"]
        return teller.exists ? (teller.value as? String ?? "").components(separatedBy: "\n") : []
    }

    func look() -> [Item] {
        if app.state != .runningForeground { app.activate() }   // a tap has hit a message of the system
        guard let screen = try? app.snapshot() else { return [] }
        var items: [Item] = []
        func collect(_ element: XCUIElementSnapshot) {
            if !element.label.isEmpty || [.scrollView, .textField].contains(element.elementType) {
                items.append(Item(words: element.label, frame: element.frame, type: element.elementType))
            }
            for child in element.children { collect(child) }
        }
        collect(screen)
        return items
    }

    func matches(_ words: String, _ key: String, whole: Bool = false) -> Bool {
        guard let text = Self.texts[key] else { XCTFail("there is no text called \(key)"); return false }
        let filled = NSRegularExpression.escapedPattern(for: text).replacingOccurrences(of: #"%([0-9]+\\\$)?[@d]"#, with: ".+", options: .regularExpression)
        // "Masaya aç" is not what "Masaya açalım mı?" says.
        return words.range(of: whole ? "^\(filled)$" : filled + #"(?!\p{L})"#, options: .regularExpression) != nil
    }

    func says(_ key: String, _ items: [Item]) -> Bool { items.contains { matches($0.words, key) } }

    /// The button with exactly these words, or else one that has more to say ("Desteden çek. 71 kart kaldı"). What lies in front
    /// comes last: "Çık" in the question, not the one of the table behind it.
    func find(_ key: String, in items: [Item]) -> Item? {
        let buttons = items.filter { $0.isButton && matches($0.words, key) }
        let exact = buttons.filter { matches($0.words, key, whole: true) }
        return exact.last ?? buttons.last
    }

    func isCard(_ words: String) -> Bool {
        words == Self.texts["a11y.joker"] || ["suit.spades", "suit.hearts", "suit.clubs", "suit.diamonds"].contains { key in
            words.range(of: "^\(Self.texts[key]!) [^,.:]+$", options: [.regularExpression, .caseInsensitive]) != nil
        }
    }

    func isGroup(_ words: String) -> Bool {
        guard let colon = words.range(of: ": ") else { return false }
        return words[colon.upperBound...].components(separatedBy: ", ").allSatisfy(isCard)
    }

    /// The cards she holds, in the order they are read: row by row.
    func cards(_ items: [Item]) -> [Item] {
        let title = items.first { matches($0.words, "hand.title") }?.frame.maxY ?? 0
        let all = items.filter { isCard($0.words) && $0.frame.minY >= title - 1 }
        return all.sorted { abs($0.frame.minY - $1.frame.minY) > 30 ? $0.frame.minY < $1.frame.minY : $0.frame.minX < $1.frame.minX }
    }

    // MARK: Touching it

    func point(_ p: CGPoint) -> XCUICoordinate {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: p.x, dy: p.y))
    }

    /// `twice`: like somebody who taps everything twice, as with a mouse.
    func tap(_ item: Item, twice: Bool = false) {
        let place = point(CGPoint(x: item.frame.midX, y: item.frame.midY))
        if twice { place.doubleTap() } else { place.tap() }
    }

    /// Waits until the button is there and has stood still for a moment (what comes up by itself takes no touch at first), and
    /// presses it. Further down on a long page it rolls there.
    func press(_ key: String, within seconds: Double = 30, twice: Bool = false, line: UInt = #line) throws {
        let end = Date().addingTimeInterval(seconds)
        var before = CGRect.null, since = Date()
        while Date() < end {
            guard let item = find(key, in: look()) else { before = .null; pause(0.4); continue }
            if item.frame.midY > app.frame.maxY - 10 { app.swipeUp(velocity: .slow); continue }
            if item.frame != before { before = item.frame; since = Date() }
            else if Date().timeIntervalSince(since) > 0.8 { tap(item, twice: twice); pause(0.4); return }
            pause(0.2)
        }
        throw missing(key, line)
    }

    /// Types into the only line there is. Every letter has to arrive, and the button that goes with it stands below this line and may
    /// not be behind the keyboard.
    func fill(_ text: String, for key: String, _ shot: String) throws {
        func line(_ items: [Item]) -> Item? { items.last { $0.type == .textField } }
        guard let before = line(look()) else { throw Stuck(description: "there is no line to type in") }
        tap(before)
        pause(1)
        app.typeText(text)
        pause(1)
        picture(shot)
        let items = look(), keyboard = app.keyboards.firstMatch, edge = keyboard.exists ? keyboard.frame.minY : app.frame.maxY
        let there = app.textFields.firstMatch.value as? String ?? ""
        try check(there.lowercased() == text.lowercased(), "“\(text)” was typed, and the line says “\(there)”")
        guard let after = line(items), let button = find(key, in: items.filter({ $0.frame.minY >= after.frame.maxY })) else { throw missing(key, #line) }
        print("KEYBOARD: from \(edge) on, the line \(after.frame), the button \(button.frame)")
        try check(button.frame.maxY <= edge, "the button for “\(text)” is behind the keyboard")
    }

    func wait(_ key: String, within seconds: Double = 30, line: UInt = #line) throws {
        let end = Date().addingTimeInterval(seconds)
        while Date() < end { if says(key, look()) { return }; pause(0.4) }
        throw missing(key, line)
    }

    func missing(_ key: String, _ line: UInt) -> Stuck {
        picture("missing")
        return Stuck(description: "line \(line): “\(Self.texts[key] ?? key)” did not appear. On the screen: \(look().map(\.words))")
    }

    func pause(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    // MARK: Start and pictures

    /// `fresh`: as after the installation (App/Debug/ScreenshotMode.swift; Debug builds only).
    func open(fresh: Bool, with more: [String] = []) {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(tr)", "-AppleLocale", "tr_TR", "-tellsWhatIsRead"] + (fresh ? ["-fresh"] : []) + more
        app.launch()
    }

    /// The folder for the pictures of this test.
    var album: String { "pictures" }

    /// What can be seen as a file, and what VoiceOver says to it in the log.
    func picture(_ name: String) {
        pictures += 1
        let shot = XCUIScreen.main.screenshot()
        let file = String(format: "%02d-%@.jpg", pictures, name)
        print("READ \(file): \(read().joined(separator: " | "))")
        if let folder = ProcessInfo.processInfo.environment["PICTURES"], let jpeg = shot.image.jpegData(compressionQuality: 0.8) {
            let place = URL(fileURLWithPath: folder).appendingPathComponent(album)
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
    static let texts: [String: String] = {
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
