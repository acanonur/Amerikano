package com.amerikano.core

import com.amerikano.core.Move.Kind

/** The position after a move. Throws a [GameError] when the move is not allowed. */
fun GameState.applying(action: Action, seat: Int): GameState {
    if (seat !in players.indices) throw GameError.InvalidCard()
    val next = copy()
    when (action) {
        Action.DrawDeck -> next.drawFromDeck(seat)
        Action.DrawDiscard -> next.drawFromDiscard(seat)
        Action.Claim -> next.claim(seat)
        is Action.Open -> next.open(seat, action.groups, action.discard)
        is Action.LayOff -> next.layOff(seat, action.card, action.meld, action.option)
        is Action.NewGroup -> next.newGroup(seat, action.cards)
        is Action.Discard -> next.discardCard(seat, action.card)
        Action.NextHand -> next.nextHand()
        Action.MoreTime, Action.LeaveTable, Action.ImBack, Action.PassClaim -> throw GameError.WrongPhase()
    }
    return next
}

fun GameState.allows(action: Action, seat: Int): Boolean =
    try { applying(action, seat); true } catch (_: GameError) { false }

private fun GameState.mustBe(wanted: Phase, seat: Int) {
    if (phase != wanted) throw GameError.WrongPhase()
    if (seat != current) throw GameError.NotYourTurn()
}

private fun GameState.beginTurn(seat: Int) {
    update(seat) { it.copy(turnsTaken = it.turnsTaken + 1, frozenJokers = emptyList()) }
    discardFresh = false
    asking = null
    phase = Phase.play
}

/** An empty deck is filled with the thrown cards, all but the last one. At most twice: after that the hand is stuck and ends. */
private val GameState.deckComesBack: Boolean get() = deck.isEmpty() && discard.size > 1 && reshuffles < 2

/** How many cards there are to draw. The thrown cards count as soon as they are the next deck. */
val GameState.cardsToDraw: Int get() = if (deckComesBack) discard.size - 1 else deck.size

private fun GameState.refillDeckIfNeeded() {
    if (!deckComesBack) return
    reshuffles += 1
    val cards = discard.dropLast(1).toMutableList()
    cards.shuffleLikeSwift(seed?.let {
        SeededBits(it xor (handIndex.toULong() * 0xD1B5_4A32_D192_ED03uL) xor reshuffles.toULong())
    } ?: SystemBits)
    deck = cards
    discard = listOf(discard.last())
}

private fun GameState.drawFromDeck(seat: Int) {
    mustBe(Phase.draw, seat)
    refillDeckIfNeeded()
    val card = deck.lastOrNull()
    if (card == null) {
        val best = players.indices.minByOrNull { players[it].hand.points() }
        finishHand(best, "Deste bitti; en az puanlı el kazandı")
        return
    }
    deck = deck.dropLast(1)
    update(seat) { it.copy(hand = it.hand + card) }
    note(seat, Kind.drawDeck)
    beginTurn(seat)
}

private fun GameState.drawFromDiscard(seat: Int) {
    mustBe(Phase.draw, seat)
    val card = discard.lastOrNull() ?: throw GameError.DeckEmpty()
    discard = discard.dropLast(1)
    update(seat) { it.copy(hand = it.hand + card) }
    note(seat, Kind.drawDiscard, card)
    beginTurn(seat)
}

private fun GameState.claim(seat: Int) {
    if (phase != Phase.draw || !discardFresh || discard.isEmpty()) throw GameError.ClaimNotAllowed("Alınacak kart yok.")
    if (seat == current || seat == lastDiscardBy) throw GameError.ClaimNotAllowed("Bu kartı ortadan alamazsın.")
    if (players[seat].claimsUsed >= config.outOfTurnPickLimit) throw GameError.ClaimNotAllowed("Ortadan alma hakkın bitti.")
    val card = discard.last()
    discard = discard.dropLast(1)
    val taken = mutableListOf(card)
    if (config.outOfTurnPickExtraCard) {
        refillDeckIfNeeded()
        deck.lastOrNull()?.let { taken.add(it); deck = deck.dropLast(1) }
    }
    update(seat) { it.copy(hand = it.hand + taken, claimsUsed = it.claimsUsed + 1) }
    discardFresh = false
    asking = null
    note(seat, Kind.claim, card)
    addLog("${players[seat].name} ortadan aldı (${card.label})")
}

private fun GameState.open(seat: Int, groups: List<List<Int>>, discardID: Int?) {
    mustBe(Phase.play, seat)
    if (players[seat].opened) throw GameError.InvalidOpening("Zaten açtın.")
    if (!canOpenNow(seat)) throw GameError.CannotOpenYet()

    val hand = players[seat].hand
    val used = HashSet<Int>()
    val built = ArrayList<Meld>()
    val c = contract
    val allowJokers = if (c.goOutFromHand) config.jokerInGoOut else config.jokerInFirstMeld
    for (ids in groups) {
        val cards = pick(seat, ids, used)
        val meld = Meld.make(cards, allowJokers || (config.jokerInPairs && cards.size == 2), config, seat, nextMeldID + built.size)
            ?: throw GameError.InvalidOpening(
                if (cards.any { it.isJoker } && !allowJokers) "İlk açılışta joker kullanılamaz."
                else "Geçersiz grup: ${cards.joinToString(" ") { it.label }}")
        built.add(meld)
    }

    var finalDiscard: Card? = null
    if (c.goOutFromHand) {
        if (built.isEmpty() || built.any { it.kind == GroupKind.pair }) throw GameError.InvalidOpening("Arabitişte tüm kartlar küt/seri olmalı.")
        val rest = hand.filter { it.id !in used }
        if (rest.isEmpty()) {
            if (discardID != null) throw GameError.InvalidCard()
        } else {
            if (rest.size != 1 || discardID != rest[0].id) {
                throw GameError.InvalidOpening("Arabitişte elindeki tüm kartlar açılmalı (en fazla 1 kart atılabilir).")
            }
            finalDiscard = rest[0]
        }
    } else {
        val need = c.expanded.map { "${it.kind}${it.size}" }.sorted()
        val have = built.map { "${it.kind}${it.cards.size}" }.sorted()
        if (need != have) throw GameError.InvalidOpening("Açılış bu elin kontratına (${c.name}) uymuyor.")
    }

    melds = melds + built
    nextMeldID += built.size
    update(seat) { p -> p.copy(hand = p.hand.filter { it.id !in used }, opened = true, openedTurn = p.turnsTaken) }
    note(seat, Kind.open, count = built.sumOf { it.cards.size })
    addLog("${players[seat].name} açtı")

    finalDiscard?.let { d ->
        update(seat) { p -> p.copy(hand = p.hand.filter { it.id != d.id }) }
        discard = discard + d
        note(seat, Kind.discard, d)
        lastCardWasJoker = d.isJoker
    }
    if (c.firstToOpenWins) {        // what is left is thrown away
        discard = discard + players[seat].hand
        update(seat) { it.copy(hand = emptyList()) }
    }
    if (players[seat].hand.isEmpty()) finishHand(seat, if (c.goOutFromHand) "Arabitiş" else "Elini bitirdi", c.goOutFromHand)
}

/** The seat's cards with these ids, each at most once in the whole move. */
private fun GameState.pick(seat: Int, ids: List<Int>, used: HashSet<Int>): List<Card> = ids.map { id ->
    val card = players[seat].hand.firstOrNull { it.id == id }
    if (card == null || !used.add(id)) throw GameError.InvalidCard()
    if (card.isJoker && id in players[seat].frozenJokers) throw GameError.FrozenJoker()
    card
}

private fun GameState.newGroup(seat: Int, ids: List<Int>) {
    mustBe(Phase.play, seat)
    if (!players[seat].opened) throw GameError.InvalidOpening("Önce açmalısın.")
    if (!config.newGroupsAfterOpening) throw GameError.InvalidOpening("Bu oyunda açtıktan sonra yeni grup açılmıyor.")
    if (!canLayNewGroup(seat)) throw GameError.InvalidOpening("Açtıktan sonra 1 tur beklemelisin.")
    val used = HashSet<Int>()
    val cards = pick(seat, ids, used)
    val meld = Meld.make(cards, allowJokers = true, config = config, owner = seat, id = nextMeldID)
    if (meld == null || meld.kind == GroupKind.pair) {
        throw GameError.InvalidOpening("Geçersiz grup: ${cards.joinToString(" ") { it.label }}")
    }
    nextMeldID += 1
    melds = melds + meld
    update(seat) { p -> p.copy(hand = p.hand.filter { it.id !in used }) }
    note(seat, Kind.newGroup, count = cards.size)
    addLog("${players[seat].name} yeni grup açtı")
    if (players[seat].hand.isEmpty()) {
        lastCardWasJoker = false
        finishHand(seat, "Elini bitirdi")
    }
}

private fun GameState.layOff(seat: Int, cardID: Int, meldID: Int, option: LayOffOption) {
    mustBe(Phase.play, seat)
    if (!players[seat].opened) throw GameError.CannotLayOff("Önce açmalısın.")
    if (!canLayOff(seat)) throw GameError.CannotLayOff("Açtıktan sonra işlemek için 1 tur beklemelisin.")
    val card = players[seat].hand.firstOrNull { it.id == cardID } ?: throw GameError.InvalidCard()
    if (card.isJoker && cardID in players[seat].frozenJokers) throw GameError.FrozenJoker()
    val target = melds.firstOrNull { it.id == meldID } ?: throw GameError.CannotLayOff("Grup bulunamadı.")
    if (option !in target.options(card, config)) throw GameError.CannotLayOff("Bu kart oraya işlenemez.")
    val (changed, joker) = target.applying(option, card)
    melds = melds.map { if (it.id == meldID) changed else it }
    update(seat) { p -> p.copy(hand = p.hand.filter { it.id != cardID }) }
    if (joker != null) {
        update(seat) { p ->
            p.copy(hand = p.hand + joker, frozenJokers = if (config.jokerSwapWaitTurns > 0) p.frozenJokers + joker.id else p.frozenJokers)
        }
        note(seat, Kind.swapJoker, card)
        addLog("${players[seat].name} jokeri aldı")
    } else {
        note(seat, Kind.layOff, card)
        addLog("${players[seat].name} ${card.label} işledi")
    }
    if (players[seat].hand.isEmpty()) {
        lastCardWasJoker = card.isJoker
        finishHand(seat, "Elini bitirdi")
    }
}

private fun GameState.discardCard(seat: Int, cardID: Int) {
    mustBe(Phase.play, seat)
    val card = players[seat].hand.firstOrNull { it.id == cardID } ?: throw GameError.InvalidCard()
    update(seat) { p -> p.copy(hand = p.hand.filter { it.id != cardID }) }
    discard = discard + card
    note(seat, Kind.discard, card)
    lastDiscardBy = seat
    discardFresh = true
    if (players[seat].hand.isEmpty()) {
        lastCardWasJoker = card.isJoker
        finishHand(seat, "Elini bitirdi")
        return
    }
    current = (current + 1) % players.size
    phase = Phase.draw
    turnDeadline = null
}

private fun GameState.finishHand(winner: Int?, reason: String, goOut: Boolean = false) {
    var multiplier = 1
    var why = reason
    if (winner != null) {
        val nobodyElseOpened = players.indices.all { it == winner || !players[it].opened }
        if (goOut && config.doubleIfGoOutFromHand) { multiplier = 2; why = "Arabitiş (×2)" }
        else if (lastCardWasJoker && config.doubleIfJokerFinish) { multiplier = 2; why = "Jokerle bitiş (×2)" }
        else if (nobodyElseOpened && config.doubleIfNobodyOpened) { multiplier = 2; why = "Kimse açamadan bitti (×2)" }
    }
    val points = players.mapIndexed { i, p ->
        if (i == winner) 0 else p.hand.points() * multiplier + if (p.opened) 0 else config.notOpenedPenalty
    }
    players = players.mapIndexed { i, p ->
        p.copy(totalScore = p.totalScore + points[i], handScores = p.handScores + points[i], handsWon = p.handsWon + if (i == winner) 1 else 0)
    }
    if (winner != null) lastWinnerSeat = winner
    lastResult = HandResult(winner, points, multiplier, why, players.map { it.hand })
    addLog(winner?.let { "${players[it].name} eli bitirdi" } ?: "El berabere bitti")
    phase = Phase.handOver
}

private fun GameState.nextHand() {
    if (phase != Phase.handOver) throw GameError.WrongPhase()
    if (handIndex + 1 >= contracts.size) phase = Phase.gameOver
    else { handIndex += 1; startHand() }
}
