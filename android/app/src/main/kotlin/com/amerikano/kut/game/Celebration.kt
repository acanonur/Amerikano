package com.amerikano.kut.game

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.withTransform
import com.amerikano.core.Suit
import com.amerikano.kut.ui.LocalReduceMotion
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.suitPath
import kotlin.math.sin

private class Piece(i: Int) {
    // A fixed scatter (golden-ratio steps), so it looks random and is always the same.
    private val r = { k: Double -> ((i * 0.618034 * k) % 1.0).toFloat() }
    val x = r(1.0)
    val delay = r(1.7) * 1.6f
    val speed = 0.75f + r(2.3) * 0.6f
    val turn = r(3.1) * 360
    val size = 20 + r(4.7) * 18
    val suit = i % 4
}

private const val SECONDS = 4.2f

/** She won: card suits fall for a few seconds, behind the panel, so they never cover her points. Nothing at all when the phone asks for less movement. */
@Composable
fun Celebration() {
    if (LocalReduceMotion.current) return
    var t by remember { mutableFloatStateOf(0f) }
    val pieces = remember { List(48, ::Piece) }
    val suits = remember { Suit.entries.map { suitPath(it, Offset(-0.5f, -0.5f), 1f) } }
    LaunchedEffect(Unit) {
        val start = withFrameNanos { it }
        while (t < SECONDS) withFrameNanos { t = (it - start) / 1e9f }
    }
    if (t < SECONDS) Canvas(Modifier.fillMaxSize()) {
        val alpha = ((4.0f - t) * 1.5f).coerceIn(0f, 1f)
        val dp = density
        for (p in pieces) {
            val age = t - p.delay
            if (age <= 0) continue
            val side = p.size * dp
            withTransform({
                translate(p.x * size.width + sin(age * 2.2f + p.turn) * 18 * dp, -40 * dp + age * p.speed * size.height * 0.42f)
                rotate(p.turn + age * 90, Offset.Zero)
                scale(side, side, Offset.Zero)
            }) { drawPath(suits[p.suit], listOf(Theme.accent, Theme.primary, Theme.accent, Color.White)[p.suit], alpha) }
        }
    }
}
