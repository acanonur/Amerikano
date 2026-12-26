import Foundation

/// Exact counting for "how far am I from opening?". The computers plan with it, the hints use it, and the game uses it
/// to offer an out-of-turn card only when it would really help. Pure and deterministic.
public enum Planner {

    // MARK: Distance to the contract

    /// How many cards are still missing before `contract` can be opened with this hand (0 = it can be opened now).
    /// Jokers do not count unless the rules allow them in the first opening.
    public static func missing(_ hand: [Card], contract: Contract, config: RuleConfig) -> Int {
        if contract.goOutFromHand { return max(0, loose(hand, config: config) - 1) }
        var search = ContractSearch(hand: hand, contract: contract)
        let open = search.run()
        guard config.jokerInFirstMeld, open > 0 else { return open }
        return max(0, open - hand.filter { $0.isJoker }.count)
    }

    /// For "go out from the hand": how many cards are in no complete group (one of them may be thrown away at the end).
    static func loose(_ hand: [Card], config: RuleConfig) -> Int {
        let jokers = config.jokerInGoOut ? hand.filter { $0.isJoker } : []
        let covered = Solver.bestGroups(naturals: hand.filter { !$0.isJoker }, jokers: jokers, config: config).reduce(0) { $0 + $1.count }
        return hand.count - covered
    }

    /// True when this card would bring the hand closer to opening (or, after opening, complete a new group).
    public static func helps(_ card: Card, hand: [Card], opened: Bool, contract: Contract, config: RuleConfig) -> Bool {
        if card.isHidden { return false }
        if opened {
            guard config.newGroupsAfterOpening else { return false }
            return completesGroup(card, hand: hand, config: config)
        }
        if card.isJoker { return true }
        if contract.goOutFromHand { return loose(hand + [card], config: config) < loose(hand, config: config) }
        return missing(hand + [card], contract: contract, config: config) < missing(hand, contract: contract, config: config)
    }

    /// True when `card` together with at least two cards of the hand makes a set or a run (no jokers counted).
    static func completesGroup(_ card: Card, hand: [Card], config: RuleConfig) -> Bool {
        guard let suit = card.suit else { return false }
        let naturals = hand.filter { !$0.isJoker && !$0.isHidden }
        if Set(naturals.filter { $0.rank == card.rank && $0.suit != suit }.compactMap { $0.suit }).count >= 2 { return true }
        var has = Array(repeating: false, count: 15)
        for c in naturals where c.suit == suit { has[c.rank] = true; if c.rank == 1 { has[14] = true } }
        for p in (card.rank == 1 ? [1, 14] : [card.rank]) {
            if p >= 3 && has[p - 1] && has[p - 2] { return true }
            if p >= 2 && p <= 13 && has[p - 1] && has[p + 1] { return true }
            if p <= 12 && has[p + 1] && has[p + 2] { return true }
        }
        return false
    }

    /// How many unseen cards would bring the hand closer. `seen` holds, per suit and rank, the copies the player can
    /// see (own hand, table, throw pile), so a smart player does not wait for a card that is gone.
    static func outs(_ hand: [Card], contract: Contract, config: RuleConfig, seen: [Int]) -> Int {
        var search = ContractSearch(hand: hand, contract: contract)
        let base = search.run()
        guard base > 0 else { return 0 }
        var total = 0
        for k in 0..<52 {
            let left = 2 - seen[k]
            guard left > 0 else { continue }
            var next = search
            next.add(k)
            if next.run() < base { total += left }
        }
        return total
    }

    /// Copies of every natural card the seat can see: its own hand, the groups on the table and the top of the throw pile.
    static func seenCards(_ state: GameState, seat: Int) -> [Int] {
        var seen = Array(repeating: 0, count: 52)
        func mark(_ c: Card) { if let k = index(c) { seen[k] = min(2, seen[k] + 1) } }
        state.players[seat].hand.forEach(mark)
        state.melds.forEach { $0.cards.forEach(mark) }
        state.discard.forEach(mark)
        return seen
    }

    static func index(_ c: Card) -> Int? {
        guard let s = c.suit, c.rank >= 1, c.rank <= 13 else { return nil }
        return s.rawValue * 13 + c.rank - 1
    }
}

/// Finds the assignment of hand cards to the groups of a contract that leaves the fewest cards missing.
///
/// A card fills one place in one group, so for a fixed choice of "which rank for each set, which window for each run"
/// the number of filled places is simply counted; the search tries the choices, best first, and cuts every branch that
/// cannot beat the best one found.
struct ContractSearch {
    private var n: [Int]                  // copies in hand per suit * 13 + rank - 1
    private let groups: [(kind: GroupKind, size: Int)]   // sets and runs, larger first, equal ones next to each other
    private let pairs: Int
    private let places: Int

    init(hand: [Card], contract: Contract) {
        n = Array(repeating: 0, count: 52)
        for c in hand { if let k = Planner.index(c) { n[k] += 1 } }
        let all = contract.expanded
        pairs = all.filter { $0.kind == .pair }.count
        groups = all.filter { $0.kind != .pair }
            .sorted { ($0.size, $0.kind == .run ? 1 : 0) > ($1.size, $1.kind == .run ? 1 : 0) }
        places = all.reduce(0) { $0 + $1.size }
    }

    mutating func add(_ k: Int) { n[k] += 1 }

    private struct Choice { var a: Int; var b: Int; var have: Int; var mask: Int }   // set: rank, suit mask; run: suit, start

    private func choices(_ kind: GroupKind, _ size: Int) -> [Choice] {
        var out: [Choice] = []
        switch kind {
        case .set:
            for r in 0..<13 {
                let suits = (0..<4).filter { n[$0 * 13 + r] > 0 }
                if suits.isEmpty { continue }
                if suits.count <= size {
                    out.append(Choice(a: r, b: 0, have: suits.count, mask: suits.reduce(0) { $0 | (1 << $1) }))
                } else {
                    for combo in Solver.combinations(suits, size) {
                        out.append(Choice(a: r, b: 0, have: size, mask: combo.reduce(0) { $0 | (1 << $1) }))
                    }
                }
            }
        case .run:
            guard size <= 14 else { break }
            for s in 0..<4 {
                for start in 1...(14 - size + 1) {
                    var have = 0
                    for p in start..<(start + size) where n[s * 13 + (p == 14 ? 0 : p - 1)] > 0 { have += 1 }
                    if start == 1 && size == 14 && n[s * 13] == 1 { have -= 1 }   // one ace cannot be both ends
                    if have > 0 { out.append(Choice(a: s, b: start, have: have, mask: 0)) }
                }
            }
        case .pair: break
        }
        return out.sorted { ($0.have, $1.a, $1.b, $1.mask) > ($1.have, $0.a, $0.b, $0.mask) }
    }

    /// Fewest missing cards.
    mutating func run() -> Int {
        if groups.isEmpty { return places - pairPlaces(n) }
        var lists: [[Choice]] = []
        for g in groups { lists.append(choices(g.kind, g.size)) }
        var tail = Array(repeating: 0, count: groups.count + 1)
        tail[groups.count] = pairs * 2
        for i in stride(from: groups.count - 1, through: 0, by: -1) { tail[i] = tail[i + 1] + (lists[i].first?.have ?? 0) }
        var best = -1
        var counts = n
        descend(0, used: 0, from: 0, counts: &counts, lists: lists, tail: tail, best: &best)
        return places - max(best, 0)
    }

    private func descend(_ i: Int, used: Int, from: Int, counts: inout [Int], lists: [[Choice]], tail: [Int], best: inout Int) {
        if used + tail[i] <= best { return }
        guard i < groups.count else {
            let total = used + (pairs > 0 ? pairPlaces(counts) : 0)
            if total > best { best = total }
            return
        }
        let (kind, size) = groups[i]
        let same = i + 1 < groups.count && groups[i + 1].kind == kind && groups[i + 1].size == size
        let list = lists[i]
        var k = from
        while k < list.count {
            let c = list[k]
            if used + c.have + tail[i + 1] <= best { break }        // the list is sorted: nothing later is better
            var taken: [Int] = []
            if kind == .set {
                for s in 0..<4 where c.mask & (1 << s) != 0 && counts[s * 13 + c.a] > 0 { taken.append(s * 13 + c.a) }
            } else {
                for p in c.b..<(c.b + size) {
                    let idx = c.a * 13 + (p == 14 ? 0 : p - 1)
                    if counts[idx] > taken.filter({ $0 == idx }).count { taken.append(idx) }
                }
            }
            for t in taken { counts[t] -= 1 }
            descend(i + 1, used: used + taken.count, from: same ? k : 0, counts: &counts, lists: lists, tail: tail, best: &best)
            for t in taken { counts[t] += 1 }
            k += 1
        }
        // Nothing towards this group at all.
        descend(i + 1, used: used, from: 0, counts: &counts, lists: lists, tail: tail, best: &best)
    }

    /// Places of the pairs that the remaining cards fill: whole pairs first, then single cards.
    private func pairPlaces(_ counts: [Int]) -> Int {
        guard pairs > 0 else { return 0 }
        var whole = 0, singles = 0
        for r in 0..<13 {
            let c = counts[r] + counts[13 + r] + counts[26 + r] + counts[39 + r]
            whole += c / 2
            singles += c % 2
        }
        if whole >= pairs { return pairs * 2 }
        return whole * 2 + min(pairs - whole, singles)
    }
}

extension Solver {
    /// The complete sets and runs that together use the most cards (ties: the most penalty points), each card at most
    /// once. Jokers are used only where they complete a group. For new groups after opening and for going out.
    public static func bestGroups(naturals: [Card], jokers: [Card], config: RuleConfig) -> [[Card]] {
        let cards = naturals.filter { !$0.isHidden }.sorted { $0.id < $1.id }
        guard cards.count + jokers.count >= 3 else { return [] }
        // Every group that contains the first card of a remaining hand, or that card is left over.
        var best: (used: Int, points: Int, groups: [[Card]]) = (0, 0, [])
        var steps = 0
        func points(_ g: [Card]) -> Int { g.reduce(0) { $0 + $1.penalty } }
        func go(_ rest: [Card], _ js: [Card], _ groups: [[Card]], _ used: Int, _ pts: Int) {
            steps += 1
            if used > best.used || (used == best.used && pts > best.points) { best = (used, pts, groups) }
            guard let pivot = rest.first, steps < 60_000, used + rest.count + js.count > best.used
                    || (used + rest.count + js.count == best.used && pts < best.points + 1_000) else { return }
            let others = Array(rest.dropFirst())
            for g in groupsWith(pivot, others: others, jokers: js, config: config) {
                let ids = Set(g.map { $0.id })
                go(others.filter { !ids.contains($0.id) }, js.filter { !ids.contains($0.id) }, groups + [g], used + g.count, pts + points(g))
            }
            go(others, js, groups, used, pts)
        }
        go(cards, jokers, [], 0, 0)
        return best.groups
    }

    /// All sets and runs made of `pivot`, cards of `others` and as many jokers as are needed, longest first.
    private static func groupsWith(_ pivot: Card, others: [Card], jokers: [Card], config: RuleConfig) -> [[Card]] {
        var out: [[Card]] = []
        var bySuit: [Suit: Card] = [:]
        for c in others where c.rank == pivot.rank && c.suit != pivot.suit { if let s = c.suit, bySuit[s] == nil { bySuit[s] = c } }
        let mates = bySuit.values.sorted { $0.id < $1.id }
        for k in stride(from: min(3, mates.count), through: 1, by: -1) {
            for combo in combinations(mates, k) {
                let base = [pivot] + combo
                if base.count >= 3 { out.append(base) }
                if base.count < 4, let j = jokers.first { out.append(base + [j]) }
            }
        }
        guard let suit = pivot.suit else { return out }
        var byPos: [Int: Card] = [:]
        for c in others where c.suit == suit { byPos[c.rank] = byPos[c.rank] ?? c }
        for pos in (pivot.rank == 1 ? [1, 14] : [pivot.rank]) {
            func at(_ p: Int) -> Card? { p == pos ? pivot : byPos[p == 14 ? 1 : p] }
            for len in 3...13 {
                for start in max(1, pos - len + 1)...max(1, min(pos, 14 - len + 1)) where start <= pos && start + len - 1 >= pos && start + len - 1 <= 14 {
                    var g: [Card] = [], gaps = 0
                    for p in start..<(start + len) { if let c = at(p) { g.append(c) } else { gaps += 1 } }
                    guard gaps <= min(jokers.count, 1), g.count >= 2, Set(g.map { $0.id }).count == g.count else { continue }
                    out.append(gaps == 0 ? g : g + [jokers[0]])
                }
            }
        }
        return out.sorted { ($0.count, $1.contains { $0.isJoker } ? 1 : 0) > ($1.count, $0.contains { $0.isJoker } ? 1 : 0) }
    }
}
