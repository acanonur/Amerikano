import Foundation

public enum BotLevel: String, Codable, CaseIterable, Sendable {
    case easy, normal, hard
    public var title: String {
        switch self { case .easy: return "Kolay"; case .normal: return "Orta"; case .hard: return "Zor" }
    }
}

public struct PlayerState: Codable, Identifiable, Sendable {
    public var id: Int                // koltuk numarası
    public var name: String
    public var uid: String?           // hesap kimliği (online)
    public var isBot: Bool
    public var botLevel: BotLevel
    public var hand: [Card] = []
    public var opened = false
    public var openedTurn = 0
    public var turnsTaken = 0
    public var claimsUsed = 0
    public var frozenJokers: [Int] = []
    public var totalScore = 0
    public var handsWon = 0
    public var handScores: [Int] = []
    /// Online: this person ran out of time twice in a row, so the computer plays their seat until they say they are
    /// back. Optional so that games saved before this existed still load.
    public var away: Bool? = nil
    public var isAway: Bool { away == true }

    public init(id: Int, name: String, uid: String? = nil, isBot: Bool, botLevel: BotLevel = .normal) {
        self.id = id; self.name = name; self.uid = uid; self.isBot = isBot; self.botLevel = botLevel
    }
}

public enum Phase: String, Codable, Sendable { case draw, play, handOver, gameOver }

public struct HandResult: Codable, Sendable {
    public var winnerSeat: Int?
    public var points: [Int]
    public var multiplier: Int
    public var reason: String
    public var remainingHands: [[Card]]
}

public enum GameError: Error, LocalizedError, Equatable {
    case notYourTurn, wrongPhase, invalidCard, cannotOpenYet, invalidOpening(String)
    case cannotLayOff(String), claimNotAllowed(String), deckEmpty, frozenJoker

    public var errorDescription: String? {
        switch self {
        case .notYourTurn: return "Sıra sende değil."
        case .wrongPhase: return "Şu an bu hamle yapılamaz."
        case .invalidCard: return "Geçersiz kart."
        case .cannotOpenYet: return "İlk turda açılamaz."
        case .invalidOpening(let m): return m
        case .cannotLayOff(let m): return m
        case .claimNotAllowed(let m): return m
        case .deckEmpty: return "Çekilecek kart kalmadı."
        case .frozenJoker: return "Alınan joker bir tur beklemeli."
        }
    }
}

public enum Action: Codable, Sendable, Equatable {
    case drawDeck
    case drawDiscard
    case claim                                   // ortadan al
    case open(groups: [[Int]], discard: Int?)    // kart id'leri; discard sadece arabitişte
    case layOff(card: Int, meld: Int, option: LayOffOption)
    case discard(card: Int)
    case nextHand
    case moreTime                                // online: ask the host for 60 more seconds (handled by the session, not the engine)
    case leaveTable                              // online: this person leaves; the computer takes the seat (session, not engine)
    case imBack                                  // online: this person was away and wants to play again (session, not engine)
}

public struct GameState: Codable, Sendable {
    public var config: RuleConfig
    public var contracts: [Contract]
    public var handIndex = 0
    public var dealer = 0
    public var current = 0
    public var phase: Phase = .draw
    public var players: [PlayerState]
    public var deck: [Card] = []
    public var discard: [Card] = []
    public var melds: [Meld] = []
    public var nextMeldID = 1
    public var lastDiscardBy: Int? = nil
    public var discardFresh = false
    public var lastResult: HandResult? = nil
    public var lastCardWasJoker = false
    public var lastWinnerSeat: Int? = nil
    public var reshuffles = 0
    public var log: [String] = []
    public var eventSeq = 0
    /// Set when the game was created with a seed: every deal is then reproducible.
    public var seed: UInt64? = nil
    /// Online only: when the current player's time runs out. Set by the host session, shown to everyone.
    public var turnDeadline: Date? = nil

    public var contract: Contract { contracts[min(handIndex, contracts.count - 1)] }
    public var handCount: Int { contracts.count }

    // MARK: Kurulum

    public init(players: [PlayerState], config: RuleConfig) {
        self.init(players: players, config: config, seedValue: nil)
    }

    /// Provably reproducible deals: the same seed always gives the same hands, in every hand of the game.
    public init(players: [PlayerState], config: RuleConfig, seed: UInt64) {
        self.init(players: players, config: config, seedValue: seed)
    }

    private init(players: [PlayerState], config: RuleConfig, seedValue: UInt64?) {
        self.config = config
        self.players = players
        self.seed = seedValue
        var hands = RuleSets.find(config.ruleSetId).hands
        if config.handOrder == .random {
            let last = hands.last(where: { $0.goOutFromHand })
            var rest = hands.filter { $0.id != last?.id }
            if let seedValue { var rng = SeededRNG(seed: seedValue ^ 0xA5A5_A5A5); rest.shuffle(using: &rng) } else { rest.shuffle() }
            hands = rest + (last.map { [$0] } ?? [])
        }
        self.contracts = hands
        startHand()
    }

    /// A hand with nothing dealt yet (used by `scripted`).
    private init(emptyPlayers players: [PlayerState], config: RuleConfig) {
        self.config = config
        self.players = players
        self.contracts = RuleSets.find(config.ruleSetId).hands
    }

    /// A fully specified deal for tutorials and tests. `deck` and `discard` are piles whose LAST card is the top.
    public static func scripted(players: [PlayerState], config: RuleConfig,
                                hands: [[Card]], deck: [Card], discard: [Card],
                                contractIndex: Int) -> GameState {
        var s = GameState(emptyPlayers: players, config: config)
        s.handIndex = min(max(contractIndex, 0), s.contracts.count - 1)
        s.dealer = players.count - 1
        for i in s.players.indices { s.players[i].hand = i < hands.count ? hands[i] : [] }
        s.deck = deck
        s.discard = discard
        s.current = 0
        s.phase = .draw
        s.addLog("El \(s.handIndex + 1): \(s.contract.name)")
        return s
    }

    public mutating func startHand() {
        if let seed {
            var rng = SeededRNG(seed: seed &+ UInt64(handIndex) &* 0x9E37_79B9_7F4A_7C15)
            startHand(using: &rng)
        } else {
            var rng = SystemRandomNumberGenerator()
            startHand(using: &rng)
        }
    }

    private mutating func startHand<R: RandomNumberGenerator>(using rng: inout R) {
        var d = Card.makeDeck(decks: config.decks, jokers: config.jokers)
        d.shuffle(using: &rng)
        deck = d
        discard = []
        melds = []
        nextMeldID = 1
        lastResult = nil
        lastCardWasJoker = false
        reshuffles = 0
        dealer = handIndex % players.count
        for i in players.indices {
            players[i].hand = []
            players[i].opened = false
            players[i].openedTurn = 0
            players[i].turnsTaken = 0
            players[i].claimsUsed = 0
            players[i].frozenJokers = []
        }
        for _ in 0..<config.cardsPerPlayer {
            for i in players.indices { players[i].hand.append(deck.removeLast()) }
        }
        discard.append(deck.removeLast())
        lastDiscardBy = nil
        discardFresh = false
        current = (dealer + 1) % players.count
        phase = .draw
        turnDeadline = nil
        addLog("El \(handIndex + 1): \(contract.name)")
    }

    mutating func addLog(_ s: String) {
        log.append(s)
        if log.count > 40 { log.removeFirst(log.count - 40) }
        eventSeq += 1
    }

    // MARK: Görünüm

    /// Başkalarının elini ve desteyi gizler.
    public func redacted(for seat: Int) -> GameState {
        var s = self
        for i in s.players.indices where i != seat {
            s.players[i].hand = Array(repeating: .hidden, count: players[i].hand.count)
        }
        s.deck = Array(repeating: .hidden, count: deck.count)
        return s
    }

    public func canOpenNow(seat: Int) -> Bool {
        let p = players[seat]
        return !p.opened && (!config.noOpenOnFirstRound || p.turnsTaken >= 2)
    }

    public func canLayOff(seat: Int) -> Bool {
        let p = players[seat]
        return p.opened && p.turnsTaken >= p.openedTurn + config.layOffDelayTurns
    }

    /// Sıralama: en düşük puan, sonra çok el kazanan, sonra son eli bitiren.
    public var standings: [PlayerState] {
        players.sorted {
            if $0.totalScore != $1.totalScore { return $0.totalScore < $1.totalScore }
            if $0.handsWon != $1.handsWon { return $0.handsWon > $1.handsWon }
            return $0.id == lastWinnerSeat && $1.id != lastWinnerSeat
        }
    }

    public func claimEligibleSeats() -> [Int] {
        guard phase == .draw, discardFresh, !discard.isEmpty else { return [] }
        return players.indices.filter { $0 != current && $0 != lastDiscardBy && players[$0].claimsUsed < config.outOfTurnPickLimit }
    }
}

/// SplitMix64: small, fast and fully deterministic.
public struct SeededRNG: RandomNumberGenerator, Sendable {
    private var state: UInt64
    public init(seed: UInt64) { state = seed }
    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
