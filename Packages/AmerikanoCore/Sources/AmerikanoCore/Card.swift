import Foundation

public enum Suit: Int, Codable, CaseIterable, Sendable {
    case spades, hearts, diamonds, clubs

    public var symbol: String {
        switch self {
        case .spades: return "♠"
        case .hearts: return "♥"
        case .diamonds: return "♦"
        case .clubs: return "♣"
        }
    }
    public var isRed: Bool { self == .hearts || self == .diamonds }
}

/// rank: 1 = As, 2...10, 11 = Vale, 12 = Kız, 13 = Papaz, 0 = Joker, -1 = gizli kart.
public struct Card: Codable, Hashable, Identifiable, Sendable {
    public let id: Int
    public let suit: Suit?
    public let rank: Int

    public init(id: Int, suit: Suit?, rank: Int) {
        self.id = id; self.suit = suit; self.rank = rank
    }

    public static let hidden = Card(id: -1, suit: nil, rank: -1)

    public var isJoker: Bool { rank == 0 }
    public var isHidden: Bool { rank == -1 }

    /// Ceza puanı (Bölüm 8.1).
    public var penalty: Int {
        switch rank {
        case 0: return 25
        case 1: return 11
        case 11, 12, 13: return 10
        case 2...10: return rank
        default: return 0
        }
    }

    public var rankLabel: String {
        switch rank {
        case 0: return "🃏"
        case 1: return "A"
        case 11: return "J"
        case 12: return "Q"
        case 13: return "K"
        case -1: return "?"
        default: return String(rank)
        }
    }

    public var label: String { isJoker ? "Joker" : rankLabel + (suit?.symbol ?? "") }

    /// Seri içindeki konumu (As düşük = 1, yüksek = 14).
    func matches(position: Int) -> Bool {
        if rank == 1 { return position == 1 || position == 14 }
        return rank == position
    }

    public static func makeDeck(decks: Int, jokers: Int) -> [Card] {
        var cards: [Card] = []
        var id = 0
        for _ in 0..<decks {
            for suit in Suit.allCases {
                for rank in 1...13 {
                    cards.append(Card(id: id, suit: suit, rank: rank)); id += 1
                }
            }
        }
        for _ in 0..<jokers {
            cards.append(Card(id: id, suit: nil, rank: 0)); id += 1
        }
        return cards
    }
}
