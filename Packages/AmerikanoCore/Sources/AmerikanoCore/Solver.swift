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

// MARK: - Hand arrangement ("Otomatik Diz")

public struct HandGroup: Codable, Hashable, Identifiable, Sendable {
    public var id: Int
    public var kind: GroupKind?      // nil = a lone joker or the leftovers (a joker group holds exactly one joker)
    public var cardIDs: [Int]
    public var complete: Bool
    public var missing: Int          // 0 when complete
    public var contractRelevant: Bool
    public init(id: Int, kind: GroupKind?, cardIDs: [Int], complete: Bool, missing: Int, contractRelevant: Bool) {
        self.id = id; self.kind = kind; self.cardIDs = cardIDs; self.complete = complete
        self.missing = missing; self.contractRelevant = contractRelevant
    }
}

public struct HandArrangement: Codable, Sendable {
    public var groups: [HandGroup]
    public var order: [Int]          // flattened card ids, gaps are implied by the groups
    public init(groups: [HandGroup], order: [Int]) { self.groups = groups; self.order = order }
}

public extension Solver {

    private struct Candidate {
        var kind: GroupKind
        var cards: [Card]
        var complete: Bool
        var missing: Int
        var key: String { cards.map { String($0.id) }.joined(separator: ",") }
    }

    private static func needKey(_ kind: GroupKind, _ size: Int) -> String { "\(kind.rawValue)\(size)" }

    /// Pure and deterministic: the same hand always gives the same arrangement, whatever its input order.
    static func arrangeHand(hand: [Card], contract: Contract, config: RuleConfig) -> HandArrangement {
        let all = hand.sorted { $0.id < $1.id }
        let jokers = all.filter { $0.isJoker }
        let naturals = all.filter { !$0.isJoker && !$0.isHidden }
        let expanded = contract.expanded
        var need: [String: Int] = [:]
        for r in expanded { need[needKey(r.kind, r.size), default: 0] += 1 }
        let hasPairNeed = expanded.contains { $0.kind == .pair }

        var taken = Set<Int>()
        var contractGroups: [Candidate] = []
        var otherComplete: [Candidate] = []
        var partials: [(cand: Candidate, relevant: Bool)] = []

        // 1. Exact contract solution first, so relevant groups never steal from each other.
        if !contract.goOutFromHand, let sol = findOpening(hand: naturals, contract: contract, config: config) {
            for g in sol {
                let kind: GroupKind = g.count == 2 ? .pair : (Meld.make(from: g, allowJokers: false, config: config)?.kind ?? .set)
                contractGroups.append(Candidate(kind: kind, cards: g, complete: true, missing: 0))
                g.forEach { taken.insert($0.id) }
                need[needKey(kind, g.count), default: 0] -= 1
            }
        }

        // 2. Every other candidate, scored greedily.
        func score(_ c: Candidate) -> Int {
            let relevant = c.complete ? (need[needKey(c.kind, c.cards.count)] ?? 0) > 0 : partialTarget(c, need) != nil
            let penalty = c.cards.reduce(0) { $0 + $1.penalty }
            return (relevant ? (c.complete ? 1000 : 400) : 0) + 100 * c.cards.count + penalty + (c.complete ? 50 : 0)
        }
        var pool: [Candidate] = []
        let free = naturals.filter { !taken.contains($0.id) }
        var seen = Set<String>()
        func add(_ c: Candidate) { if seen.insert(c.kind.rawValue + c.key).inserted { pool.append(c) } }

        for r in expanded {
            for g in candidates(kind: r.kind, size: r.size, from: free, config: config) {
                add(Candidate(kind: r.kind, cards: g, complete: true, missing: 0))
            }
        }
        for size in 3...4 {
            for g in candidates(kind: .set, size: size, from: free, config: config) { add(Candidate(kind: .set, cards: g, complete: true, missing: 0)) }
        }
        for size in 3...14 {
            for g in candidates(kind: .run, size: size, from: free, config: config) { add(Candidate(kind: .run, cards: g, complete: true, missing: 0)) }
        }
        // Same-rank pairs: complete when the contract asks for pairs, else a set one card short.
        for (_, cs) in Dictionary(grouping: free, by: { $0.rank }).sorted(by: { $0.key < $1.key }) where cs.count >= 2 {
            if hasPairNeed {
                add(Candidate(kind: .pair, cards: [cs[0], cs[1]], complete: true, missing: 0))
            }
            var bySuit: [Suit: Card] = [:]
            for c in cs { if let s = c.suit, bySuit[s] == nil { bySuit[s] = c } }
            let picks = bySuit.values.sorted { $0.id < $1.id }
            if picks.count >= 2 {
                for combo in combinations(picks, 2) { add(Candidate(kind: .set, cards: combo, complete: false, missing: 1)) }
            }
        }
        // Two-card run fragments: same suit, adjacent ranks (ace counts low and high).
        for suit in Suit.allCases {
            var byPos: [Int: Card] = [:]
            for c in free where c.suit == suit { byPos[c.rank] = byPos[c.rank] ?? c }
            for pos in 1...13 {
                let a = byPos[pos == 14 ? 1 : pos], b = byPos[pos + 1 == 14 ? 1 : pos + 1]
                if let a, let b { add(Candidate(kind: .run, cards: [a, b], complete: false, missing: 1)) }
            }
        }

        while true {
            var best: (score: Int, cand: Candidate)?
            for c in pool where !c.cards.contains(where: { taken.contains($0.id) }) {
                let s = score(c)
                if s <= 0 { continue }
                if let b = best {
                    if s > b.score || (s == b.score && (c.cards.map { $0.id }.min()!, c.key) < (b.cand.cards.map { $0.id }.min()!, b.cand.key)) { best = (s, c) }
                } else { best = (s, c) }
            }
            guard let pick = best?.cand else { break }
            pick.cards.forEach { taken.insert($0.id) }
            if pick.complete {
                let key = needKey(pick.kind, pick.cards.count)
                if (need[key] ?? 0) > 0 { need[key]! -= 1; contractGroups.append(pick) } else { otherComplete.append(pick) }
            } else {
                var p = pick
                let target = partialTarget(pick, need)
                if let t = target { p.missing = max(1, t - pick.cards.count) }
                partials.append((p, target != nil))
            }
        }

        // 3. Jokers: complete a partial group first, else join a complete non-contract group.
        var groups: [HandGroup] = []
        var nextID = 0
        func makeGroup(_ c: Candidate, relevant: Bool, extra: [Card] = []) -> HandGroup {
            let cards = c.cards + extra
            let ordered = orderedIDs(cards, kind: c.kind, config: config)
            defer { nextID += 1 }
            return HandGroup(id: nextID, kind: c.kind, cardIDs: ordered, complete: c.complete || !extra.isEmpty,
                             missing: (c.complete || !extra.isEmpty) ? 0 : c.missing, contractRelevant: relevant)
        }
        var freeJokers = jokers
        var partialOut: [(Candidate, Bool, [Card])] = partials.map { ($0.cand, $0.relevant, []) }
        for pi in partialOut.indices where !freeJokers.isEmpty {
            let (c, relevant, _) = partialOut[pi]
            guard c.missing == 1, relevant ? (config.jokerInFirstMeld || contract.goOutFromHand) : true else { continue }
            if Meld.make(from: c.cards + [freeJokers[0]], allowJokers: true, config: config) != nil {
                partialOut[pi].2 = [freeJokers.removeFirst()]
            }
        }
        var completeOut: [(Candidate, [Card])] = otherComplete.map { ($0, []) }
        for ci in completeOut.indices where !freeJokers.isEmpty {
            let c = completeOut[ci].0
            if c.kind != .pair, Meld.make(from: c.cards + [freeJokers[0]], allowJokers: true, config: config) != nil {
                completeOut[ci].1 = [freeJokers.removeFirst()]
            }
        }

        // 4. Output order: contract groups, other complete, partials, jokers, leftovers.
        for c in contractGroups { groups.append(makeGroup(c, relevant: true)) }
        for (c, extra) in completeOut { groups.append(makeGroup(c, relevant: false, extra: extra)) }
        for (c, relevant, extra) in partialOut { groups.append(makeGroup(c, relevant: relevant, extra: extra)) }
        for j in freeJokers {
            groups.append(HandGroup(id: nextID, kind: nil, cardIDs: [j.id], complete: false, missing: 0, contractRelevant: false))
            nextID += 1
        }
        let left = naturals.filter { !taken.contains($0.id) }
        if !left.isEmpty {
            let ids = sortedBySuit(left)
            groups.append(HandGroup(id: nextID, kind: nil, cardIDs: ids, complete: false, missing: 0, contractRelevant: false))
        }
        // Hidden cards (never expected in an own hand) are kept so nothing disappears.
        let hidden = all.filter { $0.isHidden }
        if !hidden.isEmpty, var last = groups.popLast() {
            last.cardIDs += hidden.map { $0.id }; groups.append(last)
        }
        return HandArrangement(groups: groups, order: groups.flatMap { $0.cardIDs })
    }

    /// The smallest unmet contract size of this kind that the partial could grow into.
    private static func partialTarget(_ c: Candidate, _ need: [String: Int]) -> Int? {
        let kind = c.kind == .pair ? GroupKind.pair : c.kind
        let sizes = need.filter { $0.value > 0 && $0.key.hasPrefix(kind.rawValue) }
            .compactMap { Int($0.key.dropFirst(kind.rawValue.count)) }
            .filter { $0 > c.cards.count }.sorted()
        return sizes.first
    }

    /// Runs low to high (ace low or high as it fits), sets by suit; complete groups follow `Meld.make`.
    private static func orderedIDs(_ cards: [Card], kind: GroupKind, config: RuleConfig) -> [Int] {
        if let m = Meld.make(from: cards, allowJokers: true, config: config), m.kind == kind || kind == .pair { 
            if kind == .set { return m.cards.sorted { ($0.isJoker ? 1 : 0, $0.suit?.rawValue ?? 9, $0.id) < ($1.isJoker ? 1 : 0, $1.suit?.rawValue ?? 9, $1.id) }.map { $0.id } }
            return m.cards.map { $0.id }
        }
        switch kind {
        case .run:
            // Two-card fragment: low card first; an ace next to a king goes last.
            let s = cards.sorted { $0.rank < $1.rank }
            if s.count == 2, s[0].rank == 1, s[1].rank == 13 { return [s[1].id, s[0].id] }
            return s.map { $0.id }
        default:
            return cards.sorted { ($0.suit?.rawValue ?? 9, $0.id) < ($1.suit?.rawValue ?? 9, $1.id) }.map { $0.id }
        }
    }

    static func sortedByRank(_ hand: [Card]) -> [Int] {
        hand.sorted { a, b in
            (a.isJoker ? 1 : 0, a.rank, a.suit?.rawValue ?? 9, a.id) < (b.isJoker ? 1 : 0, b.rank, b.suit?.rawValue ?? 9, b.id)
        }.map { $0.id }
    }

    static func sortedBySuit(_ hand: [Card]) -> [Int] {
        hand.sorted { a, b in
            (a.isJoker ? 1 : 0, a.suit?.rawValue ?? 9, a.rank, a.id) < (b.isJoker ? 1 : 0, b.suit?.rawValue ?? 9, b.rank, b.id)
        }.map { $0.id }
    }
}
