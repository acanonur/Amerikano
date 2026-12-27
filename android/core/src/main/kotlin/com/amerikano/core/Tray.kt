package com.amerikano.core

/**
 * The tray: groups that are being put together before they go to the table. A tapped card goes where it fits, so nobody
 * has to know about plates to use it. A value: every change returns a new tray.
 */
data class Tray(
    /** Card ids, one list per group. There is always at least one plate. */
    val plates: List<List<Int>>,
    /** The plate that is asked first when a card is tapped. */
    val active: Int = 0,
) {
    val cards: Set<Int> get() = plates.flatten().toSet()
    val groups: List<List<Int>> get() = plates.filter { it.isNotEmpty() }
    val hasEmptyPlate: Boolean get() = plates.any { it.isEmpty() }

    /**
     * Takes a card off again, or puts it on: on the active plate if it fits there, otherwise on another one that it fits,
     * on an empty one, or on a new one. A card never spoils a group that is fine without it.
     */
    fun tap(card: Int, hand: List<Card>, rules: TrayRules): Tray {
        val on = plates.indexOfFirst { card in it }
        if (on >= 0) return Tray(plates.mapIndexed { i, p -> if (i == on) p - card else p }, on)
        fun fits(p: Int) = rules.status(plates[p] + card, hand).isPromising
        val others = plates.indices.filter { it != active }
        val target = if (fits(active)) active
            else others.firstOrNull { plates[it].isNotEmpty() && fits(it) } ?: others.firstOrNull { plates[it].isEmpty() } ?: plates.size
        val room = if (target == plates.size) plates + listOf(emptyList()) else plates
        return Tray(room.mapIndexed { i, p -> if (i == target) rules.arranged(p + card, hand) else p }, target)
    }

    fun select(plate: Int): Tray = if (plate in plates.indices) copy(active = plate) else this

    fun addPlate(): Tray {
        val empty = plates.indexOfFirst { it.isEmpty() }
        return if (empty >= 0) copy(active = empty) else Tray(plates + listOf(emptyList()), plates.size)
    }

    /** Without the cards that have left the hand meanwhile. */
    fun keepOnly(hand: List<Card>): Tray {
        val ids = hand.mapTo(HashSet()) { it.id }
        return copy(plates = plates.map { p -> p.filter { it in ids } })
    }

    companion object {
        /** One empty plate per group that is needed. */
        fun empty(count: Int = 1) = Tray(List(maxOf(1, count)) { emptyList() })
        /** Groups that somebody else worked out ("show me"). */
        fun of(groups: List<List<Int>>) = Tray(groups.ifEmpty { listOf(emptyList()) })
    }
}

/** What the tray is used for right now, and what counts as a group there. */
class TrayRules(state: GameState, opened: Boolean) {
    enum class Mode {
        /** The first opening of a hand: exactly the groups of the contract. */
        opening,
        /** A hand that is played out in one go: every card in a group, at most one is left to throw. */
        goOut,
        /** After the opening: one more set or run of at least three cards. */
        newGroups,
    }

    sealed interface Status {
        data object Empty : Status
        data class Complete(val kind: GroupKind, val size: Int) : Status
        /** Could still become a group that is needed. */
        data object Unfinished : Status
        /** `setLike`: what is missing is the same number; otherwise the same suit in a row. */
        data class Impossible(val setLike: Boolean) : Status

        val isPromising: Boolean get() = this !is Impossible
    }

    /** One group of the contract, and the cards on the tray that fill it (none yet: empty). */
    data class Need(val kind: GroupKind, val size: Int, val cards: List<Int>)

    data class Check(
        val plates: List<Status>,
        val needs: List<Need>,
        /** Cards that are not on the tray. */
        val left: List<Int>,
        /** The tray can go to the table as it is. */
        val ready: Boolean,
    ) {
        val missing: List<Need> get() = needs.filter { it.cards.isEmpty() }
    }

    private val config = state.config
    val mode = if (opened) Mode.newGroups else if (state.contract.goOutFromHand) Mode.goOut else Mode.opening
    /** Putting it on the table ends the hand. */
    val endsHand = !opened && (state.contract.goOutFromHand || state.contract.firstToOpenWins)
    private val wanted = if (mode == Mode.opening) state.contract.expanded else emptyList()
    /** Jokers have to wait until after the opening; from then on they fit every group. */
    private val allowJokers = opened || if (mode == Mode.goOut) config.jokerInGoOut else config.jokerInFirstMeld

    /** An empty tray with a plate for every group that is needed. */
    val emptyTray: Tray get() = Tray.empty(wanted.size)

    private fun meld(cards: List<Card>): Meld? = Meld.make(cards, allowJokers || (config.jokerInPairs && cards.size == 2), config)

    /** The largest group of this kind that makes sense, for `n` cards that are already together. */
    private fun largest(kind: GroupKind, n: Int): Int = if (mode == Mode.opening) wanted.filter { it.kind == kind }.maxOfOrNull { it.size } ?: 0 else when (kind) {
        GroupKind.set -> 4
        GroupKind.run -> n + 1            // one card may still be missing in between
        GroupKind.pair -> 0
    }

    fun status(ids: List<Int>, hand: List<Card>): Status {
        val cards = ids.mapNotNull { id -> hand.firstOrNull { it.id == id } }
        if (cards.isEmpty()) return Status.Empty
        val n = cards.size
        meld(cards)?.let { m ->
            if (if (mode == Mode.opening) wanted.any { it.kind == m.kind && it.size == n } else m.kind != GroupKind.pair) return Status.Complete(m.kind, n)
        }
        val plain = cards.filter { !it.isJoker }
        val sameNumber = plain.all { it.rank == plain[0].rank }
        val sameSuit = plain.all { it.suit == plain[0].suit }
        if (plain.size == n || allowJokers) {
            val distinct = plain.distinctBy { it.suit }.size == plain.size || config.setAllowDuplicateSuit
            if (sameNumber && distinct && n < maxOf(largest(GroupKind.set, n), largest(GroupKind.pair, n))) return Status.Unfinished
            if (sameSuit && plain.distinctBy { it.rank }.size == plain.size && span(plain) <= largest(GroupKind.run, n) && n < largest(GroupKind.run, n)) return Status.Unfinished
        }
        val kinds = wanted.mapTo(HashSet()) { it.kind }
        return Status.Impossible(if (kinds == setOf(GroupKind.run)) false else if (kinds.isEmpty() || GroupKind.run in kinds) sameNumber else true)
    }

    /** How many places in a row these cards need. The ace is below the 2 or above the king. */
    private fun span(cards: List<Card>): Int {
        fun length(ranks: List<Int>) = (ranks.maxOrNull() ?: 0) - (ranks.minOrNull() ?: 0) + 1
        return minOf(length(cards.map { it.rank }), length(cards.map { if (it.rank == 1) 14 else it.rank }))
    }

    /** Runs in order, whatever order the cards were tapped in. */
    internal fun arranged(ids: List<Int>, hand: List<Card>): List<Int> {
        val cards = ids.mapNotNull { id -> hand.firstOrNull { it.id == id } }
        meld(cards)?.let { m -> return m.cards.map { it.id } }
        if (cards.size < 2 || !cards.all { !it.isJoker && it.suit == cards[0].suit }) return ids
        val aceHigh = cards.any { it.rank > 7 }
        return cards.sortedBy { if (it.rank == 1 && aceHigh) 14 else it.rank }.map { it.id }
    }

    fun check(tray: Tray, hand: List<Card>): Check {
        val plates = tray.plates.map { status(it, hand) }
        val done = tray.plates.zip(plates).mapNotNullTo(ArrayList()) { (ids, status) -> (status as? Status.Complete)?.let { Need(it.kind, it.size, ids) } }
        val tidy = done.isNotEmpty() && done.size == tray.groups.size
        val used = tray.cards
        val left = hand.map { it.id }.filter { it !in used }
        if (mode != Mode.opening) return Check(plates, emptyList(), left, tidy && (mode == Mode.newGroups || left.size <= 1))
        val needs = wanted.map { need ->
            val i = done.indexOfFirst { it.kind == need.kind && it.size == need.size }
            if (i < 0) Need(need.kind, need.size, emptyList()) else done.removeAt(i)
        }
        return Check(plates, needs, left, tidy && done.isEmpty() && needs.all { it.cards.isNotEmpty() })
    }
}
