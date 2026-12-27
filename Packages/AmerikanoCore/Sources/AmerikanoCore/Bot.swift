import Foundation

/// The computer players. Everything they do follows from the cards a real player in that seat could see, and the same
/// situation always gives the same move (also at the easy level), so a game can be replayed and undone exactly.
///
/// * `.easy` plays like somebody who is still learning: throws the wrong card now and then, opens late, forgets to add cards.
/// * `.normal` knows which cards it is missing and plays towards them, with the slips of an ordinary player.
/// * `.hard` makes no slips, counts how many of the missing cards are still out there, takes useful cards out of turn and
///   does not hand the next player what they need.
public enum Bot {

    /// How often a level slips (0 = never). Tuned with simulated games so that a player of the same strength wins about
    /// as often as each computer, and the levels are clearly apart.
    struct Skill {
        var missesUsefulCard: Double     // leaves a useful thrown card lying
        var hesitatesToOpen: Double      // could open but waits a turn
        var forgetsTheTable: Double      // could add cards or lay a group but does not look
        var throwsWrongCard: Double      // throws the 2nd (easy: up to the 4th) best card instead of the best
    }
    static func skill(_ level: BotLevel) -> Skill {
        switch level {
        case .easy: return Skill(missesUsefulCard: 0.45, hesitatesToOpen: 0.45, forgetsTheTable: 0.35, throwsWrongCard: 0.60)
        case .normal: return Skill(missesUsefulCard: 0.25, hesitatesToOpen: 0.25, forgetsTheTable: 0.20, throwsWrongCard: 0.30)
        case .hard: return Skill(missesUsefulCard: 0, hesitatesToOpen: 0, forgetsTheTable: 0, throwsWrongCard: 0)
        }
    }

    public static func nextAction(state: GameState, seat: Int) -> Action {
        switch state.phase {
        case .draw: return chooseDraw(state, seat)
        case .play: return choosePlay(state, seat)
        case .handOver, .gameOver: return .nextHand
        }
    }

    /// A small deterministic dice for the easy level, thrown from what the seat can see.
    static func dice(_ state: GameState, _ seat: Int, salt: UInt64) -> Double {
        var h: UInt64 = 0xCBF2_9CE4_8422_2325 ^ salt
        func mix(_ v: Int) { h = (h ^ UInt64(bitPattern: Int64(v))) &* 0x0000_0100_0000_01B3 }
        mix(seat); mix(state.handIndex); mix(state.players[seat].turnsTaken); mix(state.deck.count)
        for c in state.players[seat].hand { mix(c.id) }
        var rng = SeededRNG(seed: h)
        return Double(rng.next() >> 11) / Double(1 << 53)
    }

    // MARK: Drawing

    static func chooseDraw(_ state: GameState, _ seat: Int) -> Action {
        guard let top = state.discard.last else { return .drawDeck }
        let p = state.players[seat]
        if p.opened {
            // Taking a card that goes straight to the table gets rid of one more card this turn.
            if top.isJoker { return .drawDeck }
            let fits = state.melds.contains { !$0.options(for: top, config: state.config).isEmpty }
            if fits { return .drawDiscard }
            if Planner.helps(top, hand: p.hand, opened: true, contract: state.contract, config: state.config) { return .drawDiscard }
            return .drawDeck
        }
        if top.isJoker { return p.botLevel == .easy ? .drawDeck : .drawDiscard }
        if state.contract.goOutFromHand {
            let now = Planner.loose(p.hand, config: state.config), then = Planner.loose(p.hand + [top], config: state.config)
            return then <= now ? .drawDiscard : .drawDeck
        }
        let now = Planner.missing(p.hand, contract: state.contract, config: state.config)
        let then = Planner.missing(p.hand + [top], contract: state.contract, config: state.config)
        if then < now {
            // Everybody sees a card that makes the opening possible; other useful cards are sometimes missed.
            if then > 0 && dice(state, seat, salt: 1) < skill(p.botLevel).missesUsefulCard { return .drawDeck }
            return .drawDiscard
        }
        return .drawDeck
    }

    /// Taking the thrown card out of turn costs an extra card, so it has to be worth it.
    public static func wantsClaim(state: GameState, seat: Int) -> Bool {
        let p = state.players[seat]
        guard p.botLevel != .easy, let top = state.discard.last, p.claimsUsed < state.config.outOfTurnPickLimit else { return false }
        guard !top.isHidden, p.turnsTaken >= 1 || top.isJoker else { return false }
        if p.opened {
            return p.botLevel == .hard && !top.isJoker
                && Planner.helps(top, hand: p.hand, opened: true, contract: state.contract, config: state.config)
        }
        if top.isJoker { return state.contract.goOutFromHand }
        guard Planner.helps(top, hand: p.hand, opened: false, contract: state.contract, config: state.config) else { return false }
        if state.contract.goOutFromHand { return p.botLevel == .hard }
        let then = Planner.missing(p.hand + [top], contract: state.contract, config: state.config)
        return then == 0 || (p.botLevel == .hard && then == 1 && p.claimsUsed < 2)
    }

    // MARK: Playing

    static func opening(_ hand: [Card], _ state: GameState) -> Action? {
        let c = state.contract
        if c.goOutFromHand {
            guard let r = Solver.findGoOut(hand: hand, config: state.config) else { return nil }
            return .open(groups: r.groups.map { $0.map { $0.id } }, discard: r.discard?.id)
        }
        guard let groups = Solver.findOpening(hand: hand, contract: c, config: state.config) else { return nil }
        return .open(groups: groups.map { $0.map { $0.id } }, discard: nil)
    }

    static func choosePlay(_ state: GameState, _ seat: Int) -> Action {
        let p = state.players[seat]
        let skill = skill(p.botLevel)
        if !p.opened {
            // Going out from the hand ends the hand, so nobody hesitates with that.
            let waits = !state.contract.goOutFromHand && dice(state, seat, salt: 2) < skill.hesitatesToOpen
            if state.canOpenNow(seat: seat), !waits, let open = opening(p.hand, state) { return open }
        } else if state.canLayOff(seat: seat), dice(state, seat, salt: 3) >= skill.forgetsTheTable {
            if let group = bestNewGroup(state, seat) { return .newGroup(cards: group.map { $0.id }) }
            if let move = bestLayOff(state, seat) { return move }
        }
        return .discard(card: chooseDiscard(state, seat))
    }

    /// The best further set or run to lay down after opening. Jokers are spent only when a group needs one.
    static func bestNewGroup(_ state: GameState, _ seat: Int) -> [Card]? {
        guard state.canLayNewGroup(seat: seat) else { return nil }
        let p = state.players[seat]
        let naturals = p.hand.filter { !$0.isJoker }
        if let g = Solver.bestGroups(naturals: naturals, jokers: [], config: state.config).first { return g }
        let jokers = p.hand.filter { $0.isJoker && !p.frozenJokers.contains($0.id) }
        guard !jokers.isEmpty else { return nil }
        return Solver.bestGroups(naturals: naturals, jokers: jokers, config: state.config).first { g in g.contains { $0.isJoker } }
    }

    static func bestLayOff(_ state: GameState, _ seat: Int) -> Action? {
        let p = state.players[seat]
        var swap: Action?
        for card in p.hand where !card.isJoker {
            for meld in state.melds {
                for opt in meld.options(for: card, config: state.config) {
                    if case .swap = opt {
                        if swap == nil { swap = .layOff(card: card.id, meld: meld.id, option: opt) }
                    } else {
                        return .layOff(card: card.id, meld: meld.id, option: opt)
                    }
                }
            }
        }
        // A joker is worth 25 points in the hand but doubles the hand when it is the very last card. Keep it for that,
        // unless somebody else is about to finish.
        if let joker = p.hand.first(where: { $0.isJoker && !p.frozenJokers.contains($0.id) }) {
            let danger = state.players.contains { $0.id != seat && $0.opened && $0.hand.count <= 3 }
            if p.hand.count == 1 || danger {
                for meld in state.melds {
                    if let opt = meld.options(for: joker, config: state.config).first { return .layOff(card: joker.id, meld: meld.id, option: opt) }
                }
            }
        }
        // Swapping a joker off the table keeps the number of cards the same: only worth it when the joker then makes a group.
        if let swap, case .layOff(let id, _, _) = swap, p.hand.count >= 3 {
            let rest = p.hand.filter { $0.id != id && !$0.isJoker }
            let joker = Card(id: -2, suit: nil, rank: 0)
            if !Solver.bestGroups(naturals: rest, jokers: [joker], config: state.config).isEmpty { return swap }
        }
        return nil
    }

    // MARK: Throwing away

    static func chooseDiscard(_ state: GameState, _ seat: Int) -> Int {
        let ranked = discardOrder(state, seat)
        let p = state.players[seat]
        let chance = skill(p.botLevel).throwsWrongCard, roll = dice(state, seat, salt: 4)
        guard ranked.count > 3, roll < chance else { return ranked[0] }
        // An ordinary player throws the second best card; a learner the second, third or fourth best.
        return ranked[p.botLevel == .easy ? 1 + min(2, Int(roll / chance * 3)) : 1]
    }

    /// The seat's cards from "throw this first" to "keep this": ids.
    static func discardOrder(_ state: GameState, _ seat: Int) -> [Int] {
        let p = state.players[seat]
        let hand = p.hand
        let hard = p.botLevel == .hard
        let naturals = hand.filter { !$0.isJoker }
        var value: [Int: Double] = [:]
        let feeds = nextPlayerCanAdd(state, seat)
        if p.opened {
            for c in hand {
                if c.isJoker { value[c.id] = 900; continue }
                value[c.id] = Double(layOffPotential(c, state)) * 6 + Double(fragment(c, naturals)) * 5 - Double(c.penalty)
                    + (hard && feeds(c) ? 4 : 0)
            }
        } else if state.contract.goOutFromHand {
            for c in hand {
                if c.isJoker { value[c.id] = 900; continue }
                let without = Planner.loose(hand.filter { $0.id != c.id }, config: state.config)
                value[c.id] = Double(without) * 40 + Double(fragment(c, naturals)) * 4 - Double(c.penalty) * 0.2
            }
        } else {
            // First by how far the hand would be from opening. Only where that is equal, look at the finer points: the
            // cards still out there (hard), how well the card goes with the others, and its penalty.
            var distance: [Int: Int] = [:]          // two copies of a card are worth the same
            for c in naturals {
                guard let key = Planner.index(c), distance[key] == nil else { continue }
                distance[key] = Planner.missing(hand.filter { $0.id != c.id }, contract: state.contract, config: state.config)
            }
            let nearest = distance.values.min() ?? 0
            let seen = hard ? Planner.seenCards(state, seat: seat) : []
            var outs: [Int: Int] = [:]
            for c in hand {
                guard let key = Planner.index(c), let far = distance[key] else { value[c.id] = 900; continue }
                var v = Double(far) * 100
                if hard && far == nearest {
                    if outs[key] == nil {
                        outs[key] = Planner.outs(hand.filter { $0.id != c.id }, contract: state.contract, config: state.config, seen: seen)
                    }
                    v -= Double(outs[key]!) * 1.5
                }
                v += Double(fragment(c, naturals)) * 3 - Double(c.penalty) * 0.5 + (hard && feeds(c) ? 5 : 0)
                value[c.id] = v
            }
        }
        return hand.sorted { (value[$0.id]!, $0.id) < (value[$1.id]!, $1.id) }.map { $0.id }
    }

    /// Whether the next player, if they have opened, could put this card on the table at once.
    private static func nextPlayerCanAdd(_ state: GameState, _ seat: Int) -> (Card) -> Bool {
        let next = state.players[(seat + 1) % state.players.count]
        guard next.opened else { return { _ in false } }
        return { c in state.melds.contains { !$0.options(for: c, config: state.config).isEmpty } }
    }

    /// How well a card goes with the rest of the hand, whatever the contract asks for.
    static func fragment(_ card: Card, _ hand: [Card]) -> Int {
        var score = 0
        for o in hand where o.id != card.id {
            if o.rank == card.rank { score += o.suit != card.suit ? 2 : 0 }
            else if o.suit == card.suit {
                let d = min(abs(o.rank - card.rank), 13 - abs(o.rank - card.rank))
                if d == 1 { score += 2 } else if d == 2 { score += 1 }
            }
        }
        return score
    }

    /// After opening: how likely the card is to find a place on the table later.
    static func layOffPotential(_ c: Card, _ state: GameState) -> Int {
        var score = 0
        for m in state.melds {
            if !m.options(for: c, config: state.config).isEmpty { score += 5 }
            switch m.kind {
            case .run where m.suit == c.suit:
                for pos in [m.low - 2, m.low - 1, m.highPosition + 1, m.highPosition + 2] where pos >= 1 && pos <= 14 && c.matches(position: pos) {
                    score += 1
                }
            case .set where m.rank == c.rank && m.cards.count < 4:
                score += 1
            default: break
            }
        }
        return score
    }
}
