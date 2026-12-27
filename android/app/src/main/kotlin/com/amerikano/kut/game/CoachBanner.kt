package com.amerikano.kut.game

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.amerikano.kut.session.Tone
import com.amerikano.kut.text.L
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.Glyph
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.tappable

/** What the banner says, and what a tap on it does. */
data class Coach(val text: String, val tone: Tone = Tone.INFO, /** A second line when a tap does something that is not obvious. */ val hint: String? = null, val action: (() -> Unit)? = null)

/** The most important element on the table: says in words what to do next. Always the same size, so nothing jumps. */
@Composable
fun CoachBanner(coach: Coach, myTurn: Boolean, /** 0 = draw, 1 = open or add, 2 = throw; null = not her turn. */ step: Int?, modifier: Modifier = Modifier) {
    val filled = myTurn || coach.tone == Tone.READY
    val ink = if (filled) Theme.onAccent else Theme.ink
    val shape = RoundedCornerShape(M.radiusPanel)
    val action = coach.action
    val spoken = listOfNotNull(coach.text, coach.hint).joinToString(" ")
    Column(
        modifier.fillMaxWidth().heightIn(min = M.coachBanner).clip(shape).background(if (filled) Theme.accent else Theme.surface)
            .then(if (coach.tone == Tone.WARNING) Modifier.border(4.dp, Theme.warning, shape) else Modifier)
            .then(if (action != null) Modifier.tappable(onClick = action) else Modifier)
            .clearAndSetSemantics {
                contentDescription = spoken
                liveRegion = LiveRegionMode.Polite
                if (action != null) onClick { action(); true }
            }
            .padding(horizontal = M.m, vertical = 8.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterVertically),
    ) {
        Row(Modifier.weight(1f, fill = false), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            if (myTurn) Glyph(Glyph.STAR, 24.dp, ink)
            FitText(coach.text, Theme.headline, ink, Modifier.weight(1f), TextAlign.Start, maxLines = 2, least = 0.7f)
            if (action != null) Glyph(Glyph.RIGHT, 26.dp, ink)
        }
        if (step != null) Steps(step, ink)
        else if (coach.hint != null) FitText(coach.hint, Theme.label, if (filled) ink else Theme.primary, align = TextAlign.Start, least = 0.8f)
    }
}

/** Draw, open, throw: where she is in her turn. */
@Composable
private fun Steps(current: Int, ink: Color) = Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
    listOf("game.step.draw", "game.step.meld", "game.step.discard").forEachIndexed { i, key ->
        val now = i == current
        val shape = RoundedCornerShape(50)
        Row(
            (if (now) Modifier.background(Theme.ink, shape) else Modifier.border(1.5.dp, ink, shape)).padding(horizontal = 10.dp, vertical = 2.dp),
            verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            if (i < current) Glyph(Glyph.CHECK, 16.dp, ink)
            FitText(L(key), Theme.label, if (now) Theme.onPrimary else ink, least = 0.8f)
        }
        if (i < 2) Glyph(Glyph.RIGHT, 14.dp, ink)
    }
}
