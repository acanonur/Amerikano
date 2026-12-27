package com.amerikano.core

import kotlinx.serialization.Serializable

@Suppress("EnumEntryName")
@Serializable
enum class GroupKind { set, run, pair }

/** Where a card can go on a group that lies on the table. */
@Serializable(with = LayOffOptionSerializer::class)
sealed interface LayOffOption {
    data object RunLow : LayOffOption
    data object RunHigh : LayOffOption
    data object SetAdd : LayOffOption
    /** The real card takes the joker's place and the joker goes to the hand. */
    data class Swap(val joker: Int) : LayOffOption
}

/** A group on the table. A run keeps its cards in order (low, low + 1, ...); an ace on top has position 14. */
@Serializable
data class Meld(
    val id: Int,
    val owner: Int,
    val kind: GroupKind,
    val cards: List<Card>,
    val suit: Suit? = null,
    val low: Int,
    val rank: Int,
) {
    val highPosition: Int get() = low + cards.size - 1

    fun options(card: Card, config: RuleConfig): List<LayOffOption> {
        if (card.isHidden) return emptyList()
        val result = ArrayList<LayOffOption>()
        when (kind) {
            GroupKind.pair -> if (make(cards + card, true, config)?.kind == GroupKind.set) result.add(LayOffOption.SetAdd)      // with a third card of another suit it becomes a set
            GroupKind.run -> if (card.isJoker) {
                if (low > 1) result.add(LayOffOption.RunLow)
                if (highPosition < 14) result.add(LayOffOption.RunHigh)
            } else if (card.suit == suit) {
                if (low > 1 && card.matches(low - 1)) result.add(LayOffOption.RunLow)
                if (highPosition < 14 && card.matches(highPosition + 1)) result.add(LayOffOption.RunHigh)
                if (config.jokerSwap) cards.forEachIndexed { i, c ->
                    if (c.isJoker && card.matches(low + i)) result.add(LayOffOption.Swap(c.id))
                }
            }
            GroupKind.set -> {
                val suitFree = config.setAllowDuplicateSuit || cards.none { it.suit != null && it.suit == card.suit }
                val room = cards.size < 4 || config.setAllowDuplicateSuit
                if (card.isJoker) {
                    if (room) result.add(LayOffOption.SetAdd)
                } else if (card.rank == rank && suitFree) {
                    if (room) result.add(LayOffOption.SetAdd)
                    if (config.jokerSwap) cards.firstOrNull { it.isJoker }?.let { result.add(LayOffOption.Swap(it.id)) }
                }
            }
        }
        return result
    }

    /** The group after the move, and the joker that comes back when the move is a swap. */
    fun applying(option: LayOffOption, card: Card): Pair<Meld, Card?> = when (option) {
        LayOffOption.RunLow -> copy(cards = listOf(card) + cards, low = low - 1) to null
        LayOffOption.RunHigh -> copy(cards = cards + card) to null
        LayOffOption.SetAdd -> copy(cards = cards + card, kind = GroupKind.set) to null
        is LayOffOption.Swap -> {
            val i = cards.indexOfFirst { it.id == option.joker }
            if (i < 0) this to null
            else copy(cards = cards.toMutableList().also { it[i] = card }) to cards[i]
        }
    }

    companion object {
        /** Reads cards as a pair, a set or a run, or returns null when they are none of these. */
        fun make(cards: List<Card>, allowJokers: Boolean, config: RuleConfig, owner: Int = 0, id: Int = 0): Meld? {
            if (cards.any { it.isHidden }) return null
            val jokers = cards.filter { it.isJoker }
            val naturals = cards.filter { !it.isJoker }
            if (!allowJokers && jokers.isNotEmpty()) return null
            if (cards.idSet().size != cards.size) return null

            if (cards.size == 2) {
                if (jokers.isNotEmpty() && !config.jokerInPairs) return null
                if (jokers.size == 2) return null
                val isPair = if (naturals.size == 2) naturals[0].rank == naturals[1].rank else true
                return if (isPair) Meld(id, owner, GroupKind.pair, cards, null, 0, naturals[0].rank) else null
            }
            if (cards.size < 3 || naturals.size < 2 || jokers.size > naturals.size) return null

            val rank = naturals[0].rank
            if (naturals.all { it.rank == rank }) {
                val suits = naturals.mapNotNull { it.suit }
                val distinct = suits.toSet().size == suits.size
                if ((distinct || config.setAllowDuplicateSuit) && (cards.size <= 4 || config.setAllowDuplicateSuit)) {
                    return Meld(id, owner, GroupKind.set, cards, null, 0, rank)
                }
            }
            val suit = naturals[0].suit ?: return null
            if (naturals.any { it.suit != suit }) return null
            val n = cards.size
            if (n > 14) return null
            for (start in 1..(14 - n + 1)) {
                val ordered = placeRun(naturals, jokers, start, n) ?: continue
                return Meld(id, owner, GroupKind.run, ordered, suit, start, 0)
            }
            return null
        }

        private fun placeRun(naturals: List<Card>, jokers: List<Card>, start: Int, n: Int): List<Card>? {
            val slots = arrayOfNulls<Card>(16)
            for (c in naturals) {
                val pos = if (c.rank == 1) {
                    if (start == 1) 1 else if (start + n - 1 == 14) 14 else return null
                } else c.rank
                if (pos < start || pos > start + n - 1 || slots[pos] != null) return null
                slots[pos] = c
            }
            val free = jokers.toMutableList()
            val ordered = ArrayList<Card>(n)
            for (pos in start until start + n) ordered.add(slots[pos] ?: free.removeLastOrNull() ?: return null)
            return if (free.isEmpty()) ordered else null
        }
    }
}
