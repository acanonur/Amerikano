package com.amerikano.kut

import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test

class TextsTest {
    private val before = L10n.turkish
    @After fun restore() { L10n.turkish = before }

    @Test fun englishKnowsOneAndMany() {
        L10n.turkish = false
        assertEquals("1 card", L("common.cards", 1))
        assertEquals("2 cards", L("common.cards", 2))
        assertEquals("YOUR HAND (1 card)", L("hand.title", 1))
        assertEquals("0 points", L("common.points", 0))
        assertEquals("Group 1", L("tray.groupN", 1))                 // nothing special about this one
        L10n.turkish = true
        assertEquals("1 kart", L("common.cards", 1))
        assertEquals("ELİNİZ (1 kart)", L("hand.title", 1))
    }
}
