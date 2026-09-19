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

    public var contract: Contract { contracts[min(handIndex, contracts.count - 1)] }
    public var handCount: Int { contracts.count }

    // MARK: Kurulum

    public init(players: [PlayerState], config: RuleConfig) {
        self.config = config
        self.players = players
        var hands = RuleSets.find(config.ruleSetId).hands
        if config.handOrder == .random {
            let last = hands.last(where: { $0.goOutFromHand })
            var rest = hands.filter { $0.id != last?.id }
            rest.shuffle()
            hands = rest + (last.map { [$0] } ?? [])
        }
        self.contracts = hands
        startHand()
    }

    public mutating func startHand() {
        var d = Card.makeDeck(decks: config.decks, jokers: config.jokers)
        d.shuffle()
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
