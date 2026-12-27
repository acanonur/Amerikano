package com.amerikano.kut.game

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.height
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
 * One of the other players: who they are, how many cards they hold, whether they have opened, and what they did last
 * ("attı 9♣"). The last line answers the question people ask most at a card table: "what did they just play?"
 */
@Composable
fun PlayerPlate(player: PlayerState, active: Boolean, last: Move?, compact: Boolean, modifier: Modifier = Modifier) {
    val spoken = listOfNotNull(
        player.name, if (player.isAway) L("opp.away") else null, L("common.cards", player.hand.size), if (player.opened) L("opp.opened") else null, if (active) L("opp.playing") else null,
        last?.let { m -> L(verb(m.kind)) + (m.card?.let { " " + L10n.cardName(it) } ?: "") },
    ).joinToString(", ")
    val shape = RoundedCornerShape(M.radiusChip)
    val seat = Modifier.spot(Spot.Seat(player.id))
    Column(
        modifier.height(plateHeight(compact, LocalDensity.current.fontScale).dp).then(if (compact) seat else Modifier).clearAndSetSemantics { contentDescription = spoken }
            .background(Theme.feltDeep, shape).then(if (active) Modifier.border(4.dp, Theme.accent, shape) else Modifier).padding(horizontal = 8.dp, vertical = 4.dp),
        // The frame of the active player needs air inside.
        verticalArrangement = Arrangement.spacedBy(if (compact) 0.dp else 1.dp, Alignment.CenterVertically),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (!compact) Avatar(player, 28.dp, seat)
            FitText(player.name, Theme.label, Theme.onFelt, Modifier.weight(1f), TextAlign.Start, least = 0.7f)
            if (compact) CardCount(player.hand.size)
        }
        if (!compact) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            CardCount(player.hand.size)
            if (player.opened) {
                Glyph(Glyph.CHECK, 15.dp, Theme.onFelt)
                FitText(L("opp.opened"), Theme.small, Theme.onFelt, align = TextAlign.Start)
            }
        }
        Row(Modifier.height(chipHeight()), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            val card = last?.card
            val line = when {
                player.isAway -> L("opp.away")
                last != null -> L(verb(last.kind))
                active -> L("opp.playing")
                player.isBot -> L("common.computer")
                else -> ""
            }
            FitText(line, Theme.small, Theme.onFelt, Modifier.weight(1f, fill = false), TextAlign.Start, least = 0.7f)
            if (card != null && !player.isAway) CardChip(card)
        }
    }
}

/** A small card and a number. */
@Composable
private fun CardCount(count: Int) = Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp)) {
    val shape = RoundedCornerShape(2.5.dp)
    Box(Modifier.size(14.dp, 19.dp).background(Theme.cardBack, shape).border(1.5.dp, Color.White, shape))
    Txt("$count", Theme.label, Theme.onFelt, maxLines = 1)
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
