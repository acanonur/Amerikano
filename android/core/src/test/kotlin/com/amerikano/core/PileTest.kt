package com.amerikano.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PileTest {
    /** Also when it is empty: then the thrown cards are the next deck, twice in a hand. With nothing left the hand ends. */
    @Test fun `the deck says how many cards there are to draw`() {
        var s = GameState.new(List(4) { PlayerState(it, "B$it", isBot = true) }, RuleConfig(), 5uL)
        var refilled = 0
        while (s.phase == Phase.draw) {
            val left = s.cardsToDraw
            if (s.deck.isEmpty() && left > 0) refilled += 1
            s = s.applying(Action.DrawDeck, s.current)
            if (left == 0) break
            assertEquals(left - 1, s.deck.size)
            s = s.applying(Action.Discard(s.players[s.current].hand[0].id), s.current)
        }
        assertEquals(Phase.handOver, s.phase)
        assertEquals(2, refilled)
        assertTrue("the smallest hand wins", s.lastResult!!.winnerSeat != null)
    }

    @Test fun `the pile says who threw its top card`() {
        var taken = 0
        for (seed in 1uL..30uL) {
            var s = GameState.new(List(4) { PlayerState(it, "B$it", isBot = true) }, RuleConfig(), seed)
            val threw = HashMap<Int, Int>()                          // card -> seat
            assertNull("the first card comes from the deck", s.topThrownBy)
            while (s.phase == Phase.draw || s.phase == Phase.play) {
                val seat = s.current
                val before = s.discard.size
                s = s.applying(Bot.nextAction(s, seat), seat)
                if (s.discard.size > before) threw[s.discard.last().id] = seat
                if (s.discard.size < before) taken += 1
                assertEquals(s.discard.lastOrNull()?.let { threw[it.id] }, s.topThrownBy)
            }
        }
        assertTrue("$taken cards were taken", taken > 50)
    }
}
