package com.amerikano.core

@Suppress("EnumEntryName")
enum class HintKind { drawDeck, drawDiscard, claim, openNow, newGroup, layOff, discard, wait, cannotOpenYet, needCards, none }

data class MissingPiece(val kind: GroupKind, val size: Int, val have: Int)

/** Advice for one seat. `action` is the move itself, or null when the advice is only a card to throw or a goal. */
data class Hint(
    val kind: HintKind,
    val cardIDs: List<Int> = emptyList(),
    val groups: List<List<Int>> = emptyList(),
    val meldID: Int? = null,
    val option: LayOffOption? = null,
    val discardID: Int? = null,
    val missing: List<MissingPiece> = emptyList(),
    val action: Action? = null,
)

/** One group the contract asks for, with what the seat holds towards it. */
data class ContractItem(val kind: GroupKind, val size: Int, val satisfied: Boolean, val have: Int, val cardIDs: List<Int>)

/** Coaching without any text: the app says it in the player's language. */
object Advisor {

    fun hint(state: GameState, seat: Int): Hint {
        if (seat !in state.players.indices) return Hint(HintKind.none)
        return when (state.phase) {
            Phase.handOver, Phase.gameOver -> Hint(HintKind.none)
            Phase.draw -> {
                val top = state.discard.lastOrNull()
                if (seat != state.current) {
                    if (top != null && seat in state.claimEligibleSeats() && Bot.wantsClaim(probe(state, seat), seat) && state.allows(Action.Claim, seat)) {
                        return Hint(HintKind.claim, cardIDs = listOf(top.id), action = Action.Claim)
                    }
                    return Hint(HintKind.wait)
                }
                if (top != null && Bot.chooseDraw(probe(state, seat), seat) == Action.DrawDiscard) {
                    return Hint(HintKind.drawDiscard, cardIDs = listOf(top.id), action = Action.DrawDiscard)
                }
                Hint(HintKind.drawDeck, action = Action.DrawDeck)
            }
            Phase.play -> if (seat != state.current) Hint(HintKind.wait) else playHint(state, seat)
        }
    }

    private fun playHint(state: GameState, seat: Int): Hint {
        val p = state.players[seat]
        val pr = probe(state, seat)
        if (!p.opened) {
            if (!state.canOpenNow(seat)) return Hint(HintKind.cannotOpenYet, discardID = safeDiscard(state, seat))
            val open = Bot.opening(p.hand, pr)
            if (open != null && state.allows(open, seat)) {
                return Hint(HintKind.openNow, cardIDs = open.groups.flatten() + listOfNotNull(open.discard), groups = open.groups, action = open)
            }
            return Hint(HintKind.needCards, discardID = safeDiscard(state, seat),
                missing = contractProgress(state, seat).filter { !it.satisfied }.map { MissingPiece(it.kind, it.size, it.have) })
        }
        val extra = newGroupsNow(state, seat)
        if (extra.isNotEmpty()) return Hint(HintKind.newGroup, cardIDs = extra.flatten(), groups = extra, action = Action.NewGroup(extra[0]))
        if (state.canLayOff(seat)) Bot.bestLayOff(pr, seat)?.let { move ->
            if (state.allows(move, seat)) {
                return Hint(HintKind.layOff, cardIDs = listOf(move.card), meldID = move.meld, option = move.option, action = move)
            }
        }
        val d = safeDiscard(state, seat) ?: return Hint(HintKind.discard)
        return Hint(HintKind.discard, cardIDs = listOf(d), discardID = d, action = Action.Discard(d))
    }

    private fun safeDiscard(state: GameState, seat: Int): Int? {
        val hand = state.players[seat].hand
        if (hand.isEmpty()) return null
        val id = Bot.chooseDiscard(probe(state, seat), seat)
        return if (state.allows(Action.Discard(id), seat)) id else hand.first().id
    }

    /** A copy where the seat plays at the hard level: good advice has no slips in it. */
    private fun probe(state: GameState, seat: Int): GameState =
        state.copy(players = state.players.mapIndexed { i, p -> if (i == seat) p.copy(botLevel = BotLevel.hard) else p })

    /** The groups the seat could open with right now, or null. */
    fun canOpenNow(state: GameState, seat: Int): List<List<Int>>? {
        if (seat !in state.players.indices || state.phase != Phase.play || state.current != seat || !state.canOpenNow(seat)) return null
        val open = Bot.opening(state.players[seat].hand, probe(state, seat)) ?: return null
        return if (state.allows(open, seat)) open.groups else null
    }

    /** After opening: the further sets and runs the seat could lay down right now. A joker only when nothing goes without. */
    fun newGroupsNow(state: GameState, seat: Int): List<List<Int>> {
        if (seat !in state.players.indices || state.phase != Phase.play || state.current != seat || !state.canLayNewGroup(seat)) return emptyList()
        val p = state.players[seat]
        val naturals = p.hand.filter { !it.isJoker }
        var groups = Solver.bestGroups(naturals, emptyList(), state.config)
        if (groups.isEmpty()) {
            val jokers = p.hand.filter { it.isJoker && it.id !in p.frozenJokers }
            if (jokers.isNotEmpty()) groups = Solver.bestGroups(naturals, jokers.take(1), state.config).filter { g -> g.any { it.isJoker } }
        }
        return groups.map { it.ids }.filter { state.allows(Action.NewGroup(it), seat) }
    }

    /** Whether the card that was just thrown is worth offering to this seat out of turn. */
    fun claimWouldHelp(state: GameState, seat: Int): Boolean {
        if (seat !in state.players.indices || seat !in state.claimEligibleSeats()) return false
        val top = state.discard.lastOrNull() ?: return false
        val p = state.players[seat]
        return Planner.helps(top, p.hand, p.opened, state.contract, state.config)
    }

    data class Target(val meld: Int, val options: List<LayOffOption>)

    /** The groups on the table that take this card. */
    fun legalTargets(state: GameState, seat: Int, card: Int): List<Target> {
        if (seat !in state.players.indices || state.phase != Phase.play || state.current != seat || !state.canLayOff(seat)) return emptyList()
        val c = state.players[seat].hand.firstOrNull { it.id == card } ?: return emptyList()
        if (c.isJoker && card in state.players[seat].frozenJokers) return emptyList()
        return state.melds.map { Target(it.id, it.options(c, state.config)) }.filter { it.options.isNotEmpty() }
    }

    // MARK: Progress

    /** One item per group the contract asks for. */
    fun contractProgress(state: GameState, seat: Int): List<ContractItem> {
        if (seat !in state.players.indices) return emptyList()
        val p = state.players[seat]
        val reqs = state.contract.expanded
        val cfg = state.config
        if (p.opened) {
            val owned = state.melds.filter { it.owner == seat }.toMutableList()
            return reqs.map { r ->
                val i = owned.indexOfFirst { it.kind == r.kind && (r.kind == GroupKind.pair || it.cards.size >= r.size) }
                ContractItem(r.kind, r.size, true, r.size, if (i >= 0) owned.removeAt(i).cards.ids else emptyList())
            }
        }
        Solver.findOpening(p.hand, state.contract, cfg)?.let { groups ->
            val pool = groups.toMutableList()
            return reqs.map { r ->
                val g = if (pool.isEmpty()) emptyList() else pool.removeAt(pool.indexOfFirst { it.size == r.size }.coerceAtLeast(0))
                ContractItem(r.kind, r.size, true, r.size, g.ids)
            }
        }
        // Not yet: fill the groups one after the other, the largest first, and report the best fragments.
        val remaining = p.hand.filter { !it.isJoker || cfg.jokerInFirstMeld }.toMutableList()
        val items = arrayOfNulls<ContractItem>(reqs.size)
        for (idx in reqs.indices.sortedByDescending { reqs[it].size }) {
            val r = reqs[idx]
            val naturals = remaining.filter { !it.isJoker }
            val full = Solver.candidates(r.kind, r.size, naturals, cfg).firstOrNull()
            val cards = full ?: bestPartial(r, naturals)
            val ids = cards.idSet()
            remaining.removeAll { it.id in ids }
            items[idx] = if (full != null) ContractItem(r.kind, r.size, true, r.size, cards.ids) else {
                val jokers = if (cfg.jokerInFirstMeld) remaining.count { it.isJoker } else 0
                ContractItem(r.kind, r.size, false, minOf(r.size - 1, cards.size + minOf(jokers, 1)), cards.ids)
            }
        }
        return items.map { it!! }
    }

    /** The most cards already held towards one group (never a full group). */
    private fun bestPartial(need: Need, cards: List<Card>): List<Card> {
        var best: List<Card> = emptyList()
        fun consider(c: List<Card>) { if (c.size > best.size && c.size < need.size) best = c.sortedBy { it.id } }
        when (need.kind) {
            GroupKind.pair -> for ((_, same) in cards.groupBy { it.rank }.toSortedMap()) consider(same.take(1))
            GroupKind.set -> for ((_, same) in cards.groupBy { it.rank }.toSortedMap()) consider(same.filter { it.suit != null }.distinctBy { it.suit })
            GroupKind.run -> if (need.size <= 14) for (suit in Suit.entries) {
                val at = arrayOfNulls<Card>(15)
                for (c in cards) if (c.suit == suit && at[c.rank] == null) at[c.rank] = c
                for (start in 1..(14 - need.size + 1)) {
                    val window = (start until start + need.size).mapNotNull { at[if (it == 14) 1 else it] }
                    if (window.idSet().size == window.size) consider(window)
                }
            }
        }
        return best
    }
}
