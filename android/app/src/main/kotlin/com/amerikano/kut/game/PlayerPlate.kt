package com.amerikano.kut.game

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.amerikano.core.Move
import com.amerikano.core.PlayerState
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.CardChip
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.Glyph
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.chipHeight

/** Two or three lines of text, whatever size the letters have on this phone. */
fun plateHeight(compact: Boolean, font: Float): Float = if (compact) 8 + 52 * font else 12 + 78 * font

/**
 * Do the names get a line of their own? When one of them does not fit beside the number of cards: with four others at the table on
 * a phone, and with a long name. It is decided for all plates together, so they look alike, and it stays the same during a game.
 */
@Composable
fun namesNeedALine(names: List<String>, plate: Dp): Boolean {
    val measurer = rememberTextMeasurer()
    return with(LocalDensity.current) {
        fun width(text: String) = measurer.measure(text, Theme.label, maxLines = 1).size.width.toDp()
        val beside = plate - PAD * 2 - 6.dp - (14.dp + 4.dp + width("13"))
        names.any { width(it) * 0.85f > beside }
    }
}

private val PAD = 8.dp

/**
 * One of the other players: who they are, how many cards they hold, whether they have opened, and what they did last
 * ("attı 9♣"). The last line answers the question people ask most at a card table: "what did they just play?"
 * `stacked`: the name has a line of its own (see `namesNeedALine`).
 */
@Composable
fun PlayerPlate(player: PlayerState, active: Boolean, last: Move?, compact: Boolean, stacked: Boolean, modifier: Modifier = Modifier) {
    val spoken = listOfNotNull(
        player.name, if (player.isAway) L("opp.away") else null, L("common.cards", player.hand.size), if (player.opened) L("opp.opened") else null, if (active) L("opp.playing") else null,
        last?.let { m -> L(verb(m.kind)) + (m.card?.let { " " + L10n.cardName(it) } ?: "") },
    ).joinToString(", ")
    val shape = RoundedCornerShape(M.radiusChip)
    val seat = Modifier.spot(Spot.Seat(player.id))
    val font = LocalDensity.current.fontScale
    Column(
        modifier.height(plateHeight(compact, font).dp).then(if (compact || stacked) seat else Modifier).clearAndSetSemantics { contentDescription = spoken }
            .background(Theme.feltDeep, shape).then(if (active) Modifier.border(4.dp, Theme.accent, shape) else Modifier).padding(horizontal = if (stacked) 6.dp else PAD, vertical = 4.dp),
        // The frame of the active player needs air inside.
        verticalArrangement = Arrangement.spacedBy(if (compact) 0.dp else 1.dp, Alignment.CenterVertically),
    ) {
        // As high as a line in any case: a long name in smaller letters does not lift what stands below it.
        Row(Modifier.heightIn(min = 25.dp * font), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (!compact && !stacked) Avatar(player, 28.dp, seat)
            FitText(player.name, Theme.label, Theme.onFelt, Modifier.weight(1f), TextAlign.Start, least = 0.6f)
            if (compact && !stacked) CardCount(player.hand.size)
        }
        if (!compact) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            CardCount(player.hand.size)
            if (player.opened) {
                Glyph(Glyph.CHECK, 15.dp, Theme.onFelt)
                FitText(L("opp.opened"), Theme.small, Theme.onFelt, align = TextAlign.Start)
            }
        }
        Row(Modifier.height(chipHeight()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            if (compact && stacked) CardCount(player.hand.size, tight = true)
            LastMove(player, active, last, tight = stacked, bare = compact && stacked)
        }
    }
}

/**
 * What they did last, as long as there is room for: "yerden aldı 9♣", "aldı 9♣", "aldı". A card that was thrown needs no word.
 * `bare`: then it has none on any plate, so that they look alike.
 */
@Composable
private fun LastMove(player: PlayerState, active: Boolean, last: Move?, tight: Boolean, bare: Boolean) {
    val card = last?.card?.takeUnless { player.isAway }
    @Composable fun wordAndCard(word: String) = Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        Txt(word, Theme.small, Theme.onFelt, maxLines = 1)
        if (card != null) CardChip(card, tight = tight)
    }
    if (bare && card != null && last.kind == Move.Kind.discard) ShrinkToFit { CardChip(card, tight = tight) }
    else if (last != null && !player.isAway) {
        val word = L(verb(last.kind) + ".short")
        FirstWideEnough({ wordAndCard(L(verb(last.kind))) }, { wordAndCard(word) }, {
            if (card != null && last.kind == Move.Kind.discard) ShrinkToFit { CardChip(card, tight = tight) } else FitText(word, Theme.small, Theme.onFelt, align = TextAlign.Start, least = 0.6f)
        })
    } else {
        val word = if (player.isAway) L("opp.away") else if (active) L("opp.playing") else if (player.isBot) L("common.computer") else ""
        FirstWideEnough({ wordAndCard(word) }, { if (player.isAway) FitText(word, Theme.small, Theme.onFelt, align = TextAlign.Start, least = 0.6f) })
    }
}

/** A small card and a number. `tight`: beside the card that was thrown, as large as the words there. */
@Composable
private fun CardCount(count: Int, tight: Boolean = false) = Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(if (tight) 3.dp else 4.dp)) {
    val shape = RoundedCornerShape(2.5.dp)
    Box(Modifier.size(14.dp, 19.dp).background(Theme.cardBack, shape).border(1.5.dp, Color.White, shape))
    Txt("$count", if (tight) Theme.small.copy(fontWeight = FontWeight.Bold) else Theme.label, Theme.onFelt, maxLines = 1)
}

/** A round badge with the first letter of a name; every seat has its own colour. */
@Composable
fun Avatar(player: PlayerState, size: Dp, modifier: Modifier = Modifier) = Initial(player.name, size, Theme.person(player.id), Color.White, modifier)

@Composable
fun Initial(name: String, size: Dp, fill: Color, ink: Color, modifier: Modifier = Modifier) = Box(
    modifier.size(size).background(fill, CircleShape).border(1.5.dp, Color.White, CircleShape).clearAndSetSemantics { }, contentAlignment = Alignment.Center,
) {
    val letter = if (name.isEmpty()) "?" else name.substring(0, name.offsetByCodePoints(0, 1)).uppercase(L10n.locale)
    Txt(letter, Theme.text(with(LocalDensity.current) { (size * 0.52f).toSp() }, FontWeight.Bold), ink, maxLines = 1)
}

fun verb(kind: Move.Kind): String = "move.${kind.name}"
