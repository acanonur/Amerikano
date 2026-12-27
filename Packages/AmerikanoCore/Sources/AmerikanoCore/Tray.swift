import Foundation

/// The tray: groups that are being put together before they go to the table. A tapped card goes where it fits, so nobody
/// has to know about plates to use it.
public struct Tray: Equatable, Sendable {
    /// Card ids, one list per group. There is always at least one plate.
    public private(set) var plates: [[Int]]
    /// The plate that is asked first when a card is tapped.
    public private(set) var active = 0

    /// One empty plate per group that is needed.
    public init(empty count: Int = 1) { plates = Array(repeating: [], count: max(1, count)) }

    /// Groups that somebody else worked out ("show me").
    public init(groups: [[Int]]) { plates = groups.isEmpty ? [[]] : groups }

    public var cards: Set<Int> { Set(plates.flatMap { $0 }) }
    public var groups: [[Int]] { plates.filter { !$0.isEmpty } }
    public var hasEmptyPlate: Bool { plates.contains { $0.isEmpty } }

    /// Takes a card off again, or puts it on: on the active plate if it fits there, otherwise on another one that it
    /// fits, on an empty one, or on a new one. A card never spoils a group that is fine without it.
    public mutating func tap(_ card: Int, hand: [Card], rules: TrayRules) {
        if let p = plates.firstIndex(where: { $0.contains(card) }) {
            plates[p].removeAll { $0 == card }
            active = p
            return
        }
        func fits(_ p: Int) -> Bool { rules.status(plates[p] + [card], hand: hand).isPromising }
        let others = plates.indices.filter { $0 != active }
        if !fits(active) {
            if let p = others.first(where: { !plates[$0].isEmpty && fits($0) }) ?? others.first(where: { plates[$0].isEmpty }) {
                active = p
            } else {
                plates.append([])
                active = plates.count - 1
            }
        }
        plates[active] = rules.arranged(plates[active] + [card], hand: hand)
    }

    public mutating func select(_ plate: Int) { if plates.indices.contains(plate) { active = plate } }

    public mutating func addPlate() {
        if let p = plates.firstIndex(where: { $0.isEmpty }) { active = p; return }
        plates.append([])
        active = plates.count - 1
    }

    /// Cards that have left the hand meanwhile.
    public mutating func keepOnly(_ hand: [Card]) {
        let ids = Set(hand.map { $0.id })
        for i in plates.indices { plates[i].removeAll { !ids.contains($0) } }
    }
}

/// What the tray is used for right now, and what counts as a group there.
public struct TrayRules: Sendable {
    public enum Mode: String, Sendable {
        /// The first opening of a hand: exactly the groups of the contract.
        case opening
        /// A hand that is played out in one go: every card in a group, at most one is left to throw.
        case goOut
        /// After the opening: one more set or run of at least three cards.
        case newGroups
    }

    public enum Status: Equatable, Sendable {
        case empty
        case complete(kind: GroupKind, size: Int)
        /// Could still become a group that is needed.
        case unfinished
        /// `setLike`: what is missing is the same number; otherwise the same suit in a row.
        case impossible(setLike: Bool)
        var isPromising: Bool { if case .impossible = self { return false } else { return true } }
    }

    /// One group of the contract, and the cards on the tray that fill it (none yet: empty).
    public struct Need: Equatable, Sendable { public let kind: GroupKind, size: Int, cards: [Int] }

    public struct Check: Equatable, Sendable {
        public let plates: [Status]
        public let needs: [Need]
        /// Cards that are not on the tray.
        public let left: [Int]
        /// The tray can go to the table as it is.
        public let ready: Bool
        public var missing: [Need] { needs.filter { $0.cards.isEmpty } }
    }

    public let mode: Mode
    /// Putting it on the table ends the hand.
    public let endsHand: Bool
    private let wanted: [(kind: GroupKind, size: Int)]
    private let config: RuleConfig
    private let allowJokers: Bool

    public init(state: GameState, opened: Bool) {
        config = state.config
        mode = opened ? .newGroups : (state.contract.goOutFromHand ? .goOut : .opening)
        endsHand = !opened && (state.contract.goOutFromHand || state.contract.firstToOpenWins)
        wanted = mode == .opening ? state.contract.expanded.map { ($0.kind, $0.size) } : []
        // Jokers have to wait until after the opening; from then on they fit every group.
        allowJokers = opened || (mode == .goOut ? config.jokerInGoOut : config.jokerInFirstMeld)
    }

    /// An empty tray with a plate for every group that is needed.
    public var emptyTray: Tray { Tray(empty: wanted.count) }

    private func meld(_ cards: [Card]) -> Meld? {
        Meld.make(from: cards, allowJokers: allowJokers || (config.jokerInPairs && cards.count == 2), config: config)
    }

    /// The largest group of this kind that makes sense, for `n` cards that are already together.
    private func largest(_ kind: GroupKind, _ n: Int) -> Int {
        if mode == .opening { return wanted.filter { $0.kind == kind }.map { $0.size }.max() ?? 0 }
        switch kind {
        case .set: return 4
        case .run: return n + 1            // one card may still be missing in between
        case .pair: return 0
        }
    }

    public func status(_ ids: [Int], hand: [Card]) -> Status {
        let cards = ids.compactMap { id in hand.first { $0.id == id } }
        guard !cards.isEmpty else { return .empty }
        let n = cards.count
        if let m = meld(cards), mode == .opening ? wanted.contains(where: { $0.kind == m.kind && $0.size == n }) : m.kind != .pair {
            return .complete(kind: m.kind, size: n)
        }
        let plain = cards.filter { !$0.isJoker }
        let sameNumber = plain.dropFirst().allSatisfy { $0.rank == plain[0].rank }
        let sameSuit = plain.dropFirst().allSatisfy { $0.suit == plain[0].suit }
        if plain.count == n || allowJokers {
            let distinct = Set(plain.map { $0.suit }).count == plain.count || config.setAllowDuplicateSuit
            if sameNumber && distinct && n < max(largest(.set, n), largest(.pair, n)) { return .unfinished }
            if sameSuit && Set(plain.map { $0.rank }).count == plain.count && span(plain) <= largest(.run, n) && n < largest(.run, n) { return .unfinished }
        }
        let kinds = Set(wanted.map { $0.kind })
        return .impossible(setLike: kinds == [.run] ? false : (kinds.isEmpty || kinds.contains(.run)) ? sameNumber : true)
    }

    /// How many places in a row these cards need. The ace is below the 2 or above the king.
    private func span(_ cards: [Card]) -> Int {
        func length(_ ranks: [Int]) -> Int { (ranks.max() ?? 0) - (ranks.min() ?? 0) + 1 }
        return min(length(cards.map { $0.rank }), length(cards.map { $0.rank == 1 ? 14 : $0.rank }))
    }

    /// Runs in order, whatever order the cards were tapped in.
    func arranged(_ ids: [Int], hand: [Card]) -> [Int] {
        let cards = ids.compactMap { id in hand.first { $0.id == id } }
        if let m = meld(cards) { return m.cards.map { $0.id } }
        guard cards.count > 1, cards.allSatisfy({ !$0.isJoker && $0.suit == cards[0].suit }) else { return ids }
        let aceHigh = cards.contains { $0.rank > 7 }
        return cards.sorted { ($0.rank == 1 && aceHigh ? 14 : $0.rank) < ($1.rank == 1 && aceHigh ? 14 : $1.rank) }.map { $0.id }
    }

    public func check(_ tray: Tray, hand: [Card]) -> Check {
        let plates = tray.plates.map { status($0, hand: hand) }
        var done: [(kind: GroupKind, size: Int, cards: [Int])] = []
        for (ids, status) in zip(tray.plates, plates) { if case .complete(let kind, let size) = status { done.append((kind, size, ids)) } }
        let tidy = !done.isEmpty && done.count == tray.groups.count
        let used = tray.cards
        let left = hand.map { $0.id }.filter { !used.contains($0) }
        guard mode == .opening else {
            return Check(plates: plates, needs: [], left: left, ready: tidy && (mode == .newGroups || left.count <= 1))
        }
        let needs = wanted.map { need -> Need in
            guard let i = done.firstIndex(where: { $0.kind == need.kind && $0.size == need.size }) else { return Need(kind: need.kind, size: need.size, cards: []) }
            return Need(kind: need.kind, size: need.size, cards: done.remove(at: i).cards)
        }
        return Check(plates: plates, needs: needs, left: left, ready: tidy && done.isEmpty && needs.allSatisfy { !$0.cards.isEmpty })
    }
}
