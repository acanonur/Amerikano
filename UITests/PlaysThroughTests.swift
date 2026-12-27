import XCTest

/// One person alone: the first day with the lesson, and a whole hand that follows every hint.
@MainActor
final class PlaysThroughTests: PlaysTheApp {
    override var album: String { name.contains("WholeHand") ? "hand" : name.contains("Keyboard") ? "keyboard" : "first-day" }

    /// Her name on the first page, below the sign-in buttons, and the code of a table: the button that goes with it stays in sight
    /// above the keyboard, also on the smallest phone.
    func testTheKeyboardHidesNothing() throws {
        open(fresh: true, with: ["-screenshot", "login", "-shotLang", "tr"])
        try wait("login.guest", within: 90)
        try fill("Nermin", for: "login.guest", "name")
        open(fresh: true, with: ["-screenshot", "online-menu", "-shotLang", "tr"])
        try press("online.joinRoom", within: 90)
        pause(1)
        try fill("pana7", for: "online.joinRoom", "code")
        try check(app.textFields.firstMatch.value as? String == "PANA7", "the code is not in capitals")
    }

    /// The first day: a guest, the whole lesson, three turns with a finger on the cards, out to the home screen and back,
    /// the app closed and opened again.
    func testLessonFirstTurnsAndComingBack() throws {
        open(fresh: true)
        try wait("login.guest", within: 90)
        try fill("Nermin", for: "login.guest", "first-page")
        try press("login.guest")
        picture("home")
        try press("home.rename")
        pause(1.5)
        app.typeText(" H")                                      // the field is ready to type in
        picture("rename")
        try press("common.ok")
        pause(1)
        try check(look().contains { $0.words.contains("Nermin H") }, "the new name is not on the home screen")
        try press("home.newGame")
        picture("new-game")
        try press("newgame.start")
        try playTheLesson()
        try wait("hand.title")
        try dragACard()
        try tapACardTwice()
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
        try press("game.exit", twice: true)                         // the second tap does not close the question again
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

    // MARK: A finger on the cards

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

    /// A card that is tapped twice is picked and stays picked. A tap later puts it down again.
    private func tapACardTwice() throws {
        guard let card = cards(look()).last else { throw Stuck(description: "she has no cards") }
        tap(card, twice: true)
        pause(0.8)
        picture("card-tapped-twice")
        try check(find("hand.moveLeft", in: look()) != nil, "a card that is tapped twice is put down again")
        tap(card)
        pause(0.8)
        try check(find("hand.moveLeft", in: look()) == nil, "a picked card cannot be put down")
    }
}
