package com.amerikano.kut.game

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.inset
import androidx.compose.ui.layout.layout
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.coerceAtLeast
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.offset
import androidx.compose.ui.zIndex
import com.amerikano.core.Card
import com.amerikano.core.GroupKind
import com.amerikano.core.Meld
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.text.L
import com.amerikano.kut.ui.CARD_ASPECT
import com.amerikano.kut.ui.Glyph
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.draw
import com.amerikano.kut.ui.fingerHeight
import com.amerikano.kut.ui.measureNumber
import com.amerikano.kut.ui.meldWidth
import com.amerikano.kut.ui.spokenGroup
import com.amerikano.kut.ui.suitPath
import com.amerikano.kut.ui.tappable

/**
 * All groups on the table as small cards with large numbers, once there is no room for whole cards. A group that takes the card
 * she has picked is a button; a tap anywhere else is for what lies below.
 */
@Composable
fun SmallCards(shown: SmallLayout.Shown, targets: Set<Int>, flying: Set<Int>, modifier: Modifier = Modifier, onTap: (Meld) -> Unit) = Column(modifier) {
    for (row in shown.rows) Row(Modifier.zIndex(if (row.any { it.id in targets }) 1f else 0f)) {
        for (m in row) key(m.id) {
            val marked = m.id in targets
            val spoken = spokenGroup(m)
            // The space between two groups belongs to them as well. On a small phone that is too low for a finger.
            val more = if (marked) ((fingerHeight() - (SmallLayout.HEIGHT * shown.scale + SmallLayout.GAP).dp) / 2).coerceAtLeast(0.dp) else 0.dp
            Box(
                // The plus of a marked group lies over the group beside it.
                Modifier.zIndex(if (marked) 1f else 0f).then(if (marked) Modifier.reachesOut(more).tappable { onTap(m) } else Modifier)
                    .clearAndSetSemantics { contentDescription = spoken; if (marked) stateDescription = L("a11y.meldHint") }
                    .padding(vertical = more).padding((SmallLayout.GAP / 2).dp),
            ) { SmallGroup(m, shown.scale, m.id in shown.whole, marked, flying) }
        }
    }
}

/** What follows is higher by twice as much as the row of groups knows, so a tap a little above or below it counts and nothing moves. */
private fun Modifier.reachesOut(by: Dp) = layout { content, limits ->
    val out = by.roundToPx()
    val placed = content.measure(limits.offset(vertical = 2 * out))
    layout(placed.width, placed.height - 2 * out) { placed.place(0, -out) }
}

@Composable
private fun SmallGroup(m: Meld, k: Float, whole: Boolean, marked: Boolean, flying: Set<Int>) {
    val measurer = rememberTextMeasurer(16)
    val fourColor = AppSettings.fourColorDeck
    Box(
        Modifier.spot(Spot.Group(m.id)).size((SmallLayout.width(m, whole) * k).dp, (SmallLayout.HEIGHT * k).dp).drawWithCache {
            val cards = m.cards.zip(SmallLayout.places(m, whole)).filter { it.first.id !in flying }
                .map { (card, place) -> smallCard(card, place, k.dp.toPx(), Theme.suitColor(card.suit, fourColor), measurer) }
            onDrawBehind {
                for (card in cards) card()
                if (marked) {
                    val out = 1.5.dp.toPx()                        // the frame lies around the cards and hides nothing of them
                    drawRoundRect(Theme.accent, Offset(-out, -out), Size(size.width + 2 * out, size.height + 2 * out), CornerRadius(4 * k.dp.toPx() + out), Stroke(5.dp.toPx()))
                }
            }
        },
    ) {
        if (marked) Box(
            Modifier.align(Alignment.TopEnd).offset(12.dp, (-12).dp).size(30.dp).background(Theme.accent, CircleShape).border(2.dp, Theme.onAccent, CircleShape),
            contentAlignment = Alignment.Center,
        ) { Glyph(Glyph.PLUS, 18.dp, Theme.onAccent) }
    }
}

/** The number over the suit; a joker only has its star. `u`: one unit of `SmallLayout` in pixels. */
private fun CacheDrawScope.smallCard(card: Card, place: SmallLayout.Place, u: Float, ink: Color, measurer: TextMeasurer): DrawScope.() -> Unit {
    val x = place.x * u
    val edge = 1.dp.toPx()
    val suit = card.suit
    val number = if (place.readable && suit != null) measureNumber(card, 17 * u, measurer) else null
    val sign = if (place.readable && suit != null) suitPath(suit, Offset(x + 4 * u, 23 * u), 12 * u) else null
    return {
        drawRoundRect(Theme.cardFace, Offset(x, 0f), Size(SmallLayout.CARD * u, size.height), CornerRadius(4 * u))
        drawRoundRect(Theme.cardEdge, Offset(x + edge / 2, edge / 2), Size(SmallLayout.CARD * u - edge, size.height - edge), CornerRadius(4 * u - edge / 2), Stroke(edge))
        if (number != null) drawText(number, ink, Offset(x + 10 * u - number.size.width / 2f, 17 * u - number.firstBaseline))
        if (sign != null) drawPath(sign, ink)
        if (place.readable && suit == null) inset(x + 2.5f * u, 4 * u, size.width - x - 17.5f * u, size.height - 19 * u) { draw(Glyph.STAR, ink) }
    }
}

/** Where the groups lie on the table, in dp. The iPhone app has the same (SmallCards.swift). */
object SmallLayout {
    const val CARD = 28f
    const val HEIGHT = 39f
    const val STEP = 21f
    const val EDGE = 6f
    const val GAP = 10f

    /** From numbers as large as on the cards in her hand down to the smallest that are easy to read. */
    private val scales = listOf(2f, 1.75f, 1.5f, 1.25f)

    /** `whole`: the long runs that show all their cards. */
    class Shown(val rows: List<List<Meld>>, val scale: Float, val whole: Set<Int>)
    class Place(val x: Float, val readable: Boolean)

    /**
     * Where the cards of a group lie. In a long run the ones in the middle only show their edge, unless there is room for the
     * `whole` run. Its ends, where cards can be added, and its jokers stay readable.
     */
    fun places(m: Meld, whole: Boolean = false): List<Place> {
        val first = m.cards.indexOfFirst { !it.isJoker }
        val last = m.cards.indexOfLast { !it.isJoker }
        val long = !whole && m.kind == GroupKind.run && last - first > 3
        var x = 0f
        return m.cards.mapIndexed { i, card ->
            val readable = !long || i <= first || i >= last || card.isJoker
            Place(x, readable).also { x += if (readable) STEP else EDGE }
        }
    }

    fun width(m: Meld, whole: Boolean = false): Float = places(m, whole).last().x + CARD

    /**
     * The largest cards with which all groups are in sight, and then as many long runs with all their cards as there is room for.
     * Null: the cards would be too small to read.
     */
    fun arrange(melds: List<Meld>, width: Float, height: Float): Shown? = scales.firstNotNullOfOrNull { scale ->
        fun fill(whole: Set<Int>): Shown? {
            val rows = rows(melds.map { width(it, it.id in whole) * scale }, width, GAP) ?: return null
            return if (rows.size * (HEIGHT * scale + GAP) - GAP <= height) Shown(rows.map { row -> row.map { melds[it] } }, scale, whole) else null
        }
        melds.filter { width(it, whole = true) > width(it) }.fold(fill(emptySet())) { shown, m -> shown?.let { fill(it.whole + m.id) ?: it } }
    }

    /** Fills one row after the other. Null: something is wider than a row. */
    private fun rows(widths: List<Float>, width: Float, gap: Float): List<List<Int>>? {
        val out = mutableListOf(mutableListOf<Int>())
        var x = 0f
        for ((i, w) in widths.withIndex()) {
            if (w > width) return null
            if (x > 0 && x + w > width) { out += mutableListOf<Int>(); x = 0f }
            out.last() += i
            x += w + gap
        }
        return out
    }

    /**
     * How high all groups are with whole cards: for every player a line with the name and the groups in rows, each with its name in a
     * line below. `line`: the height of such a line; `card`: how wide the cards are. Infinite: one group is wider than the table.
     */
    fun wholeHeight(owners: List<List<Meld>>, card: Float, width: Float, line: Float): Float {
        val inner = width - 16
        val group = card * CARD_ASPECT + 20 + line
        val players = owners.map { melds ->
            val rows = rows(melds.map { meldWidth(it.cards.size, card.dp, inner.dp).value }, inner, 8f) ?: return Float.POSITIVE_INFINITY
            line + rows.size * (8 + group)
        }
        return 16 + players.sum() + 8 * (players.size - 1)
    }
}
