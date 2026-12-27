package com.amerikano.kut.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Matrix
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.StrokeJoin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.unit.Dp
import com.amerikano.core.Suit
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.sin

/** The few signs the app needs, drawn by hand so they look the same on every phone. All in a square of 24. */
enum class Glyph { LEFT, RIGHT, UP, DOWN, CHECK, CLOSE, MORE, SHARE, COPY, FLAG, TROPHY, STAR, UNDO, TABLE, PLAY, CLOCK, PERSON, COMPUTER, HAND }

@Composable
fun Glyph(glyph: Glyph, size: Dp, color: Color, modifier: Modifier = Modifier) = Canvas(modifier.size(size)) { draw(glyph, color) }

fun DrawScope.draw(glyph: Glyph, color: Color) {
    val k = size.minDimension / 24f
    fun p(x: Float, y: Float) = Offset(x * k, y * k)
    val stroke = Stroke(2.6f * k, cap = StrokeCap.Round, join = StrokeJoin.Round)
    fun line(vararg points: Float) {
        val path = Path().apply { moveTo(points[0] * k, points[1] * k); for (i in 2 until points.size step 2) lineTo(points[i] * k, points[i + 1] * k) }
        drawPath(path, color, style = stroke)
    }
    fun box(l: Float, t: Float, r: Float, b: Float, radius: Float = 2f) =
        drawRoundRect(color, p(l, t), Size((r - l) * k, (b - t) * k), CornerRadius(radius * k), stroke)
    when (glyph) {
        Glyph.LEFT -> line(15f, 4f, 7f, 12f, 15f, 20f)
        Glyph.RIGHT -> line(9f, 4f, 17f, 12f, 9f, 20f)
        Glyph.UP -> line(4f, 15f, 12f, 7f, 20f, 15f)
        Glyph.DOWN -> line(4f, 9f, 12f, 17f, 20f, 9f)
        Glyph.CHECK -> line(4f, 12.5f, 9.5f, 18f, 20f, 6f)
        Glyph.CLOSE -> { line(5f, 5f, 19f, 19f); line(19f, 5f, 5f, 19f) }
        Glyph.MORE -> for (x in listOf(5f, 12f, 19f)) drawCircle(color, 2.3f * k, p(x, 12f))
        Glyph.SHARE -> { line(12f, 15f, 12f, 3f); line(7.5f, 7f, 12f, 2.8f, 16.5f, 7f); line(6f, 11f, 4.5f, 11f, 4.5f, 21f, 19.5f, 21f, 19.5f, 11f, 18f, 11f) }
        Glyph.COPY -> { box(3f, 7f, 16f, 21f); line(8f, 3f, 21f, 3f, 21f, 17f) }
        Glyph.FLAG -> { line(5f, 21f, 5f, 3f, 18f, 3f, 15f, 8f, 18f, 13f, 5f, 13f) }
        Glyph.UNDO -> { line(8f, 4f, 3.5f, 8.5f, 8f, 13f); drawPath(Path().apply { moveTo(4f * k, 8.5f * k); lineTo(14f * k, 8.5f * k); cubicTo(22f * k, 8.5f * k, 22f * k, 19.5f * k, 14f * k, 19.5f * k); lineTo(8f * k, 19.5f * k) }, color, style = stroke) }
        Glyph.TABLE -> { box(3f, 5f, 21f, 19f, 3f); line(3f, 12f, 21f, 12f) }
        Glyph.PLAY -> drawPath(Path().apply { moveTo(7f * k, 4f * k); lineTo(20f * k, 12f * k); lineTo(7f * k, 20f * k); close() }, color)
        Glyph.CLOCK -> { drawCircle(color, 9f * k, p(12f, 12f), style = stroke); line(12f, 7f, 12f, 12f, 15.5f, 14.5f) }
        Glyph.PERSON -> { drawCircle(color, 4.2f * k, p(12f, 7.5f)); drawArc(color, 180f, 180f, true, p(4f, 13.5f), Size(16f * k, 15f * k)) }
        Glyph.COMPUTER -> { box(3f, 4f, 21f, 16f); line(8f, 20.5f, 16f, 20.5f) }
        Glyph.HAND -> { line(12f, 3f, 12f, 21f); line(3f, 12f, 21f, 12f) }
        Glyph.STAR -> drawPath(star(p(12f, 12.6f), 11.4f * k, 4.9f * k), color)
        Glyph.TROPHY -> {
            drawPath(Path().apply {
                moveTo(6.5f * k, 3f * k); lineTo(17.5f * k, 3f * k); lineTo(17.5f * k, 9f * k)
                cubicTo(17.5f * k, 16f * k, 6.5f * k, 16f * k, 6.5f * k, 9f * k); close()
            }, color)
            drawArc(color, 90f, 180f, false, p(2.6f, 4.4f), Size(7f * k, 6.4f * k), style = Stroke(1.9f * k))
            drawArc(color, 270f, 180f, false, p(14.4f, 4.4f), Size(7f * k, 6.4f * k), style = Stroke(1.9f * k))
            line(12f, 14f, 12f, 18f); line(8f, 20.4f, 16f, 20.4f)
        }
    }
}

private fun star(center: Offset, outer: Float, inner: Float) = Path().apply {
    for (i in 0 until 10) {
        val r = if (i % 2 == 0) outer else inner
        val a = -PI / 2 + i * PI / 5
        val x = center.x + (r * cos(a)).toFloat()
        val y = center.y + (r * sin(a)).toFloat()
        if (i == 0) moveTo(x, y) else lineTo(x, y)
    }
    close()
}

// MARK: Suits
// Many Android fonts have no card suits and show coloured emoji instead, so the four signs are drawn.

private val suitPaths: Map<Suit, Path> = mapOf(
    Suit.HEARTS to Path().apply {
        moveTo(.5f, .96f)
        cubicTo(.40f, .84f, .03f, .62f, .03f, .32f); cubicTo(.03f, .15f, .15f, .05f, .28f, .05f)
        cubicTo(.39f, .05f, .47f, .12f, .5f, .22f); cubicTo(.53f, .12f, .61f, .05f, .72f, .05f)
        cubicTo(.85f, .05f, .97f, .15f, .97f, .32f); cubicTo(.97f, .62f, .60f, .84f, .5f, .96f); close()
    },
    Suit.DIAMONDS to Path().apply {
        moveTo(.5f, .02f)
        quadraticTo(.66f, .30f, .88f, .5f); quadraticTo(.66f, .70f, .5f, .98f)
        quadraticTo(.34f, .70f, .12f, .5f); quadraticTo(.34f, .30f, .5f, .02f); close()
    },
    Suit.SPADES to Path().apply {
        moveTo(.5f, .02f)
        cubicTo(.60f, .16f, .97f, .38f, .97f, .62f); cubicTo(.97f, .77f, .86f, .85f, .74f, .85f)
        cubicTo(.65f, .85f, .58f, .81f, .54f, .74f); cubicTo(.55f, .84f, .59f, .92f, .67f, .98f)
        lineTo(.33f, .98f); cubicTo(.41f, .92f, .45f, .84f, .46f, .74f)
        cubicTo(.42f, .81f, .35f, .85f, .26f, .85f); cubicTo(.14f, .85f, .03f, .77f, .03f, .62f)
        cubicTo(.03f, .38f, .40f, .16f, .5f, .02f); close()
    },
    Suit.CLUBS to Path().apply {
        fun circle(x: Float, y: Float, r: Float) = addOval(Rect(x - r, y - r, x + r, y + r))
        circle(.5f, .25f, .225f); circle(.245f, .59f, .225f); circle(.755f, .59f, .225f)
        moveTo(.40f, .38f); lineTo(.60f, .38f); lineTo(.68f, .58f); lineTo(.54f, .62f)
        cubicTo(.55f, .80f, .59f, .91f, .67f, .98f); lineTo(.33f, .98f); cubicTo(.41f, .91f, .45f, .80f, .46f, .62f); lineTo(.32f, .58f); close()
    },
)

/** The outline of a suit in a square of `side` pixels whose top left corner is `at`. Keep it instead of making it for every frame. */
fun suitPath(suit: Suit, at: Offset, side: Float): Path = Path().apply {
    addPath(suitPaths.getValue(suit))
    transform(Matrix().apply { translate(at.x, at.y); scale(side, side) })
}

@Composable
fun SuitIcon(suit: Suit, size: Dp, color: Color, modifier: Modifier = Modifier) = Spacer(modifier.size(size).drawWithCache {
    val path = suitPath(suit, Offset.Zero, this.size.minDimension)
    onDrawBehind { drawPath(path, color) }
})
