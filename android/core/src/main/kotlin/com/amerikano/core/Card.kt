package com.amerikano.core

import kotlinx.serialization.KSerializer
import kotlinx.serialization.Serializable
import kotlinx.serialization.descriptors.PrimitiveKind
import kotlinx.serialization.descriptors.PrimitiveSerialDescriptor
import kotlinx.serialization.encoding.Decoder
import kotlinx.serialization.encoding.Encoder

// This module is the Kotlin twin of Packages/AmerikanoCore (Swift). People on an iPhone and on an Android phone sit at one
// table, so both must play exactly the same rules and read the same JSON. `GoldenTest` replays games recorded by the
// Swift engine. Enum constants that travel in the JSON are named exactly as in Swift.

@Serializable(with = SuitAsInt::class)
enum class Suit(val symbol: String) {
    SPADES("♠"), HEARTS("♥"), DIAMONDS("♦"), CLUBS("♣");

    val isRed: Boolean get() = this == HEARTS || this == DIAMONDS
}

internal object SuitAsInt : KSerializer<Suit> {
    override val descriptor = PrimitiveSerialDescriptor("Suit", PrimitiveKind.INT)
    override fun serialize(encoder: Encoder, value: Suit) = encoder.encodeInt(value.ordinal)
    override fun deserialize(decoder: Decoder): Suit = Suit.entries[decoder.decodeInt()]
}

/** rank: 1 = ace, 2..10, 11 = jack, 12 = queen, 13 = king, 0 = joker, -1 = a card this player may not see. */
@Serializable
data class Card(val id: Int, val suit: Suit? = null, val rank: Int) {

    val isJoker: Boolean get() = rank == 0
    val isHidden: Boolean get() = rank == -1

    /** Penalty points at the end of a hand. */
    val penalty: Int
        get() = when (rank) {
            0 -> 25
            1 -> 11
            11, 12, 13 -> 10
            in 2..10 -> rank
            else -> 0
        }

    val rankLabel: String
        get() = when (rank) {
            0 -> "🃏"
            1 -> "A"
            11 -> "J"
            12 -> "Q"
            13 -> "K"
            -1 -> "?"
            else -> rank.toString()
        }

    val label: String get() = if (isJoker) "Joker" else rankLabel + (suit?.symbol ?: "")

    /** Position in a run: an ace is low (1) or high (14). */
    internal fun matches(position: Int): Boolean = if (rank == 1) position == 1 || position == 14 else rank == position

    companion object {
        val hidden = Card(id = -1, suit = null, rank = -1)

        fun makeDeck(decks: Int, jokers: Int): List<Card> {
            val cards = ArrayList<Card>(decks * 52 + jokers)
            repeat(decks) {
                for (suit in Suit.entries) for (rank in 1..13) cards.add(Card(cards.size, suit, rank))
            }
            repeat(jokers) { cards.add(Card(cards.size, null, 0)) }
            return cards
        }
    }
}

internal val List<Card>.ids: List<Int> get() = map { it.id }
internal fun List<Card>.idSet(): Set<Int> = mapTo(HashSet()) { it.id }
internal fun List<Card>.points(): Int = sumOf { it.penalty }
