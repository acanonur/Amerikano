package com.amerikano.kut

import com.amerikano.core.Card
import com.amerikano.core.GroupKind
import com.amerikano.core.Meld
import com.amerikano.core.Suit
import com.amerikano.core.Suit.CLUBS
import com.amerikano.core.Suit.DIAMONDS
import com.amerikano.core.Suit.HEARTS
import com.amerikano.core.Suit.SPADES
import com.amerikano.kut.demo.DemoScenes
import com.amerikano.kut.game.SmallLayout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** All groups on the table as small cards, once there is no room for whole cards (docs/DESIGN.md §4.4). */
class SmallCardsTest {
    private var cards = 0
    private var groups = 0

    /** Rank 0 is a joker. */
    private fun set(rank: Int, count: Int) =
        Meld(groups++, 0, GroupKind.set, listOf(HEARTS, SPADES, DIAMONDS, CLUBS).take(count).map { Card(cards++, it, rank) }, low = 0, rank = rank)
    private fun run(suit: Suit, vararg ranks: Int) =
        Meld(groups++, 0, GroupKind.run, ranks.map { Card(cards++, suit.takeIf { _ -> it != 0 }, it) }, suit, low = ranks.first(), rank = 0)
    /** The cards of a group that can be read; "." for one that only shows its edge. */
    private fun readable(m: Meld, whole: Boolean = false) = m.cards.zip(SmallLayout.places(m, whole)).joinToString(" ") { (card, place) -> if (place.readable) card.rankLabel else "." }

    @Test fun `all cards can be read, in a long run its ends and its jokers`() {
        assertEquals("7 7 7 7", readable(set(7, 4)))
        assertEquals("3 4 5 6", readable(run(SPADES, 3, 4, 5, 6)))
        val long = run(HEARTS, 0, 3, 4, 5, 6, 0, 8, 9)
        assertEquals("${long.cards[0].rankLabel} 3 . . . ${long.cards[5].rankLabel} . 9", readable(long))
        assertEquals("${long.cards[0].rankLabel} 3 4 5 6 ${long.cards[5].rankLabel} 8 9", readable(long, whole = true))
    }

    /** A run that gets its fifth card should not look smaller than before. */
    @Test fun `a long run shows all its cards while there is room, and nothing gets smaller for it`() {
        val mine = run(DIAMONDS, 2, 3, 4, 5, 6)
        val table = listOf(set(11, 3), run(SPADES, 5, 6, 7, 8), mine, set(2, 3), run(CLUBS, 6, 7, 8))
        val shown = SmallLayout.arrange(table, 348f, 211f)!!
        assertEquals(1.5f, shown.scale)
        assertEquals(setOf(mine.id), shown.whole)
        // One more group, and its row is full.
        val fuller = SmallLayout.arrange(table + set(9, 4) + set(12, 4), 348f, 211f)!!
        assertEquals(1.5f, fuller.scale)
        assertEquals(emptySet<Int>(), fuller.whole)
        // Room for one of two: it is the first, and hers come first.
        val other = run(HEARTS, 3, 4, 5, 6, 7)
        assertEquals(setOf(mine.id), SmallLayout.arrange(listOf(mine, other), 400f, 100f)!!.whole)
    }

    /** What lies on top of a card begins where the part that can be read ends. */
    @Test fun `no card covers the number of the one below it`() {
        for (m in listOf(set(10, 4), run(CLUBS, 4, 5, 6), run(HEARTS, 0, 3, 4, 5, 6, 0, 8, 9))) for (whole in listOf(false, true)) {
            val places = SmallLayout.places(m, whole)
            for ((a, b) in places.zip(places.drop(1))) assertEquals(if (a.readable) SmallLayout.STEP else SmallLayout.EDGE, b.x - a.x)
            assertEquals(places.last().x + SmallLayout.CARD, SmallLayout.width(m, whole))
        }
    }

    @Test fun `a few groups are large, many are smaller, too many are not shown like this`() {
        val two = listOf(set(3, 3), run(SPADES, 5, 6, 7))
        assertEquals(2f, SmallLayout.arrange(two, 390f, 240f)!!.scale)
        assertEquals(listOf(two), SmallLayout.arrange(two, 390f, 240f)!!.rows)
        val nine = (1..9).map { set(it, 4) }
        val shown = SmallLayout.arrange(nine, 390f, 240f)!!
        assertEquals(1.25f, shown.scale)
        assertEquals(nine, shown.rows.flatten())
        assertNull(SmallLayout.arrange((1..13).flatMap { listOf(set(it, 4), set(it, 4)) }, 390f, 240f))
    }

    @Test fun `nothing is wider or higher than its place`() {
        val all = (1..12).flatMap { listOf(set(it, 3), run(CLUBS, it, it + 1, it + 2), set(it, 4), run(DIAMONDS, 2, 3, 4, 5, 6, 7, 8)) }
        for (count in 1..all.size) for (width in 260..700 step 40) for (height in 60..300 step 20) {
            val shown = SmallLayout.arrange(all.take(count), width.toFloat(), height.toFloat()) ?: continue
            assertEquals(all.take(count), shown.rows.flatten())
            val widest = shown.rows.maxOf { row -> row.map { SmallLayout.width(it, it.id in shown.whole) * shown.scale }.sum() + (row.size - 1) * SmallLayout.GAP }
            val high = shown.rows.size * (SmallLayout.HEIGHT * shown.scale + SmallLayout.GAP) - SmallLayout.GAP
            assertTrue("$count groups in $width x $height take $widest x $high", widest <= width && high <= height)
        }
    }

    /** All four have opened and eleven groups lie on the table: she sees them all while she plays, on every phone. */
    @Test fun `a full table is in sight in her turn`() {
        val melds = DemoScenes("").latePlay().melds
        assertEquals(11, melds.size)
        for ((width, height) in listOf(438f to 242f, 456f to 233f, 354f to 248f, 390f to 261f, 414f to 237f, 526f to 269f)) assertNotNull("$width x $height", SmallLayout.arrange(melds, width - 42, height))
    }

    @Test fun `whole cards need a line for the owner and one for every name`() {
        val card = 64f
        val group = card * 1.4f + 20 + 25                                                      // the cards, the space around them, the name
        assertEquals(16 + 25 + 8 + group, SmallLayout.wholeHeight(listOf(listOf(set(7, 3))), card, 328f, 25f), 0.01f)
        // The second group does not fit beside the first; another owner begins below.
        assertEquals(16 + 25 + 2 * (8 + group), SmallLayout.wholeHeight(listOf(listOf(set(7, 3), set(8, 3))), card, 328f, 25f), 0.01f)
        assertEquals(16 + 2 * (25 + 8 + group) + 8, SmallLayout.wholeHeight(listOf(listOf(set(7, 3)), listOf(set(8, 3))), card, 328f, 25f), 0.01f)
        // Wider than the table, however close its cards lie.
        assertEquals(Float.POSITIVE_INFINITY, SmallLayout.wholeHeight(listOf(listOf(run(SPADES, *IntArray(17) { 3 }))), card, 328f, 25f))
    }
}
