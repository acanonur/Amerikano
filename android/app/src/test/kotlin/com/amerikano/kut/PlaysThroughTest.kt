@file:OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)

package com.amerikano.kut

import androidx.activity.ComponentActivity
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.v2.runAndroidComposeUiTest
import com.amerikano.core.Advisor
import com.amerikano.core.BotLevel
import com.amerikano.core.Card
import com.amerikano.core.GameState
import com.amerikano.core.GroupKind
import com.amerikano.core.Phase
import com.amerikano.core.PlayerState
import com.amerikano.core.RuleConfig
import com.amerikano.core.Suit
import com.amerikano.kut.game.GameScreen
import com.amerikano.kut.game.TutorialEnd
import com.amerikano.kut.game.TutorialScreen
import com.amerikano.kut.session.Clock
import com.amerikano.kut.session.HostSession
import com.amerikano.kut.settings.AppLanguage
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.AppScale
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.test.StandardTestDispatcher
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Somebody who only touches what the screen offers has to be able to play a game to the end. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36], qualifiers = "tr-w411dp-h891dp-port-420dpi")
class PlaysThroughTest {
    @Before fun turkish() = AppSettings.choose(AppLanguage.tr)

    private val players = listOf(PlayerState(0, "Hatice", isBot = false, turnsTaken = 1)) +
        listOf("Ayşe", "Mehmet", "Zeynep").mapIndexed { i, name -> PlayerState(i + 1, name, isBot = true, botLevel = BotLevel.easy) }

    private fun ComposeUiTest.show(state: GameState): HostSession {
        mainClock.autoAdvance = false
        Clock.now = { 800_000_000 + mainClock.currentTime / 1000.0 }
        val session = HostSession(state, 0, scope = CoroutineScope(StandardTestDispatcher(mainClock.scheduler) + Job()))
        setContent { AppScale { GameScreen(session, {}, {}) } }
        return session
    }

    /** "7s 10h": her hand and the next cards of the deck; everybody else gets what is left. */
    private fun deal(contract: Int, hand: String, deck: String): GameState {
        val pool = Card.makeDeck(2, 2).toMutableList()
        fun cards(spec: String) = spec.split(" ").map { word ->
            val suit = when (word.last()) { 's' -> Suit.SPADES; 'h' -> Suit.HEARTS; 'd' -> Suit.DIAMONDS; else -> Suit.CLUBS }
            pool.removeAt(pool.indexOfFirst { it.suit == suit && it.rank == word.dropLast(1).toInt() })
        }
        val hers = cards(hand); val next = cards(deck)
        val others = List(3) { List(13) { pool.removeAt((it * 7) % pool.size) } }
        return GameState.scripted(players, RuleConfig(), listOf(hers) + others, pool + next.reversed(), listOf(pool.removeAt(3)), contract)
    }

    private class Played(var turns: Int = 0, var openings: Int = 0, var groups: Int = 0, var answers: Int = 0, var results: Int = 0)

    /** One look at the screen, and one touch if there is something to do. */
    private fun ComposeUiTest.step(session: HostSession, played: Played) {
        mainClock.advanceTimeBy(300)
        val s = session.state!!
        when {
            offers(L("result.next")) -> { touch(L("result.next")); played.results += 1 }
            offers(L("result.finish")) -> touch(L("result.finish"))
            session.claimOffer != null && offers(L("claim.pass")) -> { touch(L(if (played.answers % 2 == 0) "claim.take" else "claim.pass")); played.answers += 1 }
            s.current != 0 || (s.phase != Phase.draw && s.phase != Phase.play) -> Unit
            s.phase == Phase.draw -> touch(if (played.turns % 4 == 3) L("game.drawDiscard", s.discard.last().label) else L("game.drawDeck"))
            offers(L("tray.finishHand")) -> touch(L("tray.finishHand"))
            offers(L("tray.put")) -> touch(L("tray.put"))
            offers(L("game.showOpening")) -> { touch(L("game.showOpening")); played.openings += 1 }
            offers(L("game.showNewGroup")) -> { touch(L("game.showNewGroup")); played.groups += 1 }
            else -> {
                val card = s.players[0].hand.let { hand -> Advisor.hint(s, 0).discardID?.let { id -> hand.first { it.id == id } } ?: hand.last() }
                touch(L10n.cardName(card), corner = true)
                touch(L("game.discardCard", card.label))
                played.turns += 1
            }
        }
    }

    @Test fun `a game from the first card to one more hand`() = runAndroidComposeUiTest<ComponentActivity> {
        val session = show(GameState.new(players, RuleConfig(handsToPlay = 2), 12uL))
        val played = Played()
        var looks = 0
        while (session.state!!.phase != Phase.gameOver) { check(looks++ < 3_000) { "stuck: ${session.state!!.phase} ${session.state!!.current}" }; step(session, played) }
        mainClock.advanceTimeBy(4_000)
        assertEquals("the result between the hands", 1, played.results)
        assertTrue("she had turns: ${played.turns}", played.turns > 5)
        touch(L("result.extraHand"))
        mainClock.advanceTimeBy(2_000)
        assertEquals("one more hand", 2, session.state!!.handIndex)
        assertTrue(session.state!!.phase == Phase.draw || session.state!!.phase == Phase.play)
    }

    @Test fun `a hand is opened with chosen cards and played out in one go`() = runAndroidComposeUiTest<ComponentActivity> {
        // The last hand of the list: every card has to be in a group, one is left to throw.
        val session = show(deal(contract = 15, hand = "7s 7h 7c 9s 9h 9c 3d 4d 5d 6d 11s 11h 11c", deck = "2c"))
        assertTrue(session.state!!.contract.goOutFromHand)
        mainClock.advanceTimeBy(1_000)
        touch(L("game.drawDeck")); mainClock.advanceTimeBy(1_000)
        touch(L("game.arrangeMyself")); mainClock.advanceTimeBy(500)
        val hand = session.state!!.players[0].hand
        fun put(rank: Int, suit: Suit) { touch(L10n.cardName(hand.first { it.rank == rank && it.suit == suit }), corner = true); mainClock.advanceTimeBy(400) }
        for (rank in listOf(7, 9, 11)) for (suit in listOf(Suit.CLUBS, Suit.SPADES, Suit.HEARTS)) put(rank, suit)
        touch(L("tray.finishHand")); mainClock.advanceTimeBy(500)
        assertEquals("not ready yet, so nothing happens", Phase.play, session.state!!.phase)
        for (rank in listOf(5, 3, 6, 4)) put(rank, Suit.DIAMONDS)
        touch(L("tray.finishHand")); mainClock.advanceTimeBy(3_000)
        assertEquals("she has finished the hand", 0, session.state!!.lastResult!!.winnerSeat)
        assertTrue(offers(L("result.finish")) || offers(L("result.next")))
    }

    @Test fun `a card is added to a group on the table by touching both`() = runAndroidComposeUiTest<ComponentActivity> {
        val session = show(deal(contract = 0, hand = "7s 7h 7c 3d 4d 5d 9s 1h 12c 2s 10h 13s 8c", deck = "6d"))
        mainClock.advanceTimeBy(1_000)
        touch(L("game.drawDeck")); mainClock.advanceTimeBy(1_000)
        touch(L("game.showOpening")); touch(L("tray.put")); mainClock.advanceTimeBy(1_500)
        assertTrue(session.state!!.players[0].opened)
        // Laying off starts one turn later, so she throws a card first and waits for her next turn.
        val before = session.state!!.players[0].hand.first { it.rank == 13 }
        touch(L10n.cardName(before), corner = true); touch(L("game.discardCard", before.label))
        var looks = 0
        while (session.state!!.run { current != 0 || phase != Phase.draw }) {
            check(looks++ < 400) { "her turn does not come" }
            mainClock.advanceTimeBy(300)
            if (session.claimOffer != null && offers(L("claim.pass"))) touch(L("claim.pass"))
        }
        touch(L("game.drawDeck")); mainClock.advanceTimeBy(1_000)
        val six = session.state!!.players[0].hand.first { it.rank == 6 && it.suit == Suit.DIAMONDS }
        touch(L10n.cardName(six), corner = true)
        mainClock.advanceTimeBy(500)
        val run = session.state!!.melds.first { it.owner == 0 && it.kind == GroupKind.run }
        touch(run.cards.take(2).joinToString(", ") { L10n.cardName(it) }); mainClock.advanceTimeBy(1_000)
        assertTrue("the six is on the table", session.state!!.melds.first { it.id == run.id }.cards.any { it.id == six.id })
    }

    @Test fun `the lesson can be finished`() = runAndroidComposeUiTest<ComponentActivity> {
        mainClock.autoAdvance = false
        var end: TutorialEnd? = null
        setContent { AppScale { TutorialScreen { end = it } } }
        fun next() { mainClock.advanceTimeBy(1_000); touch(L("common.next")); mainClock.advanceTimeBy(1_000) }
        mainClock.advanceTimeBy(1_000)
        touch("7", corner = true); next()
        next()
        touch(L("game.drawDeck")); next()
        touch(L("hand.autoArrange")); next()
        touch(L("game.showOpening")); next()
        touch(L("tray.put")); next()
        touch(L10n.cardName(com.amerikano.core.Tutorial.lessonState("", emptyList()).players[0].hand.first { it.rank == 13 }), corner = true)
        touch(L("game.discardCard", ""))
        mainClock.advanceTimeBy(1_000)
        touch(L("tutorial.playReal"))
        assertEquals(TutorialEnd.START_REAL, end)
        assertTrue(AppSettings.hasSeenTutorial)
    }
}
