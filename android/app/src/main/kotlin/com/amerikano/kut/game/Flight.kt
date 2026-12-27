package com.amerikano.kut.game

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.toSize
import androidx.compose.ui.util.lerp
import com.amerikano.core.Card
import com.amerikano.core.GameState
import com.amerikano.core.Meld
import com.amerikano.core.Move
import com.amerikano.kut.session.Sound
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.ui.CardView
import com.amerikano.kut.ui.cardHeight

// Cards travel (docs/DESIGN.md §3.6): every public move is a card that goes from one place on the table to another, so she
// sees who did what without reading. The views mark their places with `spot(...)`; `FlightLayer` draws the cards that are on
// their way above everything else and never takes a touch.

/** A place on the table. */
sealed interface Spot {
    data object Deck : Spot
    data object Discard : Spot
    data object Hand : Spot
    data object Table : Spot
    data class Seat(val seat: Int) : Spot
    data class OneCard(val id: Int) : Spot
    data class Group(val id: Int) : Spot
}

/** One card (or a small fan of cards) on its way. */
data class Flight(val id: Int, val card: Card, val from: Spot, val to: Spot, val count: Int = 1)

/**
 * Knows which moves have already been shown. A move is "on its way" from the moment it appears in the state until its card
 * has arrived, so the very first picture after a move already leaves the card's new place empty.
 */
class FlightBoard {
    /** The number of the last move whose card has arrived. Null before the table is shown for the first time. */
    var landed by mutableStateOf<Int?>(null)
        private set
    /** Which hand the numbers belong to: they start again with every deal. */
    var hand = -1
        private set
    /** Where everything is, or was before it left the screen (in pixels of the window). */
    val places = HashMap<Spot, Rect>()

    fun land(seq: Int) { landed = maxOf(landed ?: 0, seq) }
    /** Everything up to `seq` is simply there: a new hand, undo, "hurry", or no animations. */
    fun skipTo(seq: Int) { landed = seq }
    fun begin(hand: Int, seq: Int) { this.hand = hand; skipTo(seq) }

    /** The moves whose cards are still travelling. More than three at once (the phone was asleep) are not replayed. */
    fun pending(s: GameState, still: Boolean): List<Move> {
        val done = landed ?: return emptyList()
        if (hand != s.handIndex || still) return emptyList()
        val fresh = s.moves.orEmpty().filter { it.seq > done }
        return if (fresh.size > 3) emptyList() else fresh
    }

    /** On a very full table some groups are only counted; their cards then fly to the table as such. */
    internal fun target(f: Flight): Rect? {
        val table = places[Spot.Table]
        if (f.to !is Spot.Group || table == null) return places[f.to]
        val group = places[f.to] ?: return table
        val center = Offset(group.center.x.coerceIn(table.left, table.right), group.center.y.coerceIn(table.top, table.bottom))
        return Rect(center - Offset(group.width / 2, group.height / 2), group.size)
    }

    companion object {
        /** Milliseconds a card is on its way. */
        val duration: Int get() = (360 * AppSettings.gameSpeed.animation).toInt()

        /** The card a move carries. Drawing from the deck is public but the card is not, except to the person who drew it. */
        fun flight(m: Move, s: GameState, mySeat: Int): Flight? {
            val mine = m.seat == mySeat
            val card = m.card
            fun home(c: Card): Spot = if (mine) Spot.OneCard(c.id) else Spot.Seat(m.seat)
            return when (m.kind) {
                Move.Kind.drawDeck -> (if (mine) s.players[mySeat].hand.lastOrNull() else Card.hidden)?.let { Flight(m.seq, it, Spot.Deck, home(it)) }
                Move.Kind.drawDiscard, Move.Kind.claim -> card?.let { Flight(m.seq, it, Spot.Discard, home(it)) }
                Move.Kind.discard -> card?.let { Flight(m.seq, it, home(it), Spot.Discard) }
                Move.Kind.open, Move.Kind.newGroup -> s.melds.lastOrNull { it.owner == m.seat }
                    ?.let { Flight(m.seq, it.cards.first(), if (mine) Spot.Hand else Spot.Seat(m.seat), Spot.Group(it.id), count = 3) }
                Move.Kind.layOff, Move.Kind.swapJoker -> card?.let { c -> s.groupWith(c.id)?.let { Flight(m.seq, c, home(c), Spot.Group(it.id)) } }
            }
        }

        /** Cards of groups that must not be visible yet. */
        fun hiddenOnTable(moves: List<Move>, s: GameState): Set<Int> = moves.flatMapTo(HashSet()) { m ->
            when (m.kind) {
                Move.Kind.open -> s.melds.filter { it.owner == m.seat }.flatMap { g -> g.cards.map { it.id } }
                Move.Kind.newGroup -> s.melds.lastOrNull { it.owner == m.seat }?.cards?.map { it.id }.orEmpty()
                Move.Kind.layOff, Move.Kind.swapJoker -> listOfNotNull(m.card?.id)
                else -> emptyList()
            }
        }

        /** Cards make a sound when they are put down (late), and a soft slide when they are taken. */
        fun sound(m: Move): Pair<Sound, Boolean> = when (m.kind) {
            Move.Kind.drawDeck, Move.Kind.drawDiscard, Move.Kind.claim -> Sound.SLIDE to false
            Move.Kind.open, Move.Kind.newGroup -> Sound.OPENED to true
            else -> Sound.PLACE to true
        }
    }
}

fun GameState.groupWith(card: Int): Meld? = melds.firstOrNull { g -> g.cards.any { it.id == card } }

val LocalFlightBoard = staticCompositionLocalOf { FlightBoard() }

/** Marks this view as a place that cards fly from or to. */
@Composable
fun Modifier.spot(spot: Spot): Modifier {
    val board = LocalFlightBoard.current
    return onGloballyPositioned { board.places[spot] = Rect(it.positionInRoot(), it.size.toSize()) }
}

/** Draws the travelling cards. */
@Composable
fun FlightLayer(flights: List<Flight>, board: FlightBoard) {
    var origin by remember { mutableStateOf(Offset.Zero) }
    Box(Modifier.fillMaxSize().clearAndSetSemantics { }.onGloballyPositioned { origin = it.positionInRoot() }) {
        for (f in flights) key(f.id) { FlyingCard(f, board) { origin } }
    }
}

@Composable
private fun FlyingCard(flight: Flight, board: FlightBoard, origin: () -> Offset) {
    val progress = remember { Animatable(0f) }
    val width = 76.dp
    val widthPx = with(LocalDensity.current) { width.toPx() }
    val heightPx = with(LocalDensity.current) { cardHeight(width).toPx() }
    LaunchedEffect(Unit) {
        withFrameNanos { }                                   // after this the new places are known
        if (board.places[flight.from] != null && board.target(flight) != null) progress.animateTo(1f, tween(FlightBoard.duration, easing = FastOutSlowInEasing))
        board.land(flight.id)
    }
    /** Cards take the size of the card they come from or go to; at a player's plate they are small. */
    fun scale(spot: Spot, r: Rect) = when (spot) {
        is Spot.Seat -> 0.45f
        is Spot.OneCard, Spot.Deck, Spot.Discard -> (r.width / widthPx).coerceIn(0.5f, 1.8f)
        else -> (r.height / heightPx).coerceIn(0.4f, 0.85f)             // as high as the small cards
    }
    Box(
        Modifier.size(width, cardHeight(width)).graphicsLayer {
            val from = board.places[flight.from]
            if (from == null) { alpha = 0f; return@graphicsLayer }
            val to = board.target(flight) ?: from
            val p = progress.value
            translationX = lerp(from.center.x, to.center.x, p) - size.width / 2 - origin().x
            translationY = lerp(from.center.y, to.center.y, p) - size.height / 2 - origin().y
            scaleX = lerp(scale(flight.from, from), scale(flight.to, to), p)
            scaleY = scaleX
        },
    ) {
        repeat(flight.count) { i ->
            val k = i - flight.count / 2
            CardView(flight.card, width, Modifier.offset(x = width * 0.22f * k).graphicsLayer { rotationZ = k * 9f }, faceDown = i < flight.count - 1, spoken = false)
        }
    }
}
