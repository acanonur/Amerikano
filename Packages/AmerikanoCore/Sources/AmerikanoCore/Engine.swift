import Foundation

extension GameState {
    /// Bir hamleyi uygular. Hata durumunda durum değişmez.
    public mutating func apply(_ action: Action, by seat: Int) throws {
        var copy = self
        try copy.perform(action, by: seat)
        self = copy
    }

    private mutating func perform(_ action: Action, by seat: Int) throws {
        guard players.indices.contains(seat) else { throw GameError.invalidCard }
        switch action {
        case .drawDeck: try drawFromDeck(seat)
        case .drawDiscard: try drawFromDiscard(seat)
        case .claim: try claim(seat)
        case .open(let groups, let discardID): try open(seat, groups: groups, discardID: discardID)
        case .layOff(let card, let meld, let option): try layOff(seat, cardID: card, meldID: meld, option: option)
        case .newGroup(let cards): try newGroup(seat, ids: cards)
        case .discard(let card): try discardCard(seat, cardID: card)
        case .nextHand: try nextHand()
        // Table management of an online game: the host's session handles these, the rules engine never does.
        case .moreTime, .leaveTable, .imBack, .passClaim: throw GameError.wrongPhase
        }
    }

    // MARK: Çekme

    private mutating func beginTurn(_ seat: Int) {
        players[seat].turnsTaken += 1
        players[seat].frozenJokers = []
        discardFresh = false
        asking = nil
        phase = .play
    }

    /// An empty deck is filled with the thrown cards, all but the last one. At most twice: after that the hand is stuck and ends.
    private var deckComesBack: Bool { deck.isEmpty && discard.count > 1 && reshuffles < 2 }

    /// How many cards there are to draw. The thrown cards count as soon as they are the next deck.
    public var cardsToDraw: Int { deckComesBack ? discard.count - 1 : deck.count }

    private mutating func refillDeckIfNeeded() {
        guard deckComesBack else { return }
        reshuffles += 1
        let top = discard.removeLast()
        if let seed {      // a game with a seed stays reproducible to the end
            var rng = SeededRNG(seed: seed ^ (UInt64(handIndex) &* 0xD1B5_4A32_D192_ED03) ^ UInt64(reshuffles))
            deck = discard.shuffled(using: &rng)
        } else {
            deck = discard.shuffled()
        }
        discard = [top]
    }

    private mutating func drawFromDeck(_ seat: Int) throws {
        guard phase == .draw else { throw GameError.wrongPhase }
        guard seat == current else { throw GameError.notYourTurn }
        refillDeckIfNeeded()
        guard let card = deck.popLast() else {
            // Kilitlenen el: eldeki ceza puanı en düşük oyuncu eli alır.
            let best = players.indices.min { a, b in
                players[a].hand.reduce(0) { $0 + $1.penalty } < players[b].hand.reduce(0) { $0 + $1.penalty }
            }
            finishHand(winner: best, reason: "Deste bitti; en az puanlı el kazandı")
            return
        }
        players[seat].hand.append(card)
        note(seat, .drawDeck)
        beginTurn(seat)
    }

    private mutating func drawFromDiscard(_ seat: Int) throws {
        guard phase == .draw else { throw GameError.wrongPhase }
        guard seat == current else { throw GameError.notYourTurn }
        guard let card = discard.popLast() else { throw GameError.deckEmpty }
        players[seat].hand.append(card)
        note(seat, .drawDiscard, card: card)
        beginTurn(seat)
    }

    private mutating func claim(_ seat: Int) throws {
        guard phase == .draw, discardFresh, !discard.isEmpty else { throw GameError.claimNotAllowed("Alınacak kart yok.") }
        guard seat != current, seat != lastDiscardBy else { throw GameError.claimNotAllowed("Bu kartı ortadan alamazsın.") }
        guard players[seat].claimsUsed < config.outOfTurnPickLimit else { throw GameError.claimNotAllowed("Ortadan alma hakkın bitti.") }
        let card = discard.removeLast()
        players[seat].hand.append(card)
        if config.outOfTurnPickExtraCard {
            refillDeckIfNeeded()
            if let extra = deck.popLast() { players[seat].hand.append(extra) }
        }
        players[seat].claimsUsed += 1
        discardFresh = false
        asking = nil
        note(seat, .claim, card: card)
        addLog("\(players[seat].name) ortadan aldı (\(card.label))")
    }

    // MARK: Açma

    private mutating func open(_ seat: Int, groups: [[Int]], discardID: Int?) throws {
        guard phase == .play else { throw GameError.wrongPhase }
        guard seat == current else { throw GameError.notYourTurn }
        guard !players[seat].opened else { throw GameError.invalidOpening("Zaten açtın.") }
        guard canOpenNow(seat: seat) else { throw GameError.cannotOpenYet }

        let hand = players[seat].hand
        let handByID = Dictionary(uniqueKeysWithValues: hand.map { ($0.id, $0) })
        var used = Set<Int>()
        var built: [Meld] = []
        let c = contract

        for ids in groups {
            var cards: [Card] = []
            for id in ids {
                guard let card = handByID[id], used.insert(id).inserted else { throw GameError.invalidCard }
                if card.isJoker && players[seat].frozenJokers.contains(id) { throw GameError.frozenJoker }
                cards.append(card)
            }
            let allowJokers = c.goOutFromHand ? config.jokerInGoOut : config.jokerInFirstMeld
            guard let meld = Meld.make(from: cards, allowJokers: allowJokers || (config.jokerInPairs && cards.count == 2),
                                       config: config, owner: seat, id: nextMeldID + built.count) else {
                throw GameError.invalidOpening(cards.contains { $0.isJoker } && !allowJokers
                    ? "İlk açılışta joker kullanılamaz." : "Geçersiz grup: \(cards.map { $0.label }.joined(separator: " "))")
            }
            built.append(meld)
        }

        var finalDiscard: Card?
        if c.goOutFromHand {
            guard built.allSatisfy({ $0.kind != .pair }), !built.isEmpty else {
                throw GameError.invalidOpening("Arabitişte tüm kartlar küt/seri olmalı.")
            }
            let rest = hand.filter { !used.contains($0.id) }
            if rest.isEmpty {
                guard discardID == nil else { throw GameError.invalidCard }
            } else {
                guard rest.count == 1, discardID == rest[0].id else {
                    throw GameError.invalidOpening("Arabitişte elindeki tüm kartlar açılmalı (en fazla 1 kart atılabilir).")
                }
                finalDiscard = rest[0]
            }
        } else {
            let need = c.expanded.map { "\($0.kind.rawValue)\($0.size)" }.sorted()
            let have = built.map { "\($0.kind.rawValue)\($0.cards.count)" }.sorted()
            if need != have {
                throw GameError.invalidOpening("Açılış bu elin kontratına (\(c.name)) uymuyor.")
            }
        }

        for i in built.indices { built[i].id = nextMeldID; nextMeldID += 1 }
        melds.append(contentsOf: built)
        players[seat].hand.removeAll { used.contains($0.id) }
        players[seat].opened = true
        players[seat].openedTurn = players[seat].turnsTaken
        note(seat, .open, count: built.reduce(0) { $0 + $1.cards.count })
        addLog("\(players[seat].name) açtı")

        if let d = finalDiscard {
            players[seat].hand.removeAll { $0.id == d.id }
            discard.append(d)
            note(seat, .discard, card: d)
            lastCardWasJoker = d.isJoker
        }
        if c.firstToOpenWins {      // what is left is thrown away
            discard.append(contentsOf: players[seat].hand)
            players[seat].hand = []
        }
        if players[seat].hand.isEmpty {
            finishHand(winner: seat, reason: c.goOutFromHand ? "Arabitiş" : "Elini bitirdi", goOut: c.goOutFromHand)
        }
    }

    // MARK: Yeni grup (açtıktan sonra)

    /// Once the contract is open, further sets and runs may be laid down on later turns, with jokers if the player
    /// likes. Pairs are not groups of their own outside a pairs contract.
    private mutating func newGroup(_ seat: Int, ids: [Int]) throws {
        guard phase == .play else { throw GameError.wrongPhase }
        guard seat == current else { throw GameError.notYourTurn }
        guard players[seat].opened else { throw GameError.invalidOpening("Önce açmalısın.") }
        guard config.newGroupsAfterOpening else { throw GameError.invalidOpening("Bu oyunda açtıktan sonra yeni grup açılmıyor.") }
        guard canLayNewGroup(seat: seat) else { throw GameError.invalidOpening("Açtıktan sonra 1 tur beklemelisin.") }
        var used = Set<Int>()
        var cards: [Card] = []
        for id in ids {
            guard let card = players[seat].hand.first(where: { $0.id == id }), used.insert(id).inserted else { throw GameError.invalidCard }
            if card.isJoker && players[seat].frozenJokers.contains(id) { throw GameError.frozenJoker }
            cards.append(card)
        }
        guard var meld = Meld.make(from: cards, allowJokers: true, config: config, owner: seat), meld.kind != .pair else {
            throw GameError.invalidOpening("Geçersiz grup: \(cards.map { $0.label }.joined(separator: " "))")
        }
        meld.id = nextMeldID
        nextMeldID += 1
        melds.append(meld)
        players[seat].hand.removeAll { used.contains($0.id) }
        note(seat, .newGroup, count: cards.count)
        addLog("\(players[seat].name) yeni grup açtı")
        if players[seat].hand.isEmpty {
            lastCardWasJoker = false
            finishHand(winner: seat, reason: "Elini bitirdi")
        }
    }

    // MARK: İşleme

    private mutating func layOff(_ seat: Int, cardID: Int, meldID: Int, option: LayOffOption) throws {
        guard phase == .play else { throw GameError.wrongPhase }
        guard seat == current else { throw GameError.notYourTurn }
        guard players[seat].opened else { throw GameError.cannotLayOff("Önce açmalısın.") }
        guard canLayOff(seat: seat) else { throw GameError.cannotLayOff("Açtıktan sonra işlemek için 1 tur beklemelisin.") }
        guard let card = players[seat].hand.first(where: { $0.id == cardID }) else { throw GameError.invalidCard }
        if card.isJoker && players[seat].frozenJokers.contains(cardID) { throw GameError.frozenJoker }
        guard let mi = melds.firstIndex(where: { $0.id == meldID }) else { throw GameError.cannotLayOff("Grup bulunamadı.") }
        guard melds[mi].options(for: card, config: config).contains(option) else {
            throw GameError.cannotLayOff("Bu kart oraya işlenemez.")
        }
        players[seat].hand.removeAll { $0.id == cardID }
        if let joker = melds[mi].apply(option, card: card) {
            players[seat].hand.append(joker)
            if config.jokerSwapWaitTurns > 0 { players[seat].frozenJokers.append(joker.id) }
            note(seat, .swapJoker, card: card)
            addLog("\(players[seat].name) jokeri aldı")
        } else {
            note(seat, .layOff, card: card)
            addLog("\(players[seat].name) \(card.label) işledi")
        }
        if players[seat].hand.isEmpty {
            lastCardWasJoker = card.isJoker
            finishHand(winner: seat, reason: "Elini bitirdi")
        }
    }

    // MARK: Atma

    private mutating func discardCard(_ seat: Int, cardID: Int) throws {
        guard phase == .play else { throw GameError.wrongPhase }
        guard seat == current else { throw GameError.notYourTurn }
        guard let idx = players[seat].hand.firstIndex(where: { $0.id == cardID }) else { throw GameError.invalidCard }
        let card = players[seat].hand.remove(at: idx)
        discard.append(card)
        note(seat, .discard, card: card)
        lastDiscardBy = seat
        discardFresh = true
        if players[seat].hand.isEmpty {
            lastCardWasJoker = card.isJoker
            finishHand(winner: seat, reason: "Elini bitirdi")
            return
        }
        current = (current + 1) % players.count
        phase = .draw
        turnDeadline = nil
    }

    // MARK: El sonu

    mutating func finishHand(winner: Int?, reason: String, goOut: Bool = false) {
        let nobodyElseOpened = winner.map { w in players.indices.allSatisfy { $0 == w || !players[$0].opened } } ?? false
        var multiplier = 1
        var why = reason
        if winner != nil {
            if goOut && config.doubleIfGoOutFromHand { multiplier = 2; why = "Arabitiş (×2)" }
            else if lastCardWasJoker && config.doubleIfJokerFinish { multiplier = 2; why = "Jokerle bitiş (×2)" }
            else if nobodyElseOpened && config.doubleIfNobodyOpened { multiplier = 2; why = "Kimse açamadan bitti (×2)" }
        }
        var points: [Int] = []
        for i in players.indices {
            if i == winner { points.append(0); continue }
            var p = players[i].hand.reduce(0) { $0 + $1.penalty } * multiplier
            if !players[i].opened { p += config.notOpenedPenalty }
            points.append(p)
        }
        for i in players.indices {
            players[i].totalScore += points[i]
            players[i].handScores.append(points[i])
        }
        if let w = winner { players[w].handsWon += 1; lastWinnerSeat = w }
        lastResult = HandResult(winnerSeat: winner, points: points, multiplier: multiplier, reason: why,
                                remainingHands: players.map { $0.hand })
        addLog(winner.map { "\(players[$0].name) eli bitirdi" } ?? "El berabere bitti")
        phase = .handOver
    }

    private mutating func nextHand() throws {
        guard phase == .handOver else { throw GameError.wrongPhase }
        if handIndex + 1 >= contracts.count {
            phase = .gameOver
        } else {
            handIndex += 1
            startHand()
        }
    }
}
