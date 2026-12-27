@file:OptIn(ExperimentalTestApi::class, ExperimentalCoroutinesApi::class)

package com.amerikano.kut

import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.click
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.v2.runAndroidComposeUiTest
import com.amerikano.core.Advisor
import com.amerikano.core.BotLevel
import com.amerikano.core.GameState
import com.amerikano.core.GroupKind
import com.amerikano.core.Meld
import com.amerikano.core.Phase
import com.amerikano.core.PlayerState
import com.amerikano.core.RuleConfig
import com.amerikano.core.Suit
import com.amerikano.kut.game.GameScreen
import com.amerikano.kut.game.TutorialEnd
import com.amerikano.kut.game.TutorialScreen
import com.amerikano.kut.online.Account
import com.amerikano.kut.online.Backend
import com.amerikano.kut.screens.App
import com.amerikano.kut.screens.Nav
import com.amerikano.kut.session.Clock
import com.amerikano.kut.session.GameStore
import com.amerikano.kut.session.HostSession
import com.amerikano.kut.settings.AppLanguage
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.AppScale
import com.amerikano.kut.ui.Message
import com.amerikano.kut.ui.OverlayHost
import com.amerikano.kut.ui.spokenGroup
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.Job
import kotlinx.coroutines.test.StandardTestDispatcher
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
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
        setContent { AppScale { OverlayHost { GameScreen(session, {}, {}) } } }
        return session
    }

    private class Played(var turns: Int = 0, var openings: Int = 0, var groups: Int = 0, var answers: Int = 0, var results: Int = 0)

    /** One look at the screen, and one touch if there is something to do. */
    private fun ComposeUiTest.step(session: HostSession, played: Played) {
        pass(300)
        val s = session.state!!
        pass(50)                                                     // what the game has decided is on the screen one frame later
        when {
            // Tapped twice, as with a mouse. The second tap may not press what comes up in the place of the button.
            offers(L("result.next")) -> { pass(700); touch(L("result.next"), twice = true); played.results += 1 }
            offers(L("result.finish")) -> { pass(700); touch(L("result.finish"), twice = true) }
            session.claimOffer != null && offers(L("claim.pass")) -> { touch(L(if (played.answers % 2 == 0) "claim.take" else "claim.pass")); played.answers += 1 }
            s.current != 0 || (s.phase != Phase.draw && s.phase != Phase.play) -> Unit
            s.phase == Phase.draw -> touch(if (played.turns % 4 == 3) L("game.drawDiscard", s.discard.last().label) else L("game.drawDeck"))
            offers(L("tray.finishHand")) -> touch(L("tray.finishHand"))
            offers(L("tray.put")) -> touch(L("tray.put"))
            offers(L("game.showOpening")) -> { touch(L("game.showOpening")); played.openings += 1 }
            offers(L("game.showNewGroup")) -> { touch(L("game.showNewGroup")); played.groups += 1 }
            else -> {
                val card = s.players[0].hand.let { hand -> Advisor.hint(s, 0).discardID?.let { id -> hand.first { it.id == id } } ?: hand.last() }
                touch(card)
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
        pass(4_000)
        assertEquals("the result between the hands", 1, played.results)
        assertTrue("she had turns: ${played.turns}", played.turns > 5)
        touch(L("result.extraHand"))
        pass(2_000)
        assertEquals("one more hand", 2, session.state!!.handIndex)
        assertTrue(session.state!!.phase == Phase.draw || session.state!!.phase == Phase.play)
    }

    @Test fun `a hand is opened with chosen cards and played out in one go`() = runAndroidComposeUiTest<ComponentActivity> {
        // The last hand of the list: every card has to be in a group, one is left to throw.
        val session = show(deal(players, contract = 15, hands = mapOf(0 to "7s 7h 7c 9s 9h 9c 3d 4d 5d 6d 11s 11h 11c"), deck = "2c"))
        assertTrue(session.state!!.contract.goOutFromHand)
        pass(1_000)
        touch(L("game.drawDeck")); pass(1_000)
        touch(L("game.arrangeMyself")); pass(500)
        val hand = session.state!!.players[0].hand
        fun put(rank: Int, suit: Suit) { touch(hand.first { it.rank == rank && it.suit == suit }); pass(400) }
        for (rank in listOf(7, 9, 11)) for (suit in listOf(Suit.CLUBS, Suit.SPADES, Suit.HEARTS)) put(rank, suit)
        touch(L("tray.finishHand")); pass(500)
        assertEquals("not ready yet, so nothing happens", Phase.play, session.state!!.phase)
        for (rank in listOf(5, 3, 6, 4)) put(rank, Suit.DIAMONDS)
        touch(L("tray.finishHand")); pass(3_000)
        assertEquals("she has finished the hand", 0, session.state!!.lastResult!!.winnerSeat)
        assertTrue(offers(L("result.finish")) || offers(L("result.next")))
    }

    @Test fun `a card is added to a group on the table by touching both`() = runAndroidComposeUiTest<ComponentActivity> {
        val session = show(deal(players, contract = 0, hands = mapOf(0 to "7s 7h 7c 3d 4d 5d 9s 1h 12c 2s 10h 13s 8c"), deck = "6d"))
        pass(1_000)
        touch(L("game.drawDeck")); pass(1_000)
        touch(L("game.showOpening")); touch(L("tray.put")); pass(1_500)
        assertTrue(session.state!!.players[0].opened)
        // Laying off starts one turn later, so she throws a card first and waits for her next turn.
        val before = session.state!!.players[0].hand.first { it.rank == 13 }
        touch(before); touch(L("game.discardCard", before.label))
        var looks = 0
        while (session.state!!.run { current != 0 || phase != Phase.draw }) {
            check(looks++ < 400) { "her turn does not come" }
            pass(300)
            if (session.claimOffer != null && offers(L("claim.pass"))) touch(L("claim.pass"))
        }
        pass(300)
        touch(L("game.drawDeck")); pass(1_000)
        val six = session.state!!.players[0].hand.first { it.rank == 6 && it.suit == Suit.DIAMONDS }
        touch(six)
        pass(500)
        val run = session.state!!.melds.first { it.owner == 0 && it.kind == GroupKind.run }
        touch(run.cards.take(2).joinToString(", ") { L10n.cardName(it) }); pass(1_000)
        assertTrue("the six is on the table", session.state!!.melds.first { it.id == run.id }.cards.any { it.id == six.id })
    }

    @Test fun `what is tapped twice counts once`() = runAndroidComposeUiTest<ComponentActivity> {
        val session = show(deal(players, contract = 0, hands = mapOf(0 to "7s 8h 11c 3d 4d 9s 1h 12c 2s 10h 13s 8c"), deck = "6d"))
        pass(1_000)
        val king = session.state!!.players[0].hand.first { it.rank == 13 }
        touch(king, twice = true); pass(300)
        assertTrue("the card stays picked", offers(L("hand.moveLeft")))
        val place = session.handOrder.indexOf(king.id)
        touch(L("hand.moveLeft"), twice = true); pass(300)
        assertEquals("but every step counts", place - 2, session.handOrder.indexOf(king.id))
        touch(king); pass(500)
        assertFalse("a tap later puts it down", offers(L("hand.moveLeft")))
        touch(L("hand.sort"), twice = true); pass(300)
        assertTrue("the question waits for her answer", offers(L("hand.sortBySuit")))
        touch(L("common.cancel"), twice = true); pass(300)
        assertFalse(offers(L("hand.sortBySuit")))
        assertEquals("nothing has been played", Phase.draw, session.state!!.phase)
    }

    @Test fun `what comes up while she is tapping cannot be missed`() = runAndroidComposeUiTest<ComponentActivity> {
        mainClock.autoAdvance = false
        var comes by mutableStateOf(false)
        var closed = 0
        fun beside() { onRoot().performTouchInput { click(Offset(20f, height / 2f)) }; pass(500) }
        setContent { AppScale { OverlayHost { if (comes) Message(L("online.hostLeftTitle"), L("online.hostLeftBody")) { closed += 1 } } } }
        comes = true
        pass(200)
        touch(L("common.ok"))
        assertEquals("she was about to tap something else", 0, closed)
        pass(700)
        beside()
        assertEquals("it stays until she has pressed its button", 0, closed)
        touch(L("common.ok"))
        assertEquals(1, closed)
    }

    @Test fun `every group on a full table is in sight, and the one that takes her card can be tapped`() = runAndroidComposeUiTest<ComponentActivity> {
        // Three computers have two groups each. Her ten of spades belongs to the very last one.
        val dealt = deal(
            players.map { it.copy(opened = true, turnsTaken = 3) }, contract = 0,
            hands = mapOf(0 to "10s 2h 4c 8d 13c", 1 to "3s 3h 3d 5s 5h 5d", 2 to "6s 6h 6d 12s 12h 12d", 3 to "1s 1h 1d 7s 8s 9s"),
        )
        val melds = (1..3).flatMap { seat -> dealt.players[seat].hand.chunked(3).map { it to seat } }
            .mapIndexed { i, (cards, seat) -> Meld.make(cards, allowJokers = true, config = dealt.config, owner = seat, id = i + 1)!! }
        val session = show(
            dealt.copy(
                phase = Phase.play, melds = melds, nextMeldID = 7, deck = dealt.deck.dropLast(9),
                players = dealt.players.map { p -> if (p.id == 0) p else p.copy(hand = dealt.deck.takeLast(9).chunked(3)[p.id - 1]) },
            ),
        )
        pass(1_000)
        for (m in melds) assertTrue("she can see '${spokenGroup(m)}'", wholeInSight(spokenGroup(m)))
        val run = spokenGroup(melds.last())
        assertFalse("it takes no card yet", offers(run))
        touch(session.state!!.players[0].hand.first { it.rank == 10 }); pass(1_000)
        for (m in melds) assertTrue("she can still see '${spokenGroup(m)}'", wholeInSight(spokenGroup(m)))
        touch(run); pass(1_000)
        assertEquals("the ten is on the table", 4, session.state!!.melds.last().cards.size)
    }

    @Test fun `the lesson can be finished`() = runAndroidComposeUiTest<ComponentActivity> {
        mainClock.autoAdvance = false
        var end: TutorialEnd? = null
        setContent { AppScale { TutorialScreen { end = it } } }
        finishTheLesson()
        assertEquals(TutorialEnd.START_REAL, end)
        assertTrue(AppSettings.hasSeenTutorial)
    }

    private fun ComposeUiTest.finishTheLesson() {
        fun next() { pass(1_000); touch(L("common.next")); pass(1_000) }
        pass(1_000)
        assertTrue("she can go on without knowing what to do", offers(L("common.next")))
        touch(lessonCard(7)); next()
        next()
        assertFalse("now she has to draw", offers(L("common.next")))
        touch(L("game.drawDeck")); next()
        touch(L("hand.autoArrange")); next()
        touch(L("coach.openReady")); pass(1_000)                      // the banner is what this step is about
        touch(L("tray.put")); next()
        touch(lessonCard(13))
        touch(L("game.discardCard", ""))
        pass(1_000)
        touch(L("tutorial.playReal"))
    }

    @Test fun `a saved game is never replaced without asking, not even after the lesson`() = runAndroidComposeUiTest<ComponentActivity> {
        mainClock.autoAdvance = false
        Backend.isConfigured = false
        Account.continueAsGuest("Hatice")
        GameStore.save(GameState.new(players, RuleConfig(), 3uL), 0, emptyList())
        Nav.home()
        setContent { AppScale { App() } }
        pass(1_000)
        touch(L("home.settings")); pass(1_000)
        press(L("settings.tutorialAgain")); pass(1_000)
        finishTheLesson(); pass(1_000)
        assertTrue("she is asked", offers(L("common.cancel")))
        touch(L("common.cancel")); pass(1_000)
        assertEquals("she is at home again", null, Nav.page)
        assertTrue("with her game", offers(L("home.continue")))
        touch(L("home.newGame")); pass(1_000)
        assertTrue("she is asked", offers(L("common.cancel")))
        GameStore.clear()
        Nav.asksToReplace = false
    }
}
