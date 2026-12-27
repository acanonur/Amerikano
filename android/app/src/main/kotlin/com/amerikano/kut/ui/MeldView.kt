package com.amerikano.kut.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.amerikano.core.Meld
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n

private val PAD = 8.dp

/** What TalkBack says. */
fun spokenGroup(meld: Meld): String = L("a11y.meld", L10n.groupName(meld.kind, meld.cards.size), meld.cards.joinToString(", ") { L10n.cardName(it) })

/** The cards overlap by at most 42 %; where there is little room, by more. */
private fun step(cards: Int, width: Dp, maxWidth: Dp?): Dp {
    val ideal = width * 0.58f
    return if (maxWidth == null || cards < 2) ideal else minOf(ideal, maxOf(width * 0.28f, (maxWidth - PAD * 2 - width) / (cards - 1)))
}

/** The whole group with the space around its cards. */
fun meldWidth(cards: Int, width: Dp, maxWidth: Dp?): Dp = width + step(cards, width, maxWidth) * (cards - 1) + PAD * 2

/** A group on the table: dark green, and its name in words below. */
@Composable
fun MeldView(
    meld: Meld, width: Dp, modifier: Modifier = Modifier, highlighted: Boolean = false, showCaption: Boolean = true, maxWidth: Dp? = null,
    flying: Set<Int> = emptySet(),
) {
    val step = step(meld.cards.size, width, maxWidth)
    val spoken = spokenGroup(meld)
    val shape = RoundedCornerShape(16.dp)
    Box(modifier.clearAndSetSemantics { contentDescription = spoken; if (highlighted) stateDescription = L("a11y.meldHint") }) {
        Column(
            Modifier.background(Theme.feltDeep, shape).then(if (highlighted) Modifier.border(5.dp, Theme.accent, shape) else Modifier).padding(PAD),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Box(Modifier.size(width + step * (meld.cards.size - 1), cardHeight(width))) {
                meld.cards.forEachIndexed { i, card ->
                    CardView(card, width, Modifier.offset(x = step * i).alpha(if (card.id in flying) 0f else 1f), spoken = false)
                }
            }
            if (showCaption) Txt(L10n.groupName(meld.kind, meld.cards.size), Theme.label, Theme.onFelt, maxLines = 1)
        }
        if (highlighted) Box(
            Modifier.align(Alignment.TopEnd).offset(6.dp, (-6).dp).size(36.dp).background(Theme.accent, CircleShape).border(2.dp, Theme.onAccent, CircleShape),
            contentAlignment = Alignment.Center,
        ) { Glyph(Glyph.PLUS, 22.dp, Theme.onAccent) }
    }
}
