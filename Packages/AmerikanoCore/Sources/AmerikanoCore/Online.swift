import Foundation

// Online play, the parts that do not need Firebase or a screen. Keeping them here means they are covered by
// `swift test` and the app only has to wire them up.

/// How a table of strangers (or friends) is put together and when it starts.
public enum LobbyPolicy {
    public static let minPlayers = 3
    public static let maxPlayers = 5

    /// A random table always has four seats; computers fill the ones nobody took.
    public static let quickTableSize = 4
    /// A random table starts this long after it was opened, with computers in every empty seat...
    public static let quickWait: TimeInterval = 20
    /// ...but when somebody joins, at least this much time is left, so the newcomer is not rushed into a game
    /// against computers before anyone else can arrive.
    public static let quickWaitAfterJoin: TimeInterval = 10

    /// When a table that was opened at `opened` starts if nobody else joins.
    public static func quickStartDate(opened: Date) -> Date { opened.addingTimeInterval(quickWait) }

    /// The start time after somebody joined at `now`: never earlier than it was, never less than
    /// `quickWaitAfterJoin` away.
    public static func startDate(afterJoinAt now: Date, current: Date) -> Date {
        max(current, now.addingTimeInterval(quickWaitAfterJoin))
    }

    /// A random table starts when every seat is taken by a person, or when the waiting time is over.
    public static func shouldStart(now: Date, startsAt: Date, humans: Int, tableSize: Int) -> Bool {
        humans >= tableSize || now >= startsAt
    }

    /// Computers needed so that a table of `tableSize` seats is full (and has at least the minimum number of players).
    public static func botsNeeded(humans: Int, tableSize: Int) -> Int {
        max(0, max(tableSize, minPlayers) - humans)
    }

    /// How many computers the host can choose for `humans` people: the table must end up with 3 to 5 players.
    /// One person alone can pick 2, 3 or 4; two people 1, 2 or 3; three people 0, 1 or 2.
    public static func botOptions(humans: Int) -> [Int] {
        guard humans >= 1, humans <= maxPlayers else { return [] }
        return (0..<maxPlayers).filter { (minPlayers...maxPlayers).contains(humans + $0) }
    }

    /// The number of seats of a table with `humans` people and `bots` computers, kept within 3 to 5.
    public static func tableSize(humans: Int, bots: Int) -> Int {
        min(maxPlayers, max(minPlayers, humans + max(0, bots)))
    }

    /// The code of a table is five of these. No I, O, 0 and 1: they are easily mixed up.
    public static let codeLetters = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

    /// The code of a table out of what was typed or pasted. Messengers copy a whole message, so it may be a word of the invitation
    /// ("Bir El Daha’da masama katıl! Kod: PANA7").
    public static func tableCode(from typed: String) -> String {
        let words = typed.split(whereSeparator: \.isWhitespace)
        if let code = words.last(where: { $0.count == 5 && $0.allSatisfy(codeLetters.contains) }) { return String(code) }
        return String(typed.filter { $0.isLetter || $0.isNumber }.uppercased().prefix(8))
    }

    public static let botNamePool = ["Ayşe", "Mehmet", "Zeynep", "Kemal", "Elif", "Burak", "Selin", "Can"]

    /// `count` computer names that nobody at the table already has. When the pool runs out the names are numbered.
    public static func botNames(count: Int, avoiding used: [String], pool: [String] = botNamePool.shuffled()) -> [String] {
        guard count > 0 else { return [] }
        var taken = Set(used)
        var result: [String] = []
        for name in pool where result.count < count {
            if taken.insert(name).inserted { result.append(name) }
        }
        var n = 1
        while result.count < count {
            let name = "Bot \(n)"
            n += 1
            if taken.insert(name).inserted { result.append(name) }
        }
        return result
    }

    /// Seconds a person at an online table has to say whether they want the thrown card. Offline there is no clock.
    public static let claimWindow: TimeInterval = 8

    /// Hands of a game between strangers: short, so that people stay until the end.
    public static let quickHands = 4

    /// The rules of a random table.
    public static var quickConfig: RuleConfig {
        var c = RuleConfig()
        c.handsToPlay = quickHands
        return c
    }

    // MARK: Turn clock

    /// Seconds a person may take for a turn: shorter at a table of strangers, where the others should not wait long.
    public static func turnLimit(quick: Bool) -> TimeInterval { quick ? 90 : 180 }
    /// After a turn ran out of time the next one is short, because the person is probably gone. With their first move they get the
    /// rest of the normal time.
    public static let turnLimitAfterMiss: TimeInterval = 30
    /// What "more time" adds, and how often in one turn.
    public static let extraTime: TimeInterval = 60
    public static let extensions = 2

    /// The time allowed for a turn of a person who has already missed `missedTurns` turns in a row.
    public static func turnLimit(quick: Bool, missedTurns: Int) -> TimeInterval {
        let base = turnLimit(quick: quick)
        return missedTurns > 0 ? min(base, turnLimitAfterMiss) : base
    }
}

/// Remembers, for every seat, how many turns in a row ran out of time. After `autopilotAfter` the computer plays
/// the seat until the person is back. Lives on the host only; nothing here is sent to anybody.
public struct AwayTracker: Equatable, Sendable {
    public static let autopilotAfter = 2

    private var missed: [Int: Int] = [:]

    public init() {}

    public func missedTurns(_ seat: Int) -> Int { missed[seat] ?? 0 }

    /// A turn of this seat ran out of time. Returns true when the seat should now go on autopilot.
    @discardableResult
    public mutating func timedOut(_ seat: Int) -> Bool {
        let count = (missed[seat] ?? 0) + 1
        missed[seat] = count
        return count >= Self.autopilotAfter
    }

    /// The person did something (or said they are back).
    public mutating func acted(_ seat: Int) { missed[seat] = nil }
}

/// The clock of her own turn, as her phone watches it. Nobody who is doing something is hurried: the phone then asks for more time
/// by itself. Only somebody who does nothing is reminded, in steps of ten seconds. Must match `TurnWatch` in Kotlin.
public struct TurnWatch: Equatable, Sendable {
    public enum Step: Equatable, Sendable {
        /// Nothing to do for so many seconds.
        case wait(TimeInterval)
        /// She is busy: ask the referee for more time, once.
        case ask
        /// She does nothing: say how many seconds are left. After `wait` seconds that is no longer true.
        case remind(seconds: Int, wait: TimeInterval)
    }

    /// From here on she is reminded. A turn after a missed one has only 30 seconds: she first reads that it is her turn.
    static let warning: TimeInterval = 30, warningToDraw: TimeInterval = 20

    private var turn = ""
    private var asked = 0
    private var askedAt: TimeInterval?
    private var busyUntil: TimeInterval?
    /// How wrong this phone's clock is, when that can be seen.
    private var wrong: TimeInterval = 0

    public init() {}

    /// She can still get more time in this turn.
    public var canAsk: Bool { asked < LobbyPolicy.extensions }

    /// She did something. Whoever looks at the tray or at a panel does not touch anything for a while (`reading`).
    public mutating func touched(at now: TimeInterval, reading: Bool = false) {
        busyUntil = max(busyUntil ?? 0, now + (reading ? 60 : 20))
    }

    /// What to do now. `turn` names the turn, `full` is the longest time a turn can begin with at this table.
    public mutating func step(turn: String, deadline: TimeInterval, full: TimeInterval, drawing: Bool, now: TimeInterval) -> Step {
        if turn != self.turn {
            let left = deadline - now
            // A turn that has just begun has some time left, and never more than `full`: or else this phone's clock is wrong.
            self = TurnWatch()
            self.turn = turn
            wrong = left > 0 && left < full + 5 ? 0 : left - full
        }
        let left = deadline - now - wrong, limit = drawing ? Self.warningToDraw : Self.warning
        if left > limit { return .wait(left - limit) }
        if let askedAt, now < askedAt + 8 { return .wait(askedAt + 8 - now) }          // the answer is on its way
        if canAsk, let busyUntil, now <= busyUntil {
            asked += 1
            askedAt = now
            return .ask
        }
        let tens = max(1, (left / 10).rounded(.up))                   // when the time is over, the referee's answer is already on its way
        return .remind(seconds: Int(tens) * 10, wait: left > 0 ? left - (tens - 1) * 10 : 10)
    }
}

extension GameState {
    /// Another turn, another name.
    public var turnName: String { "\(handIndex)-\(current)-\(players[current].turnsTaken - (phase == .play ? 1 : 0))" }

    /// A person left the table: the computer takes the seat, with their name, and plays on. Their account is
    /// detached, so nothing they send afterwards is accepted for this seat.
    public mutating func replaceWithBot(seat: Int, level: BotLevel = .normal) {
        guard players.indices.contains(seat), !players[seat].isBot else { return }
        players[seat].isBot = true
        players[seat].botLevel = level
        players[seat].uid = nil
        players[seat].away = nil
        addLog("\(players[seat].name) masadan ayrıldı, bilgisayar devam ediyor")
    }

    /// Marks a seat as away (the computer plays it) or back (the person plays it again). Computers cannot be away.
    public mutating func setAway(_ seat: Int, _ away: Bool) {
        guard players.indices.contains(seat), !players[seat].isBot, players[seat].isAway != away else { return }
        players[seat].away = away ? true : nil
        addLog(away ? "\(players[seat].name) uzakta, bilgisayar oynuyor" : "\(players[seat].name) döndü")
    }
}

extension GameState {
    /// The host's answer when a person's time runs out: the draw and one discard are played for them (never an
    /// opening or a lay-off), and the second miss in a row puts the seat on autopilot until the person is back.
    /// Does nothing (and returns false) when it is not a person's turn.
    @discardableResult
    public mutating func playTimeout(seat: Int, tracker: inout AwayTracker) -> Bool {
        guard players.indices.contains(seat), !players[seat].isBot, current == seat,
              phase == .draw || phase == .play else { return false }
        if tracker.timedOut(seat) { setAway(seat, true) }
        var played = false
        for _ in 0..<2 {   // at most the draw and the discard
            guard current == seat, let action = Bot.timeoutAction(state: self, seat: seat) else { break }
            do { try apply(action, by: seat); played = true } catch { break }
        }
        return played
    }
}

extension Bot {
    /// What the host plays for a person whose time ran out: the draw from the deck and then the card the computer
    /// would throw away. Never an opening or a lay-off, so somebody who was only slow does not lose cards to a bad
    /// move. Nil when there is nothing to play.
    public static func timeoutAction(state: GameState, seat: Int) -> Action? {
        guard state.players.indices.contains(seat), state.current == seat else { return nil }
        switch state.phase {
        case .draw:
            return .drawDeck
        case .play:
            guard !state.players[seat].hand.isEmpty else { return nil }
            return .discard(card: chooseDiscard(state, seat))
        case .handOver, .gameOver:
            return nil
        }
    }
}

/// Names are the only thing strangers can show each other at a table. Rude ones are not shown (the apps put
/// "Player 2" there), so nobody meets them, whatever app or version the other person uses. Reporting and blocking
/// take care of what a word list cannot know.
public enum NameRules {
    /// Bad wherever they stand in a word, and bad only as a word of their own (many real names contain these).
    private static let anywhere = ["orospu", "orosbu", "siktir", "sikerim", "sikey", "sikis", "sikik", "yarrak", "amcik", "gotveren",
                                   "pezevenk", "fuck", "nigger", "nigga", "faggot", "asshole"]
    private static let alone: Set<String> = ["sik", "got", "pic", "pust", "amk", "aq", "ibne", "gavat", "kavat", "kaltak", "kahpe", "surtuk",
                                             "fahise", "yarak", "cunt", "bitch", "whore", "slut", "shit", "pussy", "porn", "porno", "penis",
                                             "vagina", "vajina", "rape", "rapist", "hitler", "nazi"]
    private static let lookalikes: [Unicode.Scalar: Unicode.Scalar] = ["ı": "i", "0": "o", "1": "i", "3": "e", "4": "a", "5": "s", "@": "a", "$": "s", "!": "i"]

    public static func isPolite(_ name: String) -> Bool {
        // "S1KTİR" is read as "siktir": plain letters, no accents, no capitals, digits as the letters they stand for.
        let marks: Set<Unicode.GeneralCategory> = [.nonspacingMark, .format]
        let letters = name.decomposedStringWithCompatibilityMapping.unicodeScalars.filter { !marks.contains($0.properties.generalCategory) }
        let plain = String(String.UnicodeScalarView(letters)).lowercased().unicodeScalars.map { lookalikes[$0] ?? $0 }
        let words = String(String.UnicodeScalarView(plain)).split { !($0.isASCII && $0.isLetter) }.map { String($0) }
        return !words.contains { word in alone.contains(word) || anywhere.contains { word.contains($0) } }
    }

    /// What people at a table see of a name that comes from an Apple or Google account: the first name. At a table of
    /// strangers the family name is nobody's business. Titles ("Dr.") are skipped, an initial ("J.") is not;
    /// empty when there is nothing to show.
    public static func firstName(_ full: String) -> String {
        let words = full.split(whereSeparator: \.isWhitespace).map(String.init)
        return words.first { !($0.count > 2 && $0.hasSuffix(".")) && $0.contains(where: \.isLetter) } ?? ""
    }
}
