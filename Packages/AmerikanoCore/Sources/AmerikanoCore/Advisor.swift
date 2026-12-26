import Foundation

// Language-neutral coaching data. No user-facing strings live in this package:
// the app maps `HintKind`, `MissingPiece` and `ContractItem` to localized copy.

public enum HintKind: String, Codable, Sendable {
    case drawDeck, drawDiscard, claim, openNow, newGroup, layOff, discard, wait, cannotOpenYet, needCards, none
}

public struct MissingPiece: Codable, Hashable, Sendable {
    public var kind: GroupKind
    public var size: Int
    public var have: Int          // how many cards of that group she already holds
    public init(kind: GroupKind, size: Int, have: Int) { self.kind = kind; self.size = size; self.have = have }
}

public struct Hint: Codable, Sendable {
    public var kind: HintKind
    public var cardIDs: [Int] = []            // cards involved in the advice
    public var groups: [[Int]] = []           // suggested groups (kind == .openNow or .newGroup)
    public var meldID: Int? = nil             // lay-off target
    public var option: LayOffOption? = nil
    public var discardID: Int? = nil          // suggested discard (also set for .cannotOpenYet / .needCards)
    public var missing: [MissingPiece] = []   // kind == .needCards
    /// The exact committable action, or nil. `.cannotOpenYet` and `.needCards` carry no action,
    /// only a `discardID` suggestion. The UI never commits a hint on its own.
    public var action: Action? = nil

    public init(kind: HintKind) { self.kind = kind }
}

public struct ContractItem: Codable, Hashable, Sendable {
    public var kind: GroupKind
    public var size: Int
    public var satisfied: Bool
    public var have: Int
    public var cardIDs: [Int]
    public init(kind: GroupKind, size: Int, satisfied: Bool, have: Int, cardIDs: [Int]) {
        self.kind = kind; self.size = size; self.satisfied = satisfied; self.have = have; self.cardIDs = cardIDs
    }
}

public enum Advisor {

    // MARK: Hint

    public static func hint(state: GameState, seat: Int) -> Hint {
        guard state.players.indices.contains(seat) else { return Hint(kind: .none) }
        switch state.phase {
        case .handOver, .gameOver: return Hint(kind: .none)
        case .draw:
            if seat != state.current {
                if state.claimEligibleSeats().contains(seat), let top = state.discard.last,
                   Bot.wantsClaim(state: probe(state, seat), seat: seat), legal(.claim, state, seat) {
                    var h = Hint(kind: .claim); h.cardIDs = [top.id]; h.action = .claim
                    return h
                }
                return Hint(kind: .wait)
            }
            let p = probe(state, seat)
            var action = Bot.chooseDraw(p, seat)
            if !legal(action, state, seat) { action = .drawDeck }
            if action == .drawDiscard, let top = state.discard.last {
                var h = Hint(kind: .drawDiscard); h.cardIDs = [top.id]; h.action = action
                return h
            }
            var h = Hint(kind: .drawDeck); h.action = .drawDeck
            return h
        case .play:
            guard seat == state.current else { return Hint(kind: .wait) }
            return playHint(state, seat)
        }
    }

    private static func playHint(_ state: GameState, _ seat: Int) -> Hint {
        let p = state.players[seat]
        let pr = probe(state, seat)
        if !p.opened {
            if state.canOpenNow(seat: seat) {
                if let open = Bot.opening(p.hand, pr), legal(open, state, seat), case .open(let groups, let d) = open {
                    var h = Hint(kind: .openNow)
                    h.groups = groups
                    h.cardIDs = groups.flatMap { $0 } + (d.map { [$0] } ?? [])
                    h.action = open
                    return h
                }
                var h = Hint(kind: .needCards)
                h.missing = contractProgress(state: state, seat: seat).filter { !$0.satisfied }
                    .map { MissingPiece(kind: $0.kind, size: $0.size, have: $0.have) }
                h.discardID = safeDiscard(state, seat)
                return h
            }
            var h = Hint(kind: .cannotOpenYet)
            h.discardID = safeDiscard(state, seat)
            return h
        }
        let extra = newGroupsNow(state: state, seat: seat)
        if let first = extra.first {
            var h = Hint(kind: .newGroup)
            h.groups = extra
            h.cardIDs = extra.flatMap { $0 }
            h.action = .newGroup(cards: first)
            return h
        }
        if state.canLayOff(seat: seat), let move = Bot.bestLayOff(pr, seat), legal(move, state, seat),
           case .layOff(let card, let meld, let option) = move {
            var h = Hint(kind: .layOff)
            h.cardIDs = [card]; h.meldID = meld; h.option = option; h.action = move
            return h
        }
        var h = Hint(kind: .discard)
        if let d = safeDiscard(state, seat) { h.discardID = d; h.cardIDs = [d]; h.action = .discard(card: d) }
        return h
    }

    private static func safeDiscard(_ state: GameState, _ seat: Int) -> Int? {
        guard !state.players[seat].hand.isEmpty else { return nil }
        let id = Bot.chooseDiscard(probe(state, seat), seat)
        return legal(.discard(card: id), state, seat) ? id : state.players[seat].hand.first?.id
    }

    /// A copy where the seat plays at the `.hard` level: good advice has no slips in it.
    private static func probe(_ state: GameState, _ seat: Int) -> GameState {
        var s = state
        s.players[seat].botLevel = .hard
        return s
    }

    /// Guarantees a suggested move is legal by trial-applying it on a copy.
    private static func legal(_ action: Action, _ state: GameState, _ seat: Int) -> Bool {
        var s = state
        return (try? s.apply(action, by: seat)) != nil
    }

    // MARK: Opening / lay-off

    /// The groups she could open with right now, or nil if she cannot (yet).
    public static func canOpenNow(state: GameState, seat: Int) -> [[Int]]? {
        guard state.players.indices.contains(seat), state.phase == .play, state.current == seat,
              state.canOpenNow(seat: seat) else { return nil }
        let pr = probe(state, seat)
        guard let open = Bot.opening(state.players[seat].hand, pr), legal(open, state, seat),
              case .open(let groups, _) = open else { return nil }
        return groups
    }

    /// After opening: the further sets and runs this seat could lay down right now, best use of the cards first. Groups
    /// without a joker are preferred; a joker is suggested only when nothing goes without one. Empty when there is none.
    public static func newGroupsNow(state: GameState, seat: Int) -> [[Int]] {
        guard state.players.indices.contains(seat), state.phase == .play, state.current == seat,
              state.canLayNewGroup(seat: seat) else { return [] }
        let p = state.players[seat]
        let naturals = p.hand.filter { !$0.isJoker }
        var groups = Solver.bestGroups(naturals: naturals, jokers: [], config: state.config)
        if groups.isEmpty {
            let jokers = p.hand.filter { $0.isJoker && !p.frozenJokers.contains($0.id) }
            if !jokers.isEmpty {
                groups = Solver.bestGroups(naturals: naturals, jokers: Array(jokers.prefix(1)), config: state.config)
                    .filter { g in g.contains { $0.isJoker } }
            }
        }
        return groups.map { $0.map { $0.id } }.filter { legal(.newGroup(cards: $0), state, seat) }
    }

    /// Whether the card that was just thrown is worth offering to this seat out of turn: it may be taken, and it would
    /// bring the seat closer to opening (or complete a new group after opening). Offering every single card would stop
    /// the game two times a round for a card nobody wants.
    public static func claimWouldHelp(state: GameState, seat: Int) -> Bool {
        guard state.players.indices.contains(seat), state.claimEligibleSeats().contains(seat), let top = state.discard.last else { return false }
        let p = state.players[seat]
        return Planner.helps(top, hand: p.hand, opened: p.opened, contract: state.contract, config: state.config)
    }

    public static func legalTargets(state: GameState, seat: Int, card: Int) -> [(meld: Int, options: [LayOffOption])] {
        guard state.players.indices.contains(seat), state.phase == .play, state.current == seat,
              state.canLayOff(seat: seat),
              let c = state.players[seat].hand.first(where: { $0.id == card }) else { return [] }
        if c.isJoker && state.players[seat].frozenJokers.contains(card) { return [] }
        return state.melds.compactMap { m in
            let o = m.options(for: c, config: state.config)
            return o.isEmpty ? nil : (meld: m.id, options: o)
        }
    }

    // MARK: Contract progress

    /// One item per group the contract asks for, with what she holds towards it.
    public static func contractProgress(state: GameState, seat: Int) -> [ContractItem] {
        guard state.players.indices.contains(seat) else { return [] }
        let p = state.players[seat]
        let reqs = state.contract.expanded
        if p.opened {
            var owned = state.melds.filter { $0.owner == seat }
            return reqs.map { r in
                var ids: [Int] = []
                if let i = owned.firstIndex(where: { $0.kind == r.kind && (r.kind == .pair || $0.cards.count >= r.size) }) {
                    ids = owned.remove(at: i).cards.map { $0.id }
                }
                return ContractItem(kind: r.kind, size: r.size, satisfied: true, have: r.size, cardIDs: ids)
            }
        }
        let cfg = state.config
        // Exact assignment when the whole contract can be met.
        if let groups = Solver.findOpening(hand: p.hand, contract: state.contract, config: cfg) {
            var pool = groups
            return reqs.map { r in
                let i = pool.firstIndex { $0.count == r.size } ?? 0
                let g = pool.isEmpty ? [] : pool.remove(at: i)
                return ContractItem(kind: r.kind, size: r.size, satisfied: true, have: r.size, cardIDs: g.map { $0.id })
            }
        }
        // Otherwise fill the requirements greedily, largest first, and report the best partials.
        var remaining = p.hand.filter { !$0.isJoker || cfg.jokerInFirstMeld }
        var items: [Int: ContractItem] = [:]
        let order = reqs.indices.sorted { (reqs[$0].size, $1) > (reqs[$1].size, $0) }
        for idx in order {
            let r = reqs[idx]
            let naturals = remaining.filter { !$0.isJoker }
            if let full = Solver.candidates(kind: r.kind, size: r.size, from: naturals, config: cfg).first {
                let ids = Set(full.map { $0.id })
                remaining.removeAll { ids.contains($0.id) }
                items[idx] = ContractItem(kind: r.kind, size: r.size, satisfied: true, have: r.size, cardIDs: full.map { $0.id })
            } else {
                let part = bestPartial(kind: r.kind, size: r.size, from: naturals)
                let ids = Set(part.map { $0.id })
                remaining.removeAll { ids.contains($0.id) }
                let jokers = cfg.jokerInFirstMeld ? remaining.filter { $0.isJoker }.count : 0
                items[idx] = ContractItem(kind: r.kind, size: r.size, satisfied: false,
                                          have: min(r.size - 1, part.count + min(jokers, 1)), cardIDs: part.map { $0.id })
            }
        }
        return reqs.indices.map { items[$0]! }
    }

    /// The most cards she already holds towards one group of this kind and size (never a full group).
    static func bestPartial(kind: GroupKind, size: Int, from cards: [Card]) -> [Card] {
        var best: [Card] = []
        func consider(_ c: [Card]) {
            let sorted = c.sorted { $0.id < $1.id }
            if sorted.count > best.count && sorted.count < size { best = sorted }
        }
        switch kind {
        case .pair:
            for (_, cs) in Dictionary(grouping: cards, by: { $0.rank }).sorted(by: { $0.key < $1.key }) { consider(Array(cs.prefix(1))) }
        case .set:
            for (_, cs) in Dictionary(grouping: cards, by: { $0.rank }).sorted(by: { $0.key < $1.key }) {
                var bySuit: [Suit: Card] = [:]
                for c in cs { if let s = c.suit, bySuit[s] == nil { bySuit[s] = c } }
                consider(Array(bySuit.values))
            }
        case .run:
            for suit in Suit.allCases {
                var byPos: [Int: Card] = [:]
                for c in cards where c.suit == suit { byPos[c.rank] = byPos[c.rank] ?? c }
                guard size <= 14 else { continue }
                for start in 1...(14 - size + 1) {
                    var window: [Card] = []
                    for pos in start..<(start + size) { if let c = byPos[pos == 14 ? 1 : pos] { window.append(c) } }
                    if Set(window.map { $0.id }).count == window.count { consider(window) }
                }
            }
        }
        return best
    }
}
