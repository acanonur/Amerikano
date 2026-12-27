@file:OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)

package com.amerikano.kut

import com.amerikano.core.Action
import com.amerikano.core.Card
import com.amerikano.core.GameState
import com.amerikano.core.GroupKind
import com.amerikano.core.Meld
import com.amerikano.core.Phase
import com.amerikano.core.PlayerState
import com.amerikano.core.Suit
import com.amerikano.kut.game.TableState
import com.amerikano.kut.session.HostSession
import com.amerikano.kut.session.Tone
import com.amerikano.kut.text.L
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancel
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** The banner says what she should do next. It has to be right above all when she can win the hand. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class CoachTest {
    private val players = listOf("Hatice", "Ayşe", "Mehmet", "Zeynep").mapIndexed { i, name -> PlayerState(i, name, isBot = i > 0, opened = true, turnsTaken = 3) }
    private val joker = Card.makeDeck(2, 2).first { it.isJoker }
    private fun card(suit: Suit, rank: Int) = Card.makeDeck(2, 2).first { it.suit == suit && it.rank == rank }

    /** All four have opened, she has drawn, and these cards are left. On the table: the seven, the eight and the nine of spades. */
    private fun atTheTable(vararg hand: Card, change: (GameState) -> GameState = { it }, test: (HostSession, TableState) -> Unit) = runTest {
        val run = listOf(7, 8, 9).map { card(Suit.SPADES, it) }
        val dealt = deal(players, contract = 0, hands = mapOf(0 to "", 1 to "2h 4h", 2 to "3h 5h", 3 to "6h 12h"))
        val state: GameState = dealt.copy(
            phase = Phase.play, deck = dealt.deck.filter { it !in run && it !in hand }, nextMeldID = 2,
            melds = listOf(Meld.make(run, allowJokers = true, config = dealt.config, owner = 1, id = 1)!!),
            players = dealt.players.map { if (it.id == 0) it.copy(hand = hand.toList()) else it },
        )
        val scope = CoroutineScope(StandardTestDispatcher(testScheduler) + Job())
        try { HostSession(change(state), 0, scope = scope).let { test(it, TableState(it, scope, still = true)) } } finally { scope.cancel() }
    }

    private fun TableState.says(s: HostSession) = coach(s.state!!).text

    @Test fun `her last card wins the hand`() = atTheTable(card(Suit.HEARTS, 6)) { session, table ->
        assertEquals(L("coach.lastCard"), table.says(session))
        assertEquals("the third step: throw", 2, table.step(session.state!!))
        table.coach(session.state!!).action!!()                                         // a tap on the banner picks the card
        assertEquals(session.state!!.players[0].hand[0].id, table.selected)
        assertEquals("she only has to throw it", L("coach.lastCard"), table.says(session))
        table.discard(session.state!!.players[0].hand[0])
        assertEquals(0, session.state!!.lastResult!!.winnerSeat)
    }

    /** "Done. Ayşe is playing now." is said after her own turn, not when a new hand begins. */
    @Test fun `a new hand begins without done`() = atTheTable(card(Suit.HEARTS, 6)) { session, table ->
        table.update(session.state!!)
        table.discard(session.state!!.players[0].hand[0])
        table.update(session.state!!)
        session.submit(Action.NextHand)
        table.update(session.state!!)
        val first = session.state!!.players[session.state!!.current]
        assertEquals(if (first.id == 0) L("coach.yourTurnDraw") else L("coach.otherTurn", first.name), table.says(session))
        assertEquals("somebody else begins", true, first.id != 0)
    }

    /** The others' points even count twice, so nobody asks whether she is sure. */
    @Test fun `a joker is the best last card`() = atTheTable(joker) { session, table ->
        table.tapCard(joker.id)
        assertEquals(L("coach.lastCard"), table.says(session))
        assertEquals(Tone.READY, table.coach(session.state!!).tone)
        table.discard(joker)
        assertEquals(0, session.state!!.lastResult!!.winnerSeat)
        assertEquals(2, session.state!!.lastResult!!.multiplier)
    }

    @Test fun `before that a joker is too good to throw`() = atTheTable(joker, card(Suit.HEARTS, 6)) { session, table ->
        table.tapCard(joker.id)
        assertEquals("it fits the group on the table", L("coach.pickTarget"), table.says(session))
        assertEquals("the second step: add", 1, table.step(session.state!!))
    }

    /** The thrown cards become the next deck, twice in a hand. After that a tap on the deck ends the hand, and she reads so before. */
    @Test fun `an empty deck`() {
        fun emptied(times: Int) = { s: GameState -> s.copy(phase = Phase.draw, deck = emptyList(), discard = s.deck.take(6), reshuffles = times) }
        atTheTable(card(Suit.HEARTS, 6), change = emptied(1)) { session, table -> assertEquals(L("coach.yourTurnDraw"), table.says(session)) }
        atTheTable(card(Suit.HEARTS, 6), change = emptied(2)) { session, table ->
            assertEquals(L("coach.deckOver"), table.says(session))
            table.draw(Action.DrawDeck)
            assertEquals(Phase.handOver, session.state!!.phase)
        }
    }

    /** The ten also fits the group on the table. Throwing it is what she does in every turn. */
    @Test fun `the hint picks her last card`() = atTheTable(card(Suit.SPADES, 10)) { session, table ->
        table.hint()
        assertEquals(session.state!!.players[0].hand[0].id, table.selected)
        assertEquals(L("coach.lastCard"), table.says(session))
        assertEquals("a run of three", GroupKind.run, session.state!!.melds.single().kind)
        table.tapGroup(session.state!!.melds.single())                                  // that wins as well
        assertEquals(0, session.state!!.lastResult!!.winnerSeat)
    }
}
