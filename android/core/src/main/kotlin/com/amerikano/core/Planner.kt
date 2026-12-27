package com.amerikano.core

/**
 * Exact counting for "how far am I from opening?". The computers plan with it, the hints use it, and a thrown card is
 * offered out of turn only when it would really help.
 */
object Planner {

    /** How many cards are still missing before this contract can be opened (0 = it can be opened now). */
    fun missing(hand: List<Card>, contract: Contract, config: RuleConfig): Int {
        if (contract.goOutFromHand) return maxOf(0, loose(hand, config) - 1)
        val open = ContractSearch(hand, contract).run()
        if (!config.jokerInFirstMeld || open == 0) return open
        return maxOf(0, open - hand.count { it.isJoker })
    }

    /** Going out from the hand: how many cards are in no complete group. */
    internal fun loose(hand: List<Card>, config: RuleConfig): Int {
        val jokers = if (config.jokerInGoOut) hand.filter { it.isJoker } else emptyList()
        return hand.size - Solver.bestGroups(hand.filter { !it.isJoker }, jokers, config).sumOf { it.size }
    }

    /** True when this card brings the hand closer to opening (or, after opening, completes a new group). */
    fun helps(card: Card, hand: List<Card>, opened: Boolean, contract: Contract, config: RuleConfig): Boolean = when {
        card.isHidden -> false
        opened -> config.newGroupsAfterOpening && completesGroup(card, hand)
        card.isJoker -> true
        contract.goOutFromHand -> loose(hand + card, config) < loose(hand, config)
        else -> missing(hand + card, contract, config) < missing(hand, contract, config)
    }

    /** True when the card and at least two cards of the hand make a set or a run (no jokers counted). */
    private fun completesGroup(card: Card, hand: List<Card>): Boolean {
        val suit = card.suit ?: return false
        val naturals = hand.filter { !it.isJoker && !it.isHidden }
        if (naturals.filter { it.rank == card.rank && it.suit != suit }.mapTo(HashSet()) { it.suit }.size >= 2) return true
        val has = BooleanArray(15)
        for (c in naturals) if (c.suit == suit) { has[c.rank] = true; if (c.rank == 1) has[14] = true }
        for (p in if (card.rank == 1) listOf(1, 14) else listOf(card.rank)) {
            if (p >= 3 && has[p - 1] && has[p - 2]) return true
            if (p in 2..13 && has[p - 1] && has[p + 1]) return true
            if (p <= 12 && has[p + 1] && has[p + 2]) return true
        }
        return false
    }

    /** How many cards that are still out there would bring the hand closer. `seen`: copies the player can see. */
    internal fun outs(hand: List<Card>, contract: Contract, seen: IntArray): Int {
        val search = ContractSearch(hand, contract)
        val base = search.run()
        if (base == 0) return 0
        var total = 0
        for (k in 0 until 52) {
            val left = 2 - seen[k]
            if (left > 0 && search.with(k) < base) total += left
        }
        return total
    }

    internal fun seenCards(state: GameState, seat: Int): IntArray {
        val seen = IntArray(52)
        fun mark(c: Card) { index(c)?.let { seen[it] = minOf(2, seen[it] + 1) } }
        state.players[seat].hand.forEach(::mark)
        state.melds.forEach { it.cards.forEach(::mark) }
        state.discard.forEach(::mark)
        return seen
    }

    internal fun index(c: Card): Int? = if (c.suit == null || c.rank !in 1..13) null else c.suit.ordinal * 13 + c.rank - 1
}

/**
 * Finds the assignment of hand cards to the groups of a contract that leaves the fewest cards missing. A card fills one
 * place in one group; the search tries "which rank for each set, which window for each run", best first, and cuts every
 * branch that cannot beat the best one found.
 */
internal class ContractSearch(hand: List<Card>, contract: Contract) {
    private val n = IntArray(52)
    private val groups: List<Need>
    private val pairs: Int
    private val places: Int

    init {
        for (c in hand) Planner.index(c)?.let { n[it] += 1 }
        val all = contract.expanded
        pairs = all.count { it.kind == GroupKind.pair }
        groups = all.filter { it.kind != GroupKind.pair }.sortedWith(compareBy({ -it.size }, { if (it.kind == GroupKind.run) 0 else 1 }))
        places = all.sumOf { it.size }
    }

    private class Choice(val a: Int, val b: Int, val have: Int, val mask: Int)       // set: rank, -, suits; run: suit, start

    /** Fewest missing cards with one more card in the hand. */
    fun with(k: Int): Int {
        n[k] += 1
        try { return run() } finally { n[k] -= 1 }
    }

    private fun choices(need: Need): List<Choice> {
        val out = ArrayList<Choice>()
        val size = need.size
        if (need.kind == GroupKind.set) {
            for (r in 0 until 13) {
                val suits = (0 until 4).filter { n[it * 13 + r] > 0 }
                if (suits.isEmpty()) continue
                if (suits.size <= size) out.add(Choice(r, 0, suits.size, suits.fold(0) { m, s -> m or (1 shl s) }))
                else for (combo in Solver.combinations(suits, size)) out.add(Choice(r, 0, size, combo.fold(0) { m, s -> m or (1 shl s) }))
            }
        } else if (size <= 14) {
            for (s in 0 until 4) for (start in 1..(14 - size + 1)) {
                var have = 0
                for (p in start until start + size) if (n[s * 13 + if (p == 14) 0 else p - 1] > 0) have += 1
                if (start == 1 && size == 14 && n[s * 13] == 1) have -= 1        // one ace cannot be both ends
                if (have > 0) out.add(Choice(s, start, have, 0))
            }
        }
        return out.sortedWith(compareBy({ -it.have }, { it.a }, { it.b }, { it.mask }))
    }

    private var best = -1
    private lateinit var lists: List<List<Choice>>
    private lateinit var tail: IntArray

    fun run(): Int {
        if (groups.isEmpty()) return places - pairPlaces(n)
        lists = groups.map { choices(it) }
        tail = IntArray(groups.size + 1)
        tail[groups.size] = pairs * 2
        for (i in groups.indices.reversed()) tail[i] = tail[i + 1] + (lists[i].firstOrNull()?.have ?: 0)
        best = -1
        descend(0, 0, 0, n.copyOf())
        return places - maxOf(best, 0)
    }

    private fun descend(i: Int, used: Int, from: Int, counts: IntArray) {
        if (used + tail[i] <= best) return
        if (i == groups.size) {
            best = maxOf(best, used + if (pairs > 0) pairPlaces(counts) else 0)
            return
        }
        val need = groups[i]
        val same = i + 1 < groups.size && groups[i + 1] == need
        val list = lists[i]
        for (k in from until list.size) {
            val c = list[k]
            if (used + c.have + tail[i + 1] <= best) break          // the list is sorted: nothing later is better
            val taken = IntArray(need.size)
            var count = 0
            if (need.kind == GroupKind.set) {
                for (s in 0 until 4) if (c.mask and (1 shl s) != 0 && counts[s * 13 + c.a] > 0) { taken[count] = s * 13 + c.a; count += 1; counts[s * 13 + c.a] -= 1 }
            } else {
                for (p in c.b until c.b + need.size) {
                    val idx = c.a * 13 + if (p == 14) 0 else p - 1
                    if (counts[idx] > 0) { taken[count] = idx; count += 1; counts[idx] -= 1 }
                }
            }
            descend(i + 1, used + count, if (same) k else 0, counts)
            for (t in 0 until count) counts[taken[t]] += 1
        }
        descend(i + 1, used, 0, counts)                             // nothing towards this group at all
    }

    /** Places of the pairs that the remaining cards fill: whole pairs first, then single cards. */
    private fun pairPlaces(counts: IntArray): Int {
        if (pairs == 0) return 0
        var whole = 0
        var singles = 0
        for (r in 0 until 13) {
            val c = counts[r] + counts[13 + r] + counts[26 + r] + counts[39 + r]
            whole += c / 2
            singles += c % 2
        }
        return if (whole >= pairs) pairs * 2 else whole * 2 + minOf(pairs - whole, singles)
    }
}
