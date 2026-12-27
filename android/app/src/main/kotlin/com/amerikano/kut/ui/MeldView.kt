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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.amerikano.core.Meld
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n

/** A group on the table: dark green, cards that overlap by at most 42 %, and its name in words below. */
@Composable
fun MeldView(
    meld: Meld, width: Dp, modifier: Modifier = Modifier, highlighted: Boolean = false, showCaption: Boolean = true, maxWidth: Dp? = null,
    flying: Set<Int> = emptySet(),
) {
    val pad = 8.dp
    val gaps = meld.cards.size - 1
    val ideal = width * 0.58f
    val step = if (maxWidth == null || gaps < 1) ideal else minOf(ideal, maxOf(width * 0.36f, (maxWidth - pad * 2 - width) / gaps))
    val caption = L10n.groupName(meld.kind, meld.cards.size)
    val spoken = L("a11y.meld", caption, meld.cards.joinToString(", ") { L10n.cardName(it) })
    val shape = RoundedCornerShape(16.dp)
    Box(modifier.clearAndSetSemantics { contentDescription = spoken }) {
        Column(
            Modifier.background(Theme.feltDeep, shape).then(if (highlighted) Modifier.border(4.dp, Theme.accent, shape) else Modifier).padding(pad),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Box(Modifier.size(width + step * gaps, cardHeight(width))) {
                meld.cards.forEachIndexed { i, card ->
                    CardView(card, width, Modifier.offset(x = step * i).alpha(if (card.id in flying) 0f else 1f), spoken = false)
                }
            }
            if (showCaption) Txt(caption, Theme.label, Theme.onFelt, maxLines = 1)
        }
        if (highlighted) Box(
            Modifier.align(Alignment.TopEnd).offset(6.dp, (-6).dp).size(36.dp).background(Theme.accent, CircleShape).border(2.dp, Color.White, CircleShape),
            contentAlignment = Alignment.Center,
        ) { Glyph(Glyph.HAND, 22.dp, Theme.onAccent) }
    }
}
