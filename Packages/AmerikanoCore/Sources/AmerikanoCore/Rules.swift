import Foundation

public enum GroupKind: String, Codable, Sendable { case set, run, pair }

public struct Requirement: Codable, Hashable, Sendable {
    public var kind: GroupKind
    public var size: Int
    public var count: Int
    public init(_ kind: GroupKind, _ size: Int, _ count: Int = 1) {
        self.kind = kind; self.size = size; self.count = count
    }
}

public struct Contract: Codable, Hashable, Identifiable, Sendable {
    public var id: Int
    public var name: String
    public var requirements: [Requirement]
    /// Arabitiş: tüm eli tek hamlede açıp bitirmek.
    public var goOutFromHand: Bool

    public init(id: Int, name: String? = nil, _ reqs: [Requirement], goOut: Bool = false) {
        self.id = id
        self.requirements = reqs
        self.goOutFromHand = goOut
        self.name = name ?? Contract.autoName(reqs)
    }

    /// Her gereksinim tek tek (count açılmış).
    public var expanded: [(kind: GroupKind, size: Int)] {
        requirements.flatMap { r in Array(repeating: (r.kind, r.kind == .pair ? 2 : r.size), count: r.count) }
    }

    /// Three sets of four: nothing can be added to full sets, and the one card that is left makes no group. Nobody could
    /// ever finish this hand, so whoever opens first wins it.
    public var firstToOpenWins: Bool {
        !goOutFromHand && requirements.allSatisfy { $0.kind == .set && $0.size == 4 } && requirements.reduce(0) { $0 + $1.count } == 3
    }

    static func autoName(_ reqs: [Requirement]) -> String {
        let nums = ["", "Bir", "İki", "Üç", "Dört", "Beş", "Altı", "Yedi", "Sekiz"]
        let sizes = ["", "", "", "üçlü", "dörtlü", "beşli", "altılı", "yedili", "sekizli"]
        return reqs.map { r -> String in
            let n = nums[min(r.count, 8)]
            switch r.kind {
            case .pair: return "\(n) çift"
            case .set: return "\(n) \(sizes[r.size]) küt"
            case .run: return "\(n) \(sizes[r.size]) seri"
            }
        }.joined(separator: " + ")
    }
}

public struct RuleSet: Codable, Identifiable, Sendable {
    public var id: String
    public var name: String
    public var hands: [Contract]
}

public enum HandOrder: String, Codable, Sendable { case sequential, random }

/// Bölüm 9'daki ayarlanabilir parametreler (chip/kasa hariç).
public struct RuleConfig: Codable, Sendable, Equatable {
    public var ruleSetId = "kolay-set-16"
    public var handOrder: HandOrder = .sequential
    public var decks = 2
    public var jokers = 2
    public var cardsPerPlayer = 13
    public var noOpenOnFirstRound = true
    public var jokerInFirstMeld = false
    /// Arabitişte joker serbest (aksi halde elden bitmek neredeyse imkânsız).
    public var jokerInGoOut = true
    public var jokerInPairs = false
    public var jokerSwap = true
    public var jokerSwapWaitTurns = 1
    public var layOffDelayTurns = 1
    public var setAllowDuplicateSuit = false
    public var outOfTurnPickLimit = 4
    public var outOfTurnPickExtraCard = true
    public var notOpenedPenalty = 100
    public var doubleIfNobodyOpened = true
    public var doubleIfJokerFinish = true
    public var doubleIfGoOutFromHand = true
    /// After opening the contract a player may lay down further sets and runs on later turns, jokers included
    /// (the usual Amerikano rule: only the FIRST opening is limited to the contract).
    public var newGroupsAfterOpening = true
    /// How many hands a game has. Nil = every hand of the list; a smaller number picks hands spread evenly over
    /// the list, always with the first and the last one (see `RuleSets.schedule`).
    public var handsToPlay: Int? = nil

    public init() {}

    /// Tolerant on purpose: a saved game or a room written by another version of the app may lack newer options
    /// (or carry unknown ones). Whatever is missing gets its default.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = RuleConfig()
        ruleSetId = try c.decodeIfPresent(String.self, forKey: .ruleSetId) ?? d.ruleSetId
        handOrder = try c.decodeIfPresent(HandOrder.self, forKey: .handOrder) ?? d.handOrder
        decks = try c.decodeIfPresent(Int.self, forKey: .decks) ?? d.decks
        jokers = try c.decodeIfPresent(Int.self, forKey: .jokers) ?? d.jokers
        cardsPerPlayer = try c.decodeIfPresent(Int.self, forKey: .cardsPerPlayer) ?? d.cardsPerPlayer
        noOpenOnFirstRound = try c.decodeIfPresent(Bool.self, forKey: .noOpenOnFirstRound) ?? d.noOpenOnFirstRound
        jokerInFirstMeld = try c.decodeIfPresent(Bool.self, forKey: .jokerInFirstMeld) ?? d.jokerInFirstMeld
        jokerInGoOut = try c.decodeIfPresent(Bool.self, forKey: .jokerInGoOut) ?? d.jokerInGoOut
        jokerInPairs = try c.decodeIfPresent(Bool.self, forKey: .jokerInPairs) ?? d.jokerInPairs
        jokerSwap = try c.decodeIfPresent(Bool.self, forKey: .jokerSwap) ?? d.jokerSwap
        jokerSwapWaitTurns = try c.decodeIfPresent(Int.self, forKey: .jokerSwapWaitTurns) ?? d.jokerSwapWaitTurns
        layOffDelayTurns = try c.decodeIfPresent(Int.self, forKey: .layOffDelayTurns) ?? d.layOffDelayTurns
        setAllowDuplicateSuit = try c.decodeIfPresent(Bool.self, forKey: .setAllowDuplicateSuit) ?? d.setAllowDuplicateSuit
        outOfTurnPickLimit = try c.decodeIfPresent(Int.self, forKey: .outOfTurnPickLimit) ?? d.outOfTurnPickLimit
        outOfTurnPickExtraCard = try c.decodeIfPresent(Bool.self, forKey: .outOfTurnPickExtraCard) ?? d.outOfTurnPickExtraCard
        notOpenedPenalty = try c.decodeIfPresent(Int.self, forKey: .notOpenedPenalty) ?? d.notOpenedPenalty
        doubleIfNobodyOpened = try c.decodeIfPresent(Bool.self, forKey: .doubleIfNobodyOpened) ?? d.doubleIfNobodyOpened
        doubleIfJokerFinish = try c.decodeIfPresent(Bool.self, forKey: .doubleIfJokerFinish) ?? d.doubleIfJokerFinish
        doubleIfGoOutFromHand = try c.decodeIfPresent(Bool.self, forKey: .doubleIfGoOutFromHand) ?? d.doubleIfGoOutFromHand
        newGroupsAfterOpening = try c.decodeIfPresent(Bool.self, forKey: .newGroupsAfterOpening) ?? d.newGroupsAfterOpening
        handsToPlay = try c.decodeIfPresent(Int.self, forKey: .handsToPlay)
    }
}

public enum RuleSets {
    private static func c(_ id: Int, _ reqs: Requirement..., name: String? = nil, goOut: Bool = false) -> Contract {
        Contract(id: id, name: name, reqs, goOut: goOut)
    }
    private static let set3 = Requirement(.set, 3), run3 = Requirement(.run, 3)
    private static let set4 = Requirement(.set, 4), run4 = Requirement(.run, 4)

    /// 6.1 Klasik 13 el
    public static let klasik13 = RuleSet(id: "klasik-13", name: "Klasik (13 el)", hands: [
        c(1, set3), c(2, run3), c(3, run3, set3), c(4, Requirement(.set, 3, 2)),
        c(5, Requirement(.run, 3, 2)), c(6, set3, run3), c(7, set4), c(8, run4),
        c(9, set4, run4), c(10, Requirement(.set, 4, 2)), c(11, Requirement(.run, 4, 2)),
        c(12, set4, run4), c(13, Requirement(.run, 5), name: "Beşli seri + elden bitiş", goOut: true),
    ])

    /// 6.2 Kolay set (16 el)
    public static let kolay16 = RuleSet(id: "kolay-set-16", name: "Kolay Set (16 el)", hands: [
        c(1, set3, run3), c(2, set4, run3), c(3, run4, set3),
        c(4, Requirement(.set, 3, 2)), c(5, Requirement(.run, 3, 2)),
        c(6, set4), c(7, run4), c(8, set4, run4),
        c(9, Requirement(.set, 4, 2)), c(10, Requirement(.run, 4, 2)),
        c(11, Requirement(.run, 3, 3)), c(12, Requirement(.set, 3, 3)),
        c(13, Requirement(.run, 6), name: "Altılama"),
        c(14, Requirement(.run, 3, 2), Requirement(.set, 3, 2), name: "Cazip"),
        c(15, Requirement(.pair, 2, 4)),
        c(16, name: "Arabitiş", goOut: true),
    ])

    /// 6.3 Zor set seviye 1 (14 el)
    public static let zor1 = RuleSet(id: "zor-set-1", name: "Zor Set 1 (14 el)", hands: [
        c(1, Requirement(.pair, 2, 5)), c(2, Requirement(.pair, 2, 6)), c(3, Requirement(.pair, 2, 7)),
        c(4, Requirement(.set, 4, 3)), c(5, Requirement(.run, 4, 3)), c(6, Requirement(.run, 5, 2)),
        c(7, Requirement(.run, 7)), c(8, Requirement(.run, 8)), c(9, set4, run4),
        c(10, Requirement(.run, 6), set4), c(11, Requirement(.set, 3, 4)), c(12, Requirement(.run, 3, 4)),
        c(13, Requirement(.run, 3, 2), Requirement(.set, 3, 2), name: "Cazip"),
        c(14, name: "Arabitiş", goOut: true),
    ])

    /// 6.4 Zor set seviye 2 (17 el)
    public static let zor2 = RuleSet(id: "zor-set-2", name: "Zor Set 2 (17 el)", hands: [
        c(1, Requirement(.pair, 2, 6)), c(2, Requirement(.pair, 2, 4), run3),
        c(3, Requirement(.set, 4, 2), run4), c(4, Requirement(.run, 4, 2), set4),
        c(5, Requirement(.run, 3, 2), Requirement(.set, 3, 2), name: "Cazip"),
        c(6, Requirement(.run, 6), set4), c(7, Requirement(.run, 5, 2)),
        c(8, Requirement(.set, 4, 2)), c(9, Requirement(.run, 4, 2)),
        c(10, Requirement(.set, 4, 3)), c(11, Requirement(.run, 4, 3)),
        c(12, Requirement(.run, 7)), c(13, Requirement(.run, 8), set3),
        c(14, set4, run4), c(15, Requirement(.run, 3, 3), set3),
        c(16, Requirement(.set, 3, 3), run3), c(17, name: "Arabitiş", goOut: true),
    ])

    public static let all: [RuleSet] = [kolay16, klasik13, zor1, zor2]
    public static func find(_ id: String) -> RuleSet { all.first { $0.id == id } ?? kolay16 }

    /// The hands of one game, in list order. A short game takes hands spread evenly over the whole list, so it still
    /// starts easy, gets harder and ends with the final hand of the list.
    public static func schedule(_ config: RuleConfig) -> [Contract] {
        let hands = find(config.ruleSetId).hands
        guard let wanted = config.handsToPlay, wanted >= 1, wanted < hands.count else { return hands }
        guard wanted > 1 else { return [hands[0]] }
        let last = hands.count - 1, gaps = wanted - 1
        return (0..<wanted).map { hands[(2 * $0 * last + gaps) / (2 * gaps)] }   // rounds to the nearest hand
    }
}
