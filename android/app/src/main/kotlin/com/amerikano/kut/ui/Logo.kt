package com.amerikano.kut.ui

import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.drawscope.rotate
import androidx.compose.ui.graphics.drawscope.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.layout.layout
import androidx.compose.ui.unit.Dp
import kotlin.math.roundToInt

private val burgundy = Color(0xFF8E2436)
private val cream = Color(0xFFFFF6E7)
private val petal = Color(0xFFB31E32)
private val stem = Color(0xFF2E6B4B)

/** Without the empty space above and below the drawing, so that a page has more room for its words. */
fun Modifier.tightLogo() = layout { logo, constraints ->
    val whole = logo.measure(constraints)
    layout(whole.width, (whole.height * 0.58f).roundToInt()) { whole.place(0, -(whole.height * 0.24f).roundToInt()) }
}

/** Three cards and a tulip, on a grid of 1024 (docs/DESIGN.md §2.2; the same drawing as App/Views/LogoView.swift). */
@Composable
fun Logo(size: Dp, modifier: Modifier = Modifier) = Spacer(modifier.size(size).drawWithCache {
    val card = Path().apply { addRoundRect(RoundRect(Rect(352f, 300f, 672f, 760f), CornerRadius(40f))) }
    val tulip = Path().apply {
        moveTo(512f, 628f)
        cubicTo(444f, 600f, 410f, 510f, 424f, 428f); quadraticTo(420f, 402f, 436f, 376f); quadraticTo(456f, 428f, 474f, 450f)
        quadraticTo(486f, 380f, 512f, 352f); quadraticTo(538f, 380f, 550f, 450f); quadraticTo(568f, 428f, 588f, 376f)
        quadraticTo(604f, 402f, 600f, 428f); cubicTo(614f, 510f, 580f, 600f, 512f, 628f); close()
    }
    fun leaf(mirror: Boolean) = Path().apply {
        fun x(v: Float) = if (mirror) 1024f - v else v
        moveTo(x(508f), 698f); quadraticTo(x(428f), 660f, x(508f), 654f); quadraticTo(x(470f), 674f, x(508f), 698f); close()
    }
    val leaves = listOf(leaf(false), leaf(true))
    fun DrawScope.face(fill: Color, line: Color) {
        drawPath(card, fill)
        clipPath(card) { drawPath(card, line, style = Stroke(24f)) }
    }
    onDrawBehind {
        scale(this.size.width / 1024f, pivot = Offset.Zero) {
            val pivot = Offset(512f, 820f)
            rotate(-20f, pivot) { face(burgundy, cream) }
            rotate(20f, pivot) { face(burgundy, cream) }
            face(cream, burgundy)
            drawLine(stem, Offset(512f, 628f), Offset(512f, 700f), 16f, StrokeCap.Round)
            for (l in leaves) drawPath(l, stem)
            drawPath(tulip, petal)
        }
    }
})
