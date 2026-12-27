package com.amerikano.core

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PileTest {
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
