package com.amerikano.kut.game

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.key
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.amerikano.core.Card
import com.amerikano.core.GroupKind
import com.amerikano.core.Meld
import com.amerikano.core.Suit
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.text.L
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.Glyph
import com.amerikano.kut.ui.SuitIcon
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt

/**
 * All groups on the table in short, for the moments in which there is no room for whole cards: on a phone that is while the
 * others play and while she draws. "7 ♠♥♦" is a set, "3 4 5 ♠" a run. The letters are as large as the room allows.
 */
@Composable
fun MiniGroups(melds: List<Meld>, targets: Set<Int>, flying: Set<Int>, modifier: Modifier = Modifier) =
    BoxWithConstraints(modifier.clearAndSetSemantics { }, contentAlignment = Alignment.CenterStart) {
        val shown = MiniLayout.arrange(melds, targets, maxWidth.value, maxHeight.value)
        val k = shown.scale
        Column(verticalArrangement = Arrangement.spacedBy(MiniLayout.GAP.dp)) {
            shown.rows.forEachIndexed { i, row ->
                Row(horizontalArrangement = Arrangement.spacedBy(MiniLayout.GAP.dp)) {
                    for (m in row) key(m.id) { MiniGroup(m, k, m.id in targets, flying) }
                    if (shown.more > 0 && i == shown.rows.lastIndex) Box(Modifier.size((MiniLayout.MORE * k).dp, (MiniLayout.LINE * k).dp), contentAlignment = Alignment.CenterStart) {
                        FitText(L("table.more", shown.more), letters(k, FontWeight.SemiBold), Theme.onFelt, Modifier.wrapContentHeight(unbounded = true), align = TextAlign.Start)
                    }
                }
            }
        }
    }

/** Not larger for people who have chosen large letters: they are as large as they can be anyway. */
@Composable
private fun letters(scale: Float, weight: FontWeight) = Theme.text(with(LocalDensity.current) { (17 * scale).dp.toSp() }, weight)

@Composable
private fun MiniGroup(meld: Meld, k: Float, marked: Boolean, flying: Set<Int>) {
    val coming = meld.cards.all { it.id in flying }
    Row(
        Modifier.spot(Spot.Group(meld.id)).height((MiniLayout.LINE * k).dp).clip(RoundedCornerShape(6.dp)).background(if (coming) Theme.feltEdge else Color.White),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (marked) Box(Modifier.width((MiniLayout.PLUS * k).dp).fillMaxHeight().background(Theme.accent), contentAlignment = Alignment.Center) { Glyph(Glyph.PLUS, (14 * k).dp, Theme.onAccent) }
        Row(Modifier.padding(horizontal = (MiniLayout.SIDE * k).dp), verticalAlignment = Alignment.CenterVertically) {
            for (sign in MiniLayout.signs(meld)) Box(Modifier.width((sign.width * k).dp).alpha(if (coming || sign.card in flying) 0f else 1f), contentAlignment = Alignment.Center) {
                val suit = sign.suit
                val color = if (suit == null) Theme.ink else Theme.suitColor(suit, AppSettings.fourColorDeck)
                when (sign.text) {
                    MiniLayout.STAR -> Glyph(Glyph.STAR, (15 * k).dp, Theme.jokerInk)
                    suit?.symbol -> SuitIcon(suit, (13 * k).dp, color)
                    // The empty space above and below the letters may stick out: a line of this font is a little higher than the strip.
                    else -> Txt(sign.text, letters(k, FontWeight.Bold), color, Modifier.wrapContentHeight(unbounded = true), maxLines = 1)
                }
            }
        }
    }
}

/** What the short groups say and where they stand, in dp. The iPhone app has the same (MiniGroups.swift). */
internal object MiniLayout {
    const val STAR = "★"
    const val LINE = 22f
    const val GAP = 4f
    const val SIDE = 3f
    const val PLUS = 18f
    const val MORE = 104f
    private val scales = listOf(1.75f, 1.5f, 1.25f, 1f)

    /** `card`: the card a sign stands for, which may still be on its way. Null: it stands for the whole group. */
    class Sign(val text: String, val suit: Suit?, val card: Int?, val width: Float)

    /** The last row also has the note about the groups there is no room for (`more`). */
    class Shown(val rows: List<List<Meld>>, val scale: Float, val more: Int)

    /** A set names its number once, a run its suit. A long run only says where it begins and where it ends. */
    fun signs(m: Meld): List<Sign> {
        fun number(rank: Int, suit: Suit?, card: Int?) = Sign(Card(-1, suit, rank).rankLabel, suit, card, if (rank == 10) 24f else 16f)
        fun symbol(suit: Suit?, card: Int?) = Sign(suit?.symbol ?: STAR, suit, card, if (suit == null) 16f else 14f)

        val first = m.cards.indexOfFirst { !it.isJoker }
        val last = m.cards.indexOfLast { !it.isJoker }
        if (m.kind != GroupKind.run || first < 0) return listOf(number(m.rank, null, null)) + m.cards.map { symbol(it.suit, it.id) }
        val suit = m.cards[first].suit
        val all = m.cards.map { if (it.isJoker) symbol(null, it.id) else number(it.rank, suit, it.id) }
        val dots = Sign("…", suit, null, 14f)
        return (if (last - first > 3) all.take(first + 1) + dots + all.drop(last) else all) + symbol(suit, null)
    }

    fun width(m: Meld, marked: Boolean): Float = 2 * SIDE + (if (marked) PLUS else 0f) + signs(m).map { it.width }.sum()

    /** The largest letters with which all groups fit. If they never do, some are only counted, but none that takes her card. */
    fun arrange(melds: List<Meld>, targets: Set<Int>, width: Float, height: Float): Shown {
        fun place(groups: List<Meld>): Shown {
            /** The first `count` groups, and the note if these are not all. Null: there is no room for that. */
            fun rows(count: Int, scale: Float): List<List<Meld>>? {
                val out = mutableListOf(mutableListOf<Meld>())
                var x = 0f
                for (i in 0 until minOf(count + 1, groups.size)) {
                    val w = scale * if (i < count) width(groups[i], groups[i].id in targets) else MORE
                    if (x > 0 && x + w > width - 2) { out += mutableListOf<Meld>(); x = 0f }
                    if (w > width - 2) return null
                    if (i < count) out.last() += groups[i]
                    x += w + GAP
                }
                return out.takeIf { it.size * (LINE * scale + GAP) - GAP <= height }
            }
            for (scale in scales) rows(groups.size, scale)?.let { return Shown(it, scale, 0) }
            val count = groups.indices.lastOrNull { rows(it, 1f) != null } ?: 0
            return Shown(rows(count, 1f) ?: listOf(emptyList()), 1f, groups.size - count)
        }
        val shown = place(melds)
        if (melds.takeLast(shown.more).none { it.id in targets }) return shown
        return place(melds.filter { it.id in targets } + melds.filter { it.id !in targets })
    }
}
