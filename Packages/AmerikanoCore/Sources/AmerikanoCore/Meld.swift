import Foundation

public enum LayOffOption: Codable, Hashable, Sendable {
    case runLow          // seriyi başa uzat
    case runHigh         // seriyi sona uzat
    case setAdd          // küte ekle (çifte eklenince çift küt olur)
    case swap(joker: Int) // jokerin yerine gerçek kart koy, jokeri al
}

/// Masaya açılmış bir grup.
public struct Meld: Codable, Identifiable, Hashable, Sendable {
    public var id: Int
    public var owner: Int
    public var kind: GroupKind
    /// Seri: konum sırasıyla (low, low+1, ...). Küt/çift: sırasız.
    public var cards: [Card]
    public var suit: Suit?   // seri
    public var low: Int      // seri başlangıç konumu (1...14, As yüksek = 14)
    public var rank: Int     // küt/çift değeri

    public var highPosition: Int { low + cards.count - 1 }

    // MARK: Kurma

    /// Kart grubunu geçerli bir çift/küt/seri olarak yorumlar.
    public static func make(from cards: [Card], allowJokers: Bool, config: RuleConfig, owner: Int = 0, id: Int = 0) -> Meld? {
        if cards.contains(where: { $0.isHidden }) { return nil }
        let jokers = cards.filter { $0.isJoker }
        let naturals = cards.filter { !$0.isJoker }
        if !allowJokers && !jokers.isEmpty { return nil }
        if Set(cards.map { $0.id }).count != cards.count { return nil }

        if cards.count == 2 {
            guard jokers.isEmpty || config.jokerInPairs, naturals.count == 2 || jokers.count > 0 else { return nil }
            if jokers.count == 2 { return nil }
            if naturals.count == 2 && naturals[0].rank == naturals[1].rank {
                return Meld(id: id, owner: owner, kind: .pair, cards: cards, suit: nil, low: 0, rank: naturals[0].rank)
            }
            if naturals.count == 1 && jokers.count == 1 && config.jokerInPairs {
                return Meld(id: id, owner: owner, kind: .pair, cards: cards, suit: nil, low: 0, rank: naturals[0].rank)
            }
            return nil
        }
        guard cards.count >= 3, naturals.count >= 2, jokers.count <= naturals.count else { return nil }

        // Küt
        if let r = naturals.first?.rank, naturals.allSatisfy({ $0.rank == r }) {
            let suits = naturals.compactMap { $0.suit }
            let distinct = Set(suits).count == suits.count
            if (distinct || config.setAllowDuplicateSuit) && (cards.count <= 4 || config.setAllowDuplicateSuit) {
                return Meld(id: id, owner: owner, kind: .set, cards: cards, suit: nil, low: 0, rank: r)
            }
        }
        // Seri
        guard let suit = naturals.first?.suit, naturals.allSatisfy({ $0.suit == suit }) else { return nil }
        let n = cards.count
        guard n <= 14 else { return nil }
        for start in 1...(14 - n + 1) {
            var slots: [Int: Card] = [:]
            var ok = true
            for c in naturals {
                let pos: Int
                if c.rank == 1 {
                    if start == 1 { pos = 1 } else if start + n - 1 == 14 { pos = 14 } else { ok = false; break }
                } else { pos = c.rank }
                if pos < start || pos > start + n - 1 || slots[pos] != nil { ok = false; break }
                slots[pos] = c
            }
            guard ok else { continue }
            var js = jokers
            var ordered: [Card] = []
            for pos in start..<(start + n) {
                if let c = slots[pos] { ordered.append(c) } else if let j = js.popLast() { ordered.append(j) } else { ok = false; break }
            }
            if ok && js.isEmpty {
                return Meld(id: id, owner: owner, kind: .run, cards: ordered, suit: suit, low: start, rank: 0)
            }
        }
        return nil
    }

    // MARK: İşleme

    public func options(for card: Card, config: RuleConfig) -> [LayOffOption] {
        guard !card.isHidden else { return [] }
        var result: [LayOffOption] = []
        switch kind {
        case .pair:      // with a third card of another suit it becomes a set
            if Meld.make(from: cards + [card], allowJokers: true, config: config)?.kind == .set { result.append(.setAdd) }
        case .run:
            if card.isJoker {
                if low > 1 { result.append(.runLow) }
                if highPosition < 14 { result.append(.runHigh) }
            } else if card.suit == suit {
                if low > 1 && card.matches(position: low - 1) { result.append(.runLow) }
                if highPosition < 14 && card.matches(position: highPosition + 1) { result.append(.runHigh) }
                if config.jokerSwap {
                    for (i, c) in cards.enumerated() where c.isJoker && card.matches(position: low + i) {
                        result.append(.swap(joker: c.id))
                    }
                }
            }
        case .set:
            let naturalSuits = cards.compactMap { $0.suit }
            let suitFree = config.setAllowDuplicateSuit || !naturalSuits.contains(where: { $0 == card.suit })
            if card.isJoker {
                if cards.count < 4 || config.setAllowDuplicateSuit { result.append(.setAdd) }
            } else if card.rank == rank && suitFree {
                if cards.count < 4 || config.setAllowDuplicateSuit { result.append(.setAdd) }
                if config.jokerSwap, let j = cards.first(where: { $0.isJoker }) { result.append(.swap(joker: j.id)) }
            }
        }
        return result
    }

    /// Seçeneği uygular. Swap ise alınan jokeri döner.
    @discardableResult
    public mutating func apply(_ option: LayOffOption, card: Card) -> Card? {
        switch option {
        case .runLow: cards.insert(card, at: 0); low -= 1
        case .runHigh: cards.append(card)
        case .setAdd: cards.append(card); kind = .set
        case .swap(let jokerID):
            guard let i = cards.firstIndex(where: { $0.id == jokerID }) else { return nil }
            let joker = cards[i]
            cards[i] = card
            return joker
        }
        return nil
    }
}
