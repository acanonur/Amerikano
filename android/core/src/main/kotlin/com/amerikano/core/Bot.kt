package com.amerikano.core

import kotlin.math.abs

/**
 * The computer players. Everything follows from the cards a real player in that seat could see, and the same situation
 * always gives the same move. `easy` plays like somebody who is still learning, `normal` plans but slips like an
 * ordinary player, `hard` makes no slips and counts the cards that are still out there.
 */
object Bot {

    internal class Skill(val missesUsefulCard: Double, val hesitatesToOpen: Double, val forgetsTheTable: Double, val throwsWrongCard: Double)

    internal fun skill(level: BotLevel): Skill = when (level) {
        BotLevel.easy -> Skill(0.45, 0.45, 0.35, 0.60)
        BotLevel.normal -> Skill(0.25, 0.25, 0.20, 0.30)
        BotLevel.hard -> Skill(0.0, 0.0, 0.0, 0.0)
    }

    fun nextAction(state: GameState, seat: Int): Action = when (state.phase) {
        Phase.draw -> chooseDraw(state, seat)
        Phase.play -> choosePlay(state, seat)
        Phase.handOver, Phase.gameOver -> Action.NextHand
    }

    /** What the host plays for a person whose time ran out: a draw from the deck, then one discard. Never more. */
    fun timeoutAction(state: GameState, seat: Int): Action? {
        if (seat !in state.players.indices || state.current != seat) return null
        return when (state.phase) {
            Phase.draw -> Action.DrawDeck
            Phase.play -> if (state.players[seat].hand.isEmpty()) null else Action.Discard(chooseDiscard(state, seat))
            Phase.handOver, Phase.gameOver -> null
        }
    }

    /** A small dice with a fixed result for every situation. */
    private fun dice(state: GameState, seat: Int, salt: Int): Double {
        var h = 0xCBF2_9CE4_8422_2325uL xor salt.toULong()
        fun mix(v: Int) { h = (h xor v.toLong().toULong()) * 0x0000_0100_0000_01B3uL }
        mix(seat); mix(state.handIndex); mix(state.players[seat].turnsTaken); mix(state.deck.size)
        for (c in state.players[seat].hand) mix(c.id)
        return (SeededBits(h).next() shr 11).toDouble() / (1L shl 53).toDouble()
    }

    // MARK: Drawing

    internal fun chooseDraw(state: GameState, seat: Int): Action {
        val top = state.discard.lastOrNull() ?: return Action.DrawDeck
        val p = state.players[seat]
        val config = state.config
        if (p.opened) {
            if (top.isJoker) return Action.DrawDeck
            val fits = state.melds.any { it.options(top, config).isNotEmpty() }
            return if (fits || Planner.helps(top, p.hand, true, state.contract, config)) Action.DrawDiscard else Action.DrawDeck
        }
        if (top.isJoker) return if (p.botLevel == BotLevel.easy) Action.DrawDeck else Action.DrawDiscard
        if (state.contract.goOutFromHand) {
            return if (Planner.loose(p.hand + top, config) <= Planner.loose(p.hand, config)) Action.DrawDiscard else Action.DrawDeck
        }
        val now = Planner.missing(p.hand, state.contract, config)
        val then = Planner.missing(p.hand + top, state.contract, config)
        if (then >= now) return Action.DrawDeck
        // Everybody sees a card that makes the opening possible; other useful cards are sometimes missed.
        return if (then > 0 && dice(state, seat, 1) < skill(p.botLevel).missesUsefulCard) Action.DrawDeck else Action.DrawDiscard
    }

    /** Taking the thrown card out of turn costs an extra card, so it has to be worth it. */
    fun wantsClaim(state: GameState, seat: Int): Boolean {
        val p = state.players[seat]
        val top = state.discard.lastOrNull() ?: return false
        if (p.botLevel == BotLevel.easy || p.claimsUsed >= state.config.outOfTurnPickLimit) return false
        if (top.isHidden || !(p.turnsTaken >= 1 || top.isJoker)) return false
        val hard = p.botLevel == BotLevel.hard
        if (p.opened) return hard && !top.isJoker && Planner.helps(top, p.hand, true, state.contract, state.config)
        if (top.isJoker) return state.contract.goOutFromHand
        if (!Planner.helps(top, p.hand, false, state.contract, state.config)) return false
        if (state.contract.goOutFromHand) return hard
        val then = Planner.missing(p.hand + top, state.contract, state.config)
        return then == 0 || (hard && then == 1 && p.claimsUsed < 2)
    }

    // MARK: Playing

    internal fun opening(hand: List<Card>, state: GameState): Action.Open? {
        if (state.contract.goOutFromHand) {
            return Solver.findGoOut(hand, state.config)?.let { r -> Action.Open(r.groups.map { it.ids }, r.discard?.id) }
        }
        return Solver.findOpening(hand, state.contract, state.config)?.let { g -> Action.Open(g.map { it.ids }, null) }
    }

    internal fun choosePlay(state: GameState, seat: Int): Action {
        val p = state.players[seat]
        val skill = skill(p.botLevel)
        if (!p.opened) {
            val waits = !state.contract.goOutFromHand && dice(state, seat, 2) < skill.hesitatesToOpen
            if (state.canOpenNow(seat) && !waits) opening(p.hand, state)?.let { return it }
        } else if (state.canLayOff(seat) && dice(state, seat, 3) >= skill.forgetsTheTable) {
            bestNewGroup(state, seat)?.let { return Action.NewGroup(it.ids) }
            bestLayOff(state, seat)?.let { return it }
        }
        return Action.Discard(chooseDiscard(state, seat))
    }

    /** The best further set or run after opening. Jokers are spent only when a group needs one. */
    private fun bestNewGroup(state: GameState, seat: Int): List<Card>? {
        if (!state.canLayNewGroup(seat)) return null
        val p = state.players[seat]
        val naturals = p.hand.filter { !it.isJoker }
        Solver.bestGroups(naturals, emptyList(), state.config).firstOrNull()?.let { return it }
        val jokers = p.hand.filter { it.isJoker && it.id !in p.frozenJokers }
        if (jokers.isEmpty()) return null
        return Solver.bestGroups(naturals, jokers, state.config).firstOrNull { g -> g.any { it.isJoker } }
    }

    internal fun bestLayOff(state: GameState, seat: Int): Action.LayOff? {
        val p = state.players[seat]
        var swap: Action.LayOff? = null
        for (card in p.hand) if (!card.isJoker) for (meld in state.melds) for (opt in meld.options(card, state.config)) {
            if (opt !is LayOffOption.Swap) return Action.LayOff(card.id, meld.id, opt)
            if (swap == null) swap = Action.LayOff(card.id, meld.id, opt)
        }
        // A joker costs 25 points in the hand but doubles the hand when it is the very last card: keep it for that,
        // unless somebody else is about to finish.
        p.hand.firstOrNull { it.isJoker && it.id !in p.frozenJokers }?.let { joker ->
            val danger = state.players.any { it.id != seat && it.opened && it.hand.size <= 3 }
            if (p.hand.size == 1 || danger) for (meld in state.melds) {
                meld.options(joker, state.config).firstOrNull()?.let { return Action.LayOff(joker.id, meld.id, it) }
            }
        }
        // Swapping a joker off the table keeps the number of cards the same: only worth it when it then makes a group.
        if (swap != null && p.hand.size >= 3) {
            val rest = p.hand.filter { it.id != swap.card && !it.isJoker }
            if (Solver.bestGroups(rest, listOf(Card(-2, null, 0)), state.config).isNotEmpty()) return swap
        }
        return null
    }

    // MARK: Throwing away

    internal fun chooseDiscard(state: GameState, seat: Int): Int {
        val ranked = discardOrder(state, seat)
        val level = state.players[seat].botLevel
        val chance = skill(level).throwsWrongCard
        val roll = dice(state, seat, 4)
        if (ranked.size <= 3 || roll >= chance) return ranked[0]
        // An ordinary player throws the second best card; a learner the second, third or fourth best.
        return ranked[if (level == BotLevel.easy) 1 + minOf(2, (roll / chance * 3).toInt()) else 1]
    }

    /** The seat's cards from "throw this first" to "keep this". */
    internal fun discardOrder(state: GameState, seat: Int): List<Int> {
        val p = state.players[seat]
        val hand = p.hand
        val hard = p.botLevel == BotLevel.hard
        val naturals = hand.filter { !it.isJoker }
        val next = state.players[(seat + 1) % state.players.size]
        fun feeds(c: Card) = hard && next.opened && state.melds.any { it.options(c, state.config).isNotEmpty() }
        val value = HashMap<Int, Double>()
        if (p.opened) {
            for (c in hand) value[c.id] = if (c.isJoker) 900.0 else
                layOffPotential(c, state) * 6.0 + fragment(c, naturals) * 5.0 - c.penalty + if (feeds(c)) 4 else 0
        } else if (state.contract.goOutFromHand) {
            for (c in hand) value[c.id] = if (c.isJoker) 900.0 else
                Planner.loose(hand.filter { it.id != c.id }, state.config) * 40.0 + fragment(c, naturals) * 4.0 - c.penalty * 0.2
        } else {
            // First by how far the hand would be from opening; only where that is equal, by the finer points.
            val distance = HashMap<Int, Int>()              // two copies of a card are worth the same
            for (c in naturals) {
                val key = Planner.index(c) ?: continue
                if (key !in distance) distance[key] = Planner.missing(hand.filter { it.id != c.id }, state.contract, state.config)
            }
            val nearest = distance.values.minOrNull() ?: 0
            val seen = if (hard) Planner.seenCards(state, seat) else IntArray(0)
            val outs = HashMap<Int, Int>()
            for (c in hand) {
                val key = Planner.index(c)
                val far = key?.let { distance[it] }
                if (far == null) { value[c.id] = 900.0; continue }
                var v = far * 100.0
                if (hard && far == nearest) {
                    v -= outs.getOrPut(key) { Planner.outs(hand.filter { it.id != c.id }, state.contract, seen) } * 1.5
                }
                v += fragment(c, naturals) * 3.0 - c.penalty * 0.5 + if (feeds(c)) 5 else 0
                value[c.id] = v
            }
        }
        return hand.sortedWith(compareBy({ value.getValue(it.id) }, { it.id })).ids
    }

    /** How well a card goes with the rest of the hand, whatever the contract asks for. */
    private fun fragment(card: Card, hand: List<Card>): Int {
        var score = 0
        for (o in hand) {
            if (o.id == card.id) continue
            if (o.rank == card.rank) score += if (o.suit != card.suit) 2 else 0
            else if (o.suit == card.suit) {
                val d = minOf(abs(o.rank - card.rank), 13 - abs(o.rank - card.rank))
                if (d == 1) score += 2 else if (d == 2) score += 1
            }
        }
        return score
    }

    /** After opening: how likely the card is to find a place on the table later. */
    private fun layOffPotential(c: Card, state: GameState): Int {
        var score = 0
        for (m in state.melds) {
            if (m.options(c, state.config).isNotEmpty()) score += 5
            if (m.kind == GroupKind.run && m.suit == c.suit) {
                for (pos in listOf(m.low - 2, m.low - 1, m.highPosition + 1, m.highPosition + 2)) if (pos in 1..14 && c.matches(pos)) score += 1
            } else if (m.kind == GroupKind.set && m.rank == c.rank && m.cards.size < 4) score += 1
        }
        return score
    }
}
