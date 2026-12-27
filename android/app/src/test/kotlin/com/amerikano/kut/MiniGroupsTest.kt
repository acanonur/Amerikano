package com.amerikano.kut

import com.amerikano.core.Card
import com.amerikano.core.GroupKind
import com.amerikano.core.Meld
import com.amerikano.core.Suit
import com.amerikano.core.Suit.CLUBS
import com.amerikano.core.Suit.DIAMONDS
import com.amerikano.core.Suit.HEARTS
import com.amerikano.core.Suit.SPADES
import com.amerikano.kut.game.MiniLayout
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

/** All groups in short, while there is no room for whole cards on the table (docs/DESIGN.md §4.4). */
class MiniGroupsTest {
    private var cards = 0
    private var groups = 0

    /** Rank 0 is a joker. */
    private fun set(rank: Int, vararg suits: Suit?) =
        Meld(groups++, 0, GroupKind.set, suits.map { Card(cards++, it, if (it == null) 0 else rank) }, low = 0, rank = rank)
    private fun run(suit: Suit, vararg ranks: Int) =
        Meld(groups++, 0, GroupKind.run, ranks.map { Card(cards++, suit.takeIf { _ -> it != 0 }, it) }, suit, low = ranks.first(), rank = 0)
    private fun says(m: Meld) = MiniLayout.signs(m).joinToString("") { it.text }

    /** What the groups need in their place, line by line, and the number of lines. */
    private fun room(shown: MiniLayout.Shown, targets: Set<Int>): Pair<Float, Float> {
        val widths = shown.rows.mapIndexed { i, row ->
            val note = if (shown.more > 0 && i == shown.rows.lastIndex) listOf(MiniLayout.MORE) else emptyList()
            (row.map { MiniLayout.width(it, it.id in targets) } + note).let { it.sum() * shown.scale + (it.size - 1) * MiniLayout.GAP }
        }
        return widths.max() to shown.rows.size * (MiniLayout.LINE * shown.scale + MiniLayout.GAP) - MiniLayout.GAP
    }

    @Test fun `a set names its number once, a run its suit`() {
        assertEquals("7♠♥♦", says(set(7, SPADES, HEARTS, DIAMONDS)))
        assertEquals("10♠★♣", says(set(10, SPADES, null, CLUBS)))
        assertEquals("345♠", says(run(SPADES, 3, 4, 5)))
        assertEquals("QKA♥", says(run(HEARTS, 12, 13, 1)))
        assertEquals("3★56♠", says(run(SPADES, 3, 0, 5, 6)))
        // A long run says where it begins and where it ends. That is where cards can be added.
        assertEquals("3…9♦", says(run(DIAMONDS, 3, 4, 5, 6, 7, 8, 9)))
        assertEquals("★4…8★♣", says(run(CLUBS, 0, 4, 5, 6, 7, 8, 0)))
    }

    /** Every sign hides while its card is still flying to the group; the suit of a run and the number of a set stand for all cards. */
    @Test fun `every sign knows its card`() {
        val a = set(7, SPADES, null, DIAMONDS)
        assertEquals(listOf(null) + a.cards.map { it.id }, MiniLayout.signs(a).map { it.card })
        val b = run(HEARTS, 2, 3, 4)
        assertEquals(b.cards.map { it.id } + null, MiniLayout.signs(b).map { it.card })
    }

    @Test fun `a few groups are written large`() {
        val two = listOf(set(3, HEARTS, SPADES, DIAMONDS), run(SPADES, 5, 6, 7))
        val shown = MiniLayout.arrange(two, emptySet(), 328f, 75f)          // an iPhone 16e
        assertEquals(listOf(two), shown.rows)
        assertEquals(1.75f, shown.scale)
    }

    /** All four have opened the first hand: everybody has a set and a run. */
    @Test fun `eight groups are in sight on an ordinary phone`() {
        val eight = (2..5).flatMap { listOf(set(it, HEARTS, SPADES, DIAMONDS), run(CLUBS, it, it + 1, it + 2)) }
        for ((width, height) in listOf(298f to 56f, 328f to 75f, 331f to 84f, 350f to 62f)) {
            val shown = MiniLayout.arrange(eight, emptySet(), width, height)
            assertEquals("in $width x $height", eight, shown.rows.flatten())
            assertEquals(0, shown.more)
        }
    }

    @Test fun `a group that takes her card is never left out`() {
        val many = (1..13).flatMap { listOf(set(it, HEARTS, SPADES, DIAMONDS), set(it, CLUBS, null, HEARTS, SPADES)) }
        for ((width, height) in listOf(258f to 56f, 298f to 56f, 328f to 75f, 368f to 120f)) for (target in many) {
            val targets = setOf(target.id)
            val shown = MiniLayout.arrange(many, targets, width, height)
            assertEquals(many.size, shown.rows.flatten().size + shown.more)
            assertTrue("group ${target.id} in $width x $height", target in shown.rows.flatten())
            // The order only changes when it has to.
            val before = MiniLayout.arrange(many, emptySet(), width, height)
            if (many.indexOf(target) < before.rows.flatten().size - 1) assertEquals(many.take(shown.rows.flatten().size), shown.rows.flatten())
        }
    }

    @Test fun `nothing is wider or higher than its place`() {
        val all = (1..13).flatMap { listOf(run(CLUBS, it), set(it, HEARTS, SPADES, DIAMONDS, CLUBS), run(SPADES, 0, it, 0)) }
        for (count in 1..all.size) for (width in 250..700 step 30) for (height in 54..170 step 12) {
            val groups = all.take(count)
            val targets = setOf(groups.last().id)
            val shown = MiniLayout.arrange(groups, targets, width.toFloat(), height.toFloat())
            val (w, h) = room(shown, targets)
            assertTrue("$count groups in $width x $height take $w x $h", w <= width && h <= height)
            assertEquals(groups.toSet().size, shown.rows.flatten().toSet().size + shown.more)
        }
    }
}
