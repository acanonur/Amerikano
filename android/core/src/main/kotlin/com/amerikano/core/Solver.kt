package com.amerikano.core

/** Finds groups in a hand: for the computers, the hints and "arrange my cards". The order of the results matters. */
object Solver {

    // MARK: The contract's opening (no jokers)

    fun findOpening(hand: List<Card>, contract: Contract, config: RuleConfig): List<List<Card>>? {
        if (contract.goOutFromHand) return null
        return solve(contract.expanded.sortedByDescending { it.size }, hand.filter { !it.isJoker }, config)
    }

    private fun solve(needs: List<Need>, remaining: List<Card>, config: RuleConfig): List<List<Card>>? {
        val first = needs.firstOrNull() ?: return emptyList()
        for (group in candidates(first.kind, first.size, remaining, config)) {
            val ids = group.idSet()
            solve(needs.drop(1), remaining.filter { it.id !in ids }, config)?.let { return listOf(group) + it }
        }
        return null
    }

    internal fun candidates(kind: GroupKind, size: Int, cards: List<Card>, config: RuleConfig): List<List<Card>> {
        val out = ArrayList<List<Card>>()
        when (kind) {
            GroupKind.pair -> for ((_, same) in cards.groupBy { it.rank }.toSortedMap()) if (same.size >= 2) out.add(same.take(2))
            GroupKind.set -> for ((_, same) in cards.groupBy { it.rank }.toSortedMap()) {
                val picks = onePerSuit(same)
                if (picks.size >= size) out.addAll(combinations(picks, size))
            }
            GroupKind.run -> if (size <= 14) for (suit in Suit.entries) {
                val at = byRank(cards, suit)
                for (start in 1..(14 - size + 1)) {
                    val group = ArrayList<Card>(size)
                    for (pos in start until start + size) group.add(at[if (pos == 14) 1 else pos] ?: break)
                    if (group.size == size && group.idSet().size == size) out.add(group)
                }
            }
        }
        return out
    }

    /** The first card of every suit, in id order. */
    private fun onePerSuit(cards: List<Card>): List<Card> = cards.filter { it.suit != null }.distinctBy { it.suit }.sortedBy { it.id }

    /** The first card of every rank of one suit (index = rank). */
    private fun byRank(cards: List<Card>, suit: Suit): Array<Card?> {
        val at = arrayOfNulls<Card>(15)
        for (c in cards) if (c.suit == suit && at[c.rank] == null) at[c.rank] = c
        return at
    }

    internal fun <T> combinations(items: List<T>, k: Int): List<List<T>> = when {
        k == 0 -> listOf(emptyList())
        items.size < k -> emptyList()
        k == items.size -> listOf(items)
        else -> (0..items.size - k).flatMap { i -> combinations(items.subList(i + 1, items.size), k - 1).map { listOf(items[i]) + it } }
    }

    // MARK: Going out from the hand

    class GoOut(val groups: List<List<Card>>, val discard: Card?)

    /** Splits the whole hand into sets and runs; at most one card may be left to throw away. */
    fun findGoOut(hand: List<Card>, config: RuleConfig): GoOut? {
        partition(hand, config)?.let { return GoOut(it, null) }
        for (i in hand.indices) {
            partition(hand.filterIndexed { j, _ -> j != i }, config)?.let { return GoOut(it, hand[i]) }
        }
        return null
    }

    private fun partition(cards: List<Card>, config: RuleConfig): List<List<Card>>? {
        if (cards.isEmpty()) return emptyList()
        val jokers = cards.filter { it.isJoker }
        if (!config.jokerInGoOut && jokers.isNotEmpty()) return null
        val naturals = cards.filter { !it.isJoker }.sortedWith(compareBy({ it.rank }, { it.id }))
        val pivot = naturals.firstOrNull() ?: return null
        val others = naturals.drop(1)
        for (group in groupsContaining(pivot, others, jokers, config)) {
            val ids = group.idSet()
            partition((others + jokers).filter { it.id !in ids }, config)?.let { return listOf(group) + it }
        }
        return null
    }

    private fun groupsContaining(pivot: Card, naturals: List<Card>, jokers: List<Card>, config: RuleConfig): List<List<Card>> {
        val out = ArrayList<List<Card>>()
        fun keep(group: List<Card>) { if (Meld.make(group, allowJokers = true, config = config) != null) out.add(group) }
        val others = onePerSuit(naturals.filter { it.rank == pivot.rank && it.suit != pivot.suit })
        for (extra in 0..minOf(3, others.size)) for (combo in combinations(others, extra)) {
            val base = listOf(pivot) + combo
            for (j in 0..minOf(jokers.size, 4 - base.size)) if (base.size + j >= 3) keep(base + jokers.take(j))
        }
        val suit = pivot.suit ?: return out
        val at = byRank(naturals, suit)
        val places = if (pivot.rank == 1) listOf(1, 14) else listOf(pivot.rank)
        for (len in 3..14) for (start in 1..(14 - len + 1)) {
            val pos = places.firstOrNull { it >= start && it < start + len } ?: continue
            val group = arrayListOf(pivot)
            var missing = 0
            for (p in start until start + len) if (p != pos) {
                val c = at[if (p == 14) 1 else p]
                if (c != null) group.add(c) else missing += 1
            }
            if (missing <= jokers.size && group.idSet().size == group.size) keep(group + jokers.take(missing))
        }
        return out.sortedByDescending { it.size }
    }

    // MARK: Best use of the cards after opening

    /**
     * The complete sets and runs that together use the most cards (ties: the most penalty points), each card at most
     * once. Jokers are used only where they complete a group.
     */
    fun bestGroups(naturals: List<Card>, jokers: List<Card>, config: RuleConfig): List<List<Card>> {
        val cards = naturals.filter { !it.isHidden }.sortedBy { it.id }
        if (cards.size + jokers.size < 3) return emptyList()
        var bestUsed = 0
        var bestPoints = 0
        var best: List<List<Card>> = emptyList()
        var steps = 0
        fun go(rest: List<Card>, js: List<Card>, groups: List<List<Card>>, used: Int, pts: Int) {
            steps += 1
            if (used > bestUsed || (used == bestUsed && pts > bestPoints)) { bestUsed = used; bestPoints = pts; best = groups }
            val pivot = rest.firstOrNull() ?: return
            if (steps >= 60_000) return
            val most = used + rest.size + js.size
            if (!(most > bestUsed || (most == bestUsed && pts < bestPoints + 1_000))) return
            val others = rest.subList(1, rest.size)
            for (g in groupsWith(pivot, others, js)) {
                val ids = g.idSet()
                go(others.filter { it.id !in ids }, js.filter { it.id !in ids }, groups + listOf(g), used + g.size, pts + g.points())
            }
            go(others, js, groups, used, pts)
        }
        go(cards, jokers, emptyList(), 0, 0)
        return best
    }

    /** All sets and runs made of `pivot`, cards of `others` and at most one joker, longest first. */
    private fun groupsWith(pivot: Card, others: List<Card>, jokers: List<Card>): List<List<Card>> {
        val out = ArrayList<List<Card>>()
        val mates = onePerSuit(others.filter { it.rank == pivot.rank && it.suit != pivot.suit })
        for (k in minOf(3, mates.size) downTo 1) for (combo in combinations(mates, k)) {
            val base = listOf(pivot) + combo
            if (base.size >= 3) out.add(base)
            if (base.size < 4 && jokers.isNotEmpty()) out.add(base + jokers[0])
        }
        val suit = pivot.suit ?: return out
        val at = byRank(others, suit)
        for (pos in if (pivot.rank == 1) listOf(1, 14) else listOf(pivot.rank)) for (len in 3..13) {
            for (start in maxOf(1, pos - len + 1)..maxOf(1, minOf(pos, 14 - len + 1))) {
                if (start > pos || start + len - 1 < pos || start + len - 1 > 14) continue
                val g = ArrayList<Card>(len)
                var gaps = 0
                for (p in start until start + len) {
                    val c = if (p == pos) pivot else at[if (p == 14) 1 else p]
                    if (c != null) g.add(c) else gaps += 1
                }
                if (gaps > minOf(jokers.size, 1) || g.size < 2 || g.idSet().size != g.size) continue
                out.add(if (gaps == 0) g else g + jokers[0])
            }
        }
        return out.sortedWith(compareBy({ -it.size }, { g -> if (g.any { it.isJoker }) 1 else 0 }))
    }

    // MARK: "Arrange my cards"

    private class Candidate(val kind: GroupKind, val cards: List<Card>, val complete: Boolean, var missing: Int) {
        val key = cards.joinToString(",") { it.id.toString() }
        val first = cards.minOf { it.id }
    }

    /** The same hand always gives the same arrangement, whatever order the cards were in. */
    fun arrangeHand(hand: List<Card>, contract: Contract, config: RuleConfig): HandArrangement {
        val all = hand.sortedBy { it.id }
        val jokers = all.filter { it.isJoker }
        val naturals = all.filter { !it.isJoker && !it.isHidden }
        val expanded = contract.expanded
        val need = HashMap<Need, Int>()
        for (r in expanded) need[r] = (need[r] ?: 0) + 1
        val hasPairNeed = expanded.any { it.kind == GroupKind.pair }

        val taken = HashSet<Int>()
        val contractGroups = ArrayList<Candidate>()
        val otherComplete = ArrayList<Candidate>()
        val partials = ArrayList<Pair<Candidate, Boolean>>()

        // 1. The exact solution of the contract first, so its groups never steal from each other.
        if (!contract.goOutFromHand) findOpening(naturals, contract, config)?.forEach { g ->
            val kind = if (g.size == 2) GroupKind.pair else Meld.make(g, false, config)?.kind ?: GroupKind.set
            contractGroups.add(Candidate(kind, g, true, 0))
            taken.addAll(g.ids)
            need[Need(kind, g.size)] = (need[Need(kind, g.size)] ?: 0) - 1
        }

        // The smallest group the contract still asks for that this fragment could grow into.
        fun target(c: Candidate): Int? = need.filter { it.value > 0 && it.key.kind == c.kind && it.key.size > c.cards.size }.keys.minOfOrNull { it.size }

        fun score(c: Candidate): Int {
            val relevant = if (c.complete) (need[Need(c.kind, c.cards.size)] ?: 0) > 0 else target(c) != null
            return (if (relevant) (if (c.complete) 1000 else 400) else 0) + 100 * c.cards.size + c.cards.points() + if (c.complete) 50 else 0
        }

        // 2. Every other group and fragment, best score first.
        val free = naturals.filter { it.id !in taken }
        val pool = LinkedHashMap<String, Candidate>()
        fun add(kind: GroupKind, cards: List<Card>, complete: Boolean) {
            val c = Candidate(kind, cards, complete, if (complete) 0 else 1)
            pool.putIfAbsent(kind.name + c.key, c)
        }
        for (r in expanded) for (g in candidates(r.kind, r.size, free, config)) add(r.kind, g, true)
        for (size in 3..4) for (g in candidates(GroupKind.set, size, free, config)) add(GroupKind.set, g, true)
        for (size in 3..14) for (g in candidates(GroupKind.run, size, free, config)) add(GroupKind.run, g, true)
        for ((_, same) in free.groupBy { it.rank }.toSortedMap()) if (same.size >= 2) {
            if (hasPairNeed) add(GroupKind.pair, same.take(2), true)
            val picks = onePerSuit(same)
            if (picks.size >= 2) for (combo in combinations(picks, 2)) add(GroupKind.set, combo, false)
        }
        for (suit in Suit.entries) {
            val at = byRank(free, suit)
            for (pos in 1..13) {
                val a = at[pos] ?: continue
                val b = at[if (pos == 13) 1 else pos + 1] ?: continue
                add(GroupKind.run, listOf(a, b), false)
            }
        }
        while (true) {
            var best: Candidate? = null
            var bestScore = 0
            for (c in pool.values) {
                if (c.cards.any { it.id in taken }) continue
                val s = score(c)
                if (s <= 0) continue
                val b = best
                if (b == null || s > bestScore || (s == bestScore && (c.first < b.first || (c.first == b.first && c.key < b.key)))) { best = c; bestScore = s }
            }
            val pick = best ?: break
            taken.addAll(pick.cards.ids)
            if (pick.complete) {
                val key = Need(pick.kind, pick.cards.size)
                if ((need[key] ?: 0) > 0) { need[key] = need.getValue(key) - 1; contractGroups.add(pick) } else otherComplete.add(pick)
            } else {
                val t = target(pick)
                if (t != null) pick.missing = maxOf(1, t - pick.cards.size)
                partials.add(pick to (t != null))
            }
        }

        // 3. Jokers: finish a fragment first, else join a complete group the contract does not need.
        val freeJokers = ArrayDeque(jokers)
        fun joined(c: Candidate): List<Card> {
            val joker = freeJokers.firstOrNull() ?: return emptyList()
            if (Meld.make(c.cards + joker, true, config) == null) return emptyList()
            freeJokers.removeFirst()
            return listOf(joker)
        }
        val partialOut = partials.map { (c, relevant) ->
            val may = c.missing == 1 && (!relevant || config.jokerInFirstMeld || contract.goOutFromHand)
            Triple(c, relevant, if (may) joined(c) else emptyList())
        }
        val completeOut = otherComplete.map { it to if (it.kind != GroupKind.pair) joined(it) else emptyList() }

        // 4. Order: contract groups, other complete ones, fragments, jokers, the rest.
        val groups = ArrayList<HandGroup>()
        fun put(c: Candidate, relevant: Boolean, extra: List<Card>) {
            val complete = c.complete || extra.isNotEmpty()
            groups.add(HandGroup(groups.size, c.kind, ordered(c.cards + extra, c.kind, config), complete, if (complete) 0 else c.missing, relevant))
        }
        for (c in contractGroups) put(c, true, emptyList())
        for ((c, extra) in completeOut) put(c, false, extra)
        for ((c, relevant, extra) in partialOut) put(c, relevant, extra)
        for (j in freeJokers) groups.add(HandGroup(groups.size, null, listOf(j.id), false, 0, false))
        val left = naturals.filter { it.id !in taken }
        if (left.isNotEmpty()) groups.add(HandGroup(groups.size, null, sortedBySuit(left), false, 0, false))
        val hidden = all.filter { it.isHidden }
        if (hidden.isNotEmpty() && groups.isNotEmpty()) {
            val last = groups.removeAt(groups.size - 1)
            groups.add(last.copy(cardIDs = last.cardIDs + hidden.ids))
        }
        return HandArrangement(groups, groups.flatMap { it.cardIDs })
    }

    private fun ordered(cards: List<Card>, kind: GroupKind, config: RuleConfig): List<Int> {
        val bySuit = compareBy<Card>({ if (it.isJoker) 1 else 0 }, { it.suit?.ordinal ?: 9 }, { it.id })
        val m = Meld.make(cards, true, config)
        if (m != null && (m.kind == kind || kind == GroupKind.pair)) return if (kind == GroupKind.set) m.cards.sortedWith(bySuit).ids else m.cards.ids
        if (kind != GroupKind.run) return cards.sortedWith(compareBy({ it.suit?.ordinal ?: 9 }, { it.id })).ids
        // Two cards of a run: the low one first; an ace next to a king goes last.
        val s = cards.sortedBy { it.rank }
        return if (s.size == 2 && s[0].rank == 1 && s[1].rank == 13) listOf(s[1].id, s[0].id) else s.ids
    }

    fun sortedByRank(hand: List<Card>): List<Int> =
        hand.sortedWith(compareBy({ if (it.isJoker) 1 else 0 }, { it.rank }, { it.suit?.ordinal ?: 9 }, { it.id })).ids

    fun sortedBySuit(hand: List<Card>): List<Int> =
        hand.sortedWith(compareBy({ if (it.isJoker) 1 else 0 }, { it.suit?.ordinal ?: 9 }, { it.rank }, { it.id })).ids
}

/** One bunch of cards of an arranged hand. `kind` is null for a lone joker and for the cards that go with nothing. */
data class HandGroup(val id: Int, val kind: GroupKind?, val cardIDs: List<Int>, val complete: Boolean, val missing: Int, val contractRelevant: Boolean)

data class HandArrangement(val groups: List<HandGroup>, val order: List<Int>)
