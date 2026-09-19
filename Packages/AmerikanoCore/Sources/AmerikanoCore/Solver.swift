import Foundation

/// Elden kontrat / arabitiş grupları bulan arama yardımcıları (botlar ve "öner" için).
public enum Solver {

    // MARK: Kontrat açılışı (jokersiz)

    public static func findOpening(hand: [Card], contract: Contract, config: RuleConfig) -> [[Card]]? {
        guard !contract.goOutFromHand else { return nil }
        let reqs = contract.expanded.sorted { $0.size > $1.size }
        let naturals = hand.filter { !$0.isJoker }
        return solve(reqs[...], remaining: naturals, config: config)
    }

    private static func solve(_ reqs: ArraySlice<(kind: GroupKind, size: Int)>, remaining: [Card], config: RuleConfig) -> [[Card]]? {
        guard let first = reqs.first else { return [] }
        let rest = reqs.dropFirst()
        for cand in candidates(kind: first.kind, size: first.size, from: remaining, config: config) {
            let ids = Set(cand.map { $0.id })
            let left = remaining.filter { !ids.contains($0.id) }
            if let tail = solve(rest, remaining: left, config: config) { return [cand] + tail }
        }
        return nil
    }

    static func candidates(kind: GroupKind, size: Int, from cards: [Card], config: RuleConfig) -> [[Card]] {
        var out: [[Card]] = []
        switch kind {
        case .pair:
            let byRank = Dictionary(grouping: cards, by: { $0.rank })
            for r in byRank.keys.sorted() {
                let cs = byRank[r]!
                if cs.count >= 2 { out.append([cs[0], cs[1]]) }
            }
        case .set:
            let byRank = Dictionary(grouping: cards, by: { $0.rank })
            for r in byRank.keys.sorted() {
                var bySuit: [Suit: Card] = [:]
                for c in byRank[r]! { if let s = c.suit, bySuit[s] == nil { bySuit[s] = c } }
                let picks = Array(bySuit.values).sorted { $0.id < $1.id }
                if picks.count >= size { for combo in combinations(picks, size) { out.append(combo) } }
            }
        case .run:
            for suit in Suit.allCases {
                var byPos: [Int: Card] = [:]
                for c in cards where c.suit == suit { byPos[c.rank] = byPos[c.rank] ?? c }
                guard size <= 14 else { continue }
                for start in 1...(14 - size + 1) {
                    var group: [Card] = []
                    for pos in start..<(start + size) {
                        let rank = pos == 14 ? 1 : pos
                        guard let c = byPos[rank] else { break }
                        group.append(c)
                    }
                    if group.count == size, Set(group.map { $0.id }).count == size { out.append(group) }
                }
            }
        }
        return out
    }

    static func combinations<T>(_ items: [T], _ k: Int) -> [[T]] {
        if k == 0 { return [[]] }
        if items.count < k { return [] }
        if k == items.count { return [items] }
        var result: [[T]] = []
        for i in 0...(items.count - k) {
            for tail in combinations(Array(items[(i + 1)...]), k - 1) { result.append([items[i]] + tail) }
        }
        return result
    }

    // MARK: Arabitiş (tüm eli parçala)

    /// Tüm elin küt/seri olarak bölünmesi; en fazla 1 kart atılabilir.
    public static func findGoOut(hand: [Card], config: RuleConfig) -> (groups: [[Card]], discard: Card?)? {
        if let g = partition(hand, config: config) { return (g, nil) }
        for i in hand.indices {
            var rest = hand
            let d = rest.remove(at: i)
            if let g = partition(rest, config: config) { return (g, d) }
        }
        return nil
    }

    static func partition(_ cards: [Card], config: RuleConfig) -> [[Card]]? {
        if cards.isEmpty { return [] }
        var jokers = cards.filter { $0.isJoker }
        if !config.jokerInGoOut && !jokers.isEmpty { return nil }
        var naturals = cards.filter { !$0.isJoker }.sorted { ($0.rank, $0.id) < ($1.rank, $1.id) }
        guard !naturals.isEmpty else { return nil }
        let pivot = naturals.removeFirst()
        for group in groups(containing: pivot, naturals: naturals, jokers: jokers, config: config) {
            let ids = Set(group.map { $0.id })
            let rest = (naturals + jokers).filter { !ids.contains($0.id) }
            if let tail = partition(rest, config: config) { return [group] + tail }
        }
        jokers = []
        return nil
    }

    private static func groups(containing pivot: Card, naturals: [Card], jokers: [Card], config: RuleConfig) -> [[Card]] {
        var out: [[Card]] = []
        // Küt
        let sameRank = naturals.filter { $0.rank == pivot.rank && $0.suit != pivot.suit }
        var bySuit: [Suit: Card] = [:]
        for c in sameRank { if let s = c.suit, bySuit[s] == nil { bySuit[s] = c } }
        let others = Array(bySuit.values).sorted { $0.id < $1.id }
        for extra in 0...min(3, others.count) {
            for combo in combinations(others, extra) {
                let base = [pivot] + combo
                for j in 0...min(jokers.count, 4 - base.count) where base.count + j >= 3 {
                    let g = base + jokers.prefix(j)
                    if Meld.make(from: g, allowJokers: true, config: config) != nil { out.append(g) }
                }
            }
        }
        // Seri
        guard let suit = pivot.suit else { return out }
        var byPos: [Int: Card] = [:]
        for c in naturals where c.suit == suit { byPos[c.rank] = byPos[c.rank] ?? c }
        for len in 3...14 {
            for start in 1...(14 - len + 1) {
                let pivotPositions = pivot.rank == 1 ? [1, 14] : [pivot.rank]
                guard pivotPositions.contains(where: { $0 >= start && $0 < start + len }) else { continue }
                let pos = pivotPositions.first { $0 >= start && $0 < start + len }!
                var group = [pivot]
                var missing = 0
                for p in start..<(start + len) where p != pos {
                    if let c = byPos[p == 14 ? 1 : p] { group.append(c) } else { missing += 1 }
                }
                if missing <= jokers.count, Set(group.map { $0.id }).count == group.count {
                    let g = group + jokers.prefix(missing)
                    if Meld.make(from: g, allowJokers: true, config: config) != nil { out.append(g) }
                }
            }
        }
        return out.sorted { $0.count > $1.count }
    }
}
