package com.amerikano.kut

import com.amerikano.core.Card
import com.amerikano.core.HandResult
import com.amerikano.core.LobbyPolicy
import com.amerikano.core.PlayerState
import com.amerikano.kut.game.winnerText
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Test

class TextsTest {
    private val before = L10n.turkish
    @After fun restore() { L10n.turkish = before }

    /** She copies the whole message and puts it into the field, because messengers copy nothing smaller. */
    @Test fun theCodeIsFoundInWhatWasTypedOrPasted() {
        val invitations = listOf(true, false).map { L10n.turkish = it; L("online.shareText", "PANA7") }
        for (typed in listOf("PANA7", "pana7", " PANA7\n", "PANA 7", "pa-na/7", "Kod: PANA7", "[27.12.2026 14:05] Anna: ${invitations[0]} \n", "Kod: PANA7 https://example.com/PANA hadi gel") + invitations)
            assertEquals(typed, "PANA7", LobbyPolicy.tableCode(typed))
        assertEquals("not finished yet", "PAN", LobbyPolicy.tableCode("Pan"))
        assertEquals("a letter too many stays in sight", "PANA77", LobbyPolicy.tableCode("PANA77"))
        assertEquals("but the field has an end", "PANA7777", LobbyPolicy.tableCode("PANA7777X"))
        assertEquals("", LobbyPolicy.tableCode(" / "))
    }

    /** When the deck ran out, nobody has finished the hand: whoever holds the least wins it. */
    @Test fun whoWonTheHand() {
        L10n.turkish = true
        val her = PlayerState(0, "Hatice", isBot = false)
        val other = PlayerState(1, "Ayşe", isBot = true)
        fun result(winner: Int, left: List<Card>) = HandResult(winner, listOf(0, 0), 1, "", List(2) { if (it == winner) left else emptyList() })
        assertEquals("Elinizi bitirdiniz!", winnerText(her, result(0, emptyList()), 0))
        assertEquals("Ayşe eli bitirdi", winnerText(other, result(1, emptyList()), 0))
        val two = Card.makeDeck(2, 2).take(2)
        assertEquals("Eli siz kazandınız!", winnerText(her, result(0, two), 0))
        assertEquals("Ayşe eli kazandı", winnerText(other, result(1, two), 0))
        assertEquals("of an earlier hand only the points are known", "Ayşe eli bitirdi", winnerText(other, null, 0))
    }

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
