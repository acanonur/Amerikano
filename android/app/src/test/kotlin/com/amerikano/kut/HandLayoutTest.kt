package com.amerikano.kut

import androidx.compose.ui.Alignment
import com.amerikano.kut.game.HandLayout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** Where her cards lie: all in sight, wide enough for a finger, and none moves when a card is drawn (docs/DESIGN.md §5.1). */
class HandLayoutTest {
    private val phones = listOf(272f, 312f, 327f, 345f, 364f, 392f, 672f)    // inside the hand: phones of 320 to 440 dp, a tablet
    private val cards = listOf(57f, 68f, 78f, 96f, 112f, 128f)

    private fun everyLayout(check: (width: Float, card: Float) -> Unit) { for (w in phones) for (c in cards) check(w, c) }

    /** `free`: places for cards that are still to come, at the end of the last bunch. */
    private fun bunches(vararg sizes: Int, missing: Int = -1, free: Int = 0): List<HandLayout.Bunch> {
        var id = 0
        return sizes.mapIndexed { i, n ->
            HandLayout.Bunch(List(n) { id++ } + List(if (i == sizes.size - 1) free else 0) { HandLayout.FREE }, "group $i", i == missing)
        }
    }

    @Test fun `a drawn card moves no other`() = everyLayout { width, card ->
        for (n in 1..15) {
            val before = HandLayout.plain(List(n) { it }, n + 1, width, card)
            val after = HandLayout.plain(List(n + 1) { it }, n + 1, width, card)
            for (id in 0 until n) assertEquals("card $id of $n, $card wide, in $width", before.places[id], after.places[id])
        }
        // In groups the drawn card comes to the loose cards at the end.
        for (loose in 0..6) {
            val before = HandLayout.grouped(bunches(3, 3, 2, loose, missing = 2, free = 1), width, card)
            val after = HandLayout.grouped(bunches(3, 3, 2, loose + 1, missing = 2), width, card)
            assertEquals(8 + loose, before.places.size)
            for (id in 0 until 8 + loose) assertEquals("card $id in groups, $loose loose, $card wide, in $width", before.places[id], after.places[id])
            assertEquals(after.height, before.height, 0.01f)
        }
    }

    @Test fun `every card is in sight and wide enough for a finger`() = everyLayout { width, card ->
        for (n in 1..16) {
            val layout = HandLayout.plain(List(n) { it }, n, width, card)
            assertTrue(layout.places.values.all { it.x >= 0 && it.x + card <= width + 0.5f && it.y + layout.cardH <= layout.height + 0.5f })
            if (n > 1 && n <= 14) assertTrue("$n cards, $card wide, in $width: only ${layout.step} dp of a card to tap", layout.step >= 34f)
        }
        for (hand in listOf(bunches(3, 3, 2, 6, missing = 2), bunches(4, 4, 3, 3), bunches(7, 7), bunches(14), bunches(3, 3, 3, 3, 2))) {
            val layout = HandLayout.grouped(hand, width, card)
            assertEquals(14, layout.places.size)
            assertTrue(layout.places.values.all { it.x >= 0 && it.x + card <= width + 0.5f && it.y + layout.cardH <= layout.height + 0.5f })
        }
    }

    /** She takes a thrown card and gets another one with it: two new cards side by side at the end of her hand. */
    @Test fun `the word on a new card is never cut`() = everyLayout { width, card ->
        for (n in 2..16) {
            val layout = HandLayout.plain(List(n) { it }, n, width, card)
            assertEquals("the last of $n cards lies free", Alignment.BottomCenter, layout.badgeOn(n - 1))
            for (id in 0 until n - 1) {
                val at = layout.places.getValue(id)
                val over = (id + 1 until n).map { layout.places.getValue(it) }.filter { it.x < at.x + card && it.x + card > at.x && it.y < at.y + layout.cardH }
                val place = layout.badgeOn(id)
                if (over.any { it.y > at.y }) assertEquals("card $id of $n: the next row hides it", null, place)
                else assertEquals("card $id of $n", if (over.isEmpty()) Alignment.BottomCenter else Alignment.BottomStart, place)
            }
        }
        val arranged = HandLayout.grouped(bunches(3, 3, 2, 6), width, card)
        assertTrue("the names of the groups stand there", (0 until 14).all { arranged.badgeOn(it) == null })
    }

    /** Every row takes room from the table: eight arranged cards and the one she will draw need two rows, not three. */
    @Test fun `arranged cards take few rows`() {
        for ((width, card) in listOf(327f to 78f, 345f to 78f, 364f to 82f, 392f to 96f, 672f to 96f)) {
            val hand = HandLayout.grouped(bunches(3, 3, 2, 0, missing = 2, free = 1), width, card)
            assertEquals("rows, $card wide, in $width", 2, Math.round((hand.height - hand.cardH - HandLayout.LIFT) / hand.rowStep) + 1)
            assertTrue("$card wide, in $width: only ${hand.step} dp of a card to tap", hand.step >= 34f)
            assertEquals("the place of the missing card", 1, hand.gaps.size)
        }
    }

    /** Free space beside a row is used: with seven cards in a row the last one ends at the right edge, or the cards hardly overlap. */
    @Test fun `the cards use the whole width`() = everyLayout { width, card ->
        for (n in 2..14) {
            val layout = HandLayout.plain(List(n) { it }, n, width, card)
            val end = layout.places.values.maxOf { it.x } + card
            assertTrue("$n cards, $card wide, end at $end of $width", end > width - 1 || layout.step > card * 0.85f)
        }
    }
}
