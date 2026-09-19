import Foundation

/// Basit sezgisel bot. Duruma bakıp bir sonraki hamleyi döner.
public enum Bot {

    public static func nextAction(state: GameState, seat: Int) -> Action {
        let p = state.players[seat]
        switch state.phase {
        case .draw: return chooseDraw(state, seat)
        case .play: return choosePlay(state, seat)
        case .handOver, .gameOver:
            _ = p
            return .nextHand
        }
    }

    // MARK: Çekme

    static func chooseDraw(_ state: GameState, _ seat: Int) -> Action {
        guard let top = state.discard.last else { return .drawDeck }
        let p = state.players[seat]
        let hand = p.hand
        let wouldBeTurns = p.turnsTaken + 1
        if !p.opened && wouldBeTurns >= 2 && opening(hand + [top], state) != nil { return .drawDiscard }
        if p.opened {
            if state.melds.contains(where: { !$0.options(for: top, config: state.config).isEmpty }) && !top.isJoker { return .drawDiscard }
            return .drawDeck
        }
        if p.botLevel == .easy { return .drawDeck }
        let gain = usefulness(top, in: hand, contract: state.contract)
        return gain >= (p.botLevel == .hard ? 4 : 5) ? .drawDiscard : .drawDeck
    }

    /// Ortadan alma kararı (sadece işe yarıyorsa).
    public static func wantsClaim(state: GameState, seat: Int) -> Bool {
        let p = state.players[seat]
        guard p.botLevel != .easy, let top = state.discard.last, p.claimsUsed < state.config.outOfTurnPickLimit else { return false }
        guard !p.opened else { return false }
        if p.turnsTaken >= 1 && opening(p.hand + [top], state) != nil { return true }
        if p.botLevel == .hard {
            return usefulness(top, in: p.hand, contract: state.contract) >= 6 && p.claimsUsed < 2
        }
        return false
    }

    // MARK: Oynama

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
        if !p.opened {
            if state.canOpenNow(seat: seat), let open = opening(p.hand, state) { return open }
        } else if state.canLayOff(seat: seat), p.botLevel != .easy || Bool.random(),
                  let move = bestLayOff(state, seat) {
            return move
        }
        return .discard(card: chooseDiscard(state, seat))
    }

    static func bestLayOff(_ state: GameState, _ seat: Int) -> Action? {
        let p = state.players[seat]
        // Önce normal işlemeler, sonra joker değişimi.
        var swap: Action?
        for card in p.hand {
            if card.isJoker && !(p.hand.count == 1) { continue }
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
        return swap
    }

    static func chooseDiscard(_ state: GameState, _ seat: Int) -> Int {
        let p = state.players[seat]
        let hand = p.hand
        if p.botLevel == .easy {
            return hand.filter { !$0.isJoker }.randomElement()?.id ?? hand[0].id
        }
        var best = hand[0]
        var bestScore = Int.max
        for c in hand {
            var score: Int
            if c.isJoker { score = 1000 }
            else if p.opened { score = layOffPotential(c, state) * 10 - c.penalty }
            else { score = usefulness(c, in: hand, contract: state.contract) * 10 - c.penalty }
            if score < bestScore { bestScore = score; best = c }
        }
        return best.id
    }

    /// Açmış oyuncu için: kartın ileride masadaki gruplara işlenme ihtimali.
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

    // MARK: Yararlılık

    /// Kartın elin geri kalanıyla ne kadar grup potansiyeli olduğu.
    static func usefulness(_ card: Card, in hand: [Card], contract: Contract) -> Int {
        if card.isJoker { return 100 }
        let usesSet = contract.requirements.contains { $0.kind == .set }
        let usesRun = contract.requirements.contains { $0.kind == .run }
        let usesPair = contract.requirements.contains { $0.kind == .pair }
        let goOut = contract.goOutFromHand
        var score = 0
        for o in hand where o.id != card.id {
            if o.isJoker { continue }
            if o.rank == card.rank {
                if usesPair { score += 3 }
                if (usesSet || goOut) && o.suit != card.suit { score += 2 }
                if usesRun && o.suit == card.suit { score += 0 }
            }
            if (usesRun || goOut), o.suit == card.suit {
                let d = min(abs(o.rank - card.rank), 13 - abs(o.rank - card.rank))
                if d == 1 { score += 2 } else if d == 2 { score += 1 }
            }
        }
        return score
    }
}
