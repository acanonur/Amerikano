package com.amerikano.kut.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.wrapContentHeight
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.CacheDrawScope
import androidx.compose.ui.draw.DrawResult
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.clipPath
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.stateDescription
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextMeasurer
import androidx.compose.ui.text.drawText
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextGeometricTransform
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.max
import com.amerikano.core.Card
import com.amerikano.core.Suit
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import kotlin.math.abs

const val CARD_ASPECT = 1.4f
fun cardHeight(width: Dp): Dp = width * CARD_ASPECT

private val Card.sign: String
    get() = when (rank) { 1 -> "A"; 11 -> "J"; 12 -> "Q"; 13 -> "K"; else -> rank.toString() }

/**
 * A card: a big number and suit in the corner, one big suit, four colours. The whole face is one drawing, so a hand of
 * fourteen cards and the cards that fly over the table stay smooth. A card is never drawn faded.
 */
@Composable
fun CardView(
    card: Card, width: Dp, modifier: Modifier = Modifier, faceDown: Boolean = false, selected: Boolean = false, inTray: Boolean = false,
    isNew: Boolean = false, fourColor: Boolean = AppSettings.fourColorDeck, spoken: Boolean = true,
) {
    val hidden = faceDown || card.isHidden
    val measurer = rememberTextMeasurer(8)
    val ink = Theme.suitColor(card.suit, fourColor)
    val onTray = if (inTray && !hidden) L("hand.inTray") else null
    val name = if (hidden) L("a11y.faceDown") else L10n.cardName(card)
    Box(
        modifier.size(width, cardHeight(width))
            .then(if (spoken) Modifier.semantics { contentDescription = name; if (onTray != null) stateDescription = onTray } else Modifier.clearAndSetSemantics { })
            .softShadow(width * 0.10f, if (selected) 0.36f else 0.18f, if (selected) 14.dp else 8.dp, 3.dp)
            .drawWithCache { cardFace(card, hidden, ink, selected, onTray != null, measurer) },
    ) {
        if (isNew && !hidden) Badge(L("hand.newBadge"), width, Modifier.align(Alignment.BottomCenter).offset(y = -width * 0.10f))
    }
}

/** The only sign with two digits is drawn narrower, as on printed cards: otherwise the next card in the hand covers its 0. */
fun CacheDrawScope.measureNumber(card: Card, pixels: Float, measurer: TextMeasurer): TextLayoutResult {
    val ten = card.rank == 10
    val style = Theme.text(pixels.toSp(), if (ten) FontWeight.ExtraBold else FontWeight.Bold, 1.0.em)
    val narrow = style.copy(letterSpacing = (-0.12).em, textGeometricTransform = TextGeometricTransform(scaleX = 0.72f))
    return measurer.measure(card.sign, if (ten) narrow else style, softWrap = false, maxLines = 1)
}

private fun CacheDrawScope.cardFace(card: Card, hidden: Boolean, ink: Color, selected: Boolean, onTray: Boolean, measurer: TextMeasurer): DrawResult {
    val w = size.width
    val h = size.height
    val corner = CornerRadius(w * 0.10f)
    val outline = Path().apply { addRoundRect(RoundRect(0f, 0f, w, h, corner)) }
    val edge = (if (w >= 110.dp.toPx()) 2.5f else if (w < 40.dp.toPx()) 1f else 1.5f).dp.toPx()

    val parts = ArrayList<DrawScope.() -> Unit>()
    if (hidden) {
        val inset = w * 0.08f
        val inner = Path().apply { addRoundRect(RoundRect(inset, inset, w - inset, h - inset, CornerRadius(w * 0.06f))) }
        parts.add {
            clipPath(inner) {
                val gap = w / 4.4f
                var x = -h
                while (x < w + h) {
                    drawLine(Theme.cardLattice, Offset(x, 0f), Offset(x + h, h), maxOf(1.2.dp.toPx(), w * 0.018f))
                    drawLine(Theme.cardLattice, Offset(x + h, 0f), Offset(x, h), maxOf(1.2.dp.toPx(), w * 0.018f))
                    x += gap
                }
            }
            drawPath(inner, Theme.cardLattice, style = Stroke(maxOf(1.6.dp.toPx(), w * 0.025f)))
        }
    } else if (card.isJoker) {
        val word = measurer.measure("JOKER", Theme.text((w * 0.17f).toSp(), FontWeight.ExtraBold, 1.0.em), softWrap = false, maxLines = 1)
        val crown = crown(Offset(w * 0.24f, h * 0.44f), Size(w * 0.52f, w * 0.36f))
        parts.add {
            withSquare(w * 0.10f, w * 0.09f, w * 0.30f) { draw(Glyph.STAR, ink) }
            drawPath(crown, ink)
            drawText(word, ink, Offset((w - word.size.width) / 2, h * 0.88f - word.size.height))
        }
    } else {
        val rank = measureNumber(card, w * 0.40f, measurer)
        val suit = card.suit ?: Suit.SPADES
        val base = w * 0.38f                                        // the line the number stands on
        val small = suitPath(suit, Offset(w * 0.085f, base + w * 0.055f), w * 0.25f)
        val big = suitPath(suit, Offset(w * 0.42f, h - w * 0.14f - w * 0.48f), w * 0.48f)
        parts.add {
            drawText(rank, ink, Offset(w * if (card.rank == 10) 0.05f else 0.08f, base - rank.firstBaseline))
            drawPath(small, ink)
            drawPath(big, ink)
        }
    }
    return onDrawBehind {
        drawPath(outline, if (hidden) Theme.cardBack else Theme.cardFace)
        for (p in parts) p()
        if (onTray) {                                            // a gold band; its tick is at the left, where the next card does not cover it
            val top = h * 0.42f
            val high = w * 0.27f
            clipPath(outline) { drawRect(Theme.accent, Offset(0f, top), Size(w, high)) }
            withSquare(w * 0.08f, top + high * 0.12f, high * 0.76f) { draw(Glyph.CHECK, Theme.onAccent) }
        }
        drawInside(edge, Theme.cardEdge, corner)
        if (selected) drawInside(4.dp.toPx(), Theme.accent, corner)
    }
}

private fun DrawScope.drawInside(width: Float, color: Color, corner: CornerRadius) = drawRoundRect(
    color, Offset(width / 2, width / 2), Size(size.width - width, size.height - width), CornerRadius(corner.x - width / 2), Stroke(width))

private fun DrawScope.withSquare(x: Float, y: Float, side: Float, block: DrawScope.() -> Unit) {
    drawContext.canvas.save()
    drawContext.canvas.translate(x, y)
    val old = drawContext.size
    drawContext.size = Size(side, side)
    block()
    drawContext.size = old
    drawContext.canvas.restore()
}

private fun crown(at: Offset, s: Size) = Path().apply {
    moveTo(at.x, at.y + s.height)
    for ((x, y) in listOf(0f to .25f, .25f to .6f, .5f to 0f, .75f to .6f, 1f to .25f, 1f to 1f)) lineTo(at.x + x * s.width, at.y + y * s.height)
    close()
}

@Composable
private fun Badge(text: String, width: Dp, modifier: Modifier) {
    val shape = RoundedCornerShape(50)
    Txt(text, Theme.text(with(LocalDensity.current) { max(17.dp, width * 0.18f).toSp() }, FontWeight.ExtraBold), Theme.onAccent,
        modifier.clearAndSetSemantics { }.background(Theme.accent, shape).border(1.5.dp, Theme.cardEdge, shape).padding(horizontal = 8.dp, vertical = 1.dp), maxLines = 1)
}

/** An empty place with a dashed line: here a card can come, or one is missing. */
@Composable
fun CardSlot(width: Dp, modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit = { Glyph(Glyph.PLUS, width * 0.34f, Theme.onFelt) }) {
    Box(
        modifier.size(width, cardHeight(width)).drawWithCache {
            val stroke = Stroke(3.dp.toPx(), pathEffect = PathEffect.dashPathEffect(floatArrayOf(9.dp.toPx(), 6.dp.toPx())))
            val half = 1.5.dp.toPx()
            onDrawBehind {
                drawRoundRect(Theme.onFelt, Offset(half, half), Size(size.width - 2 * half, size.height - 2 * half), CornerRadius(width.toPx() * 0.10f), stroke)
            }
        },
        contentAlignment = Alignment.Center, content = content,
    )
}

/** One line of small text, as high as the font needs it, at the letter size of this phone. */
@Composable
fun chipHeight(): Dp = 24.dp * LocalDensity.current.fontScale

/** A card as a small white label in its suit colour, for use next to text. */
@Composable
fun CardChip(card: Card, modifier: Modifier = Modifier) {
    val color = Theme.suitColor(card.suit, AppSettings.fourColorDeck)
    val name = L10n.cardName(card)
    Row(
        modifier.clearAndSetSemantics { contentDescription = name }.height(chipHeight() - 2.dp).background(Color.White, RoundedCornerShape(5.dp)).padding(horizontal = 5.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        val suit = card.suit
        val grown = LocalDensity.current.fontScale
        if (suit == null) Glyph(Glyph.STAR, 15.dp * grown, color)
        else {
            // The line of this font is a little higher than the card; the letters are not.
            Txt(card.sign, Theme.small.copy(fontWeight = FontWeight.Bold), color, Modifier.wrapContentHeight(unbounded = true), maxLines = 1)
            SuitIcon(suit, 13.dp * grown, color)
        }
    }
}

/** Five cards held like a hand. Decoration only. */
@Composable
fun CardFan(cardWidth: Dp, modifier: Modifier = Modifier) {
    val cards = listOf(Card(80_001, Suit.SPADES, 1), Card(80_002, Suit.HEARTS, 13), Card(80_003, null, 0), Card(80_004, Suit.DIAMONDS, 12), Card(80_005, Suit.CLUBS, 11))
    // The lower corners of the turned outer cards reach a third of a card below the one in the middle.
    Box(modifier.fillMaxWidth().height(cardHeight(cardWidth) + cardWidth * 0.36f), contentAlignment = Alignment.TopCenter) {
        cards.forEachIndexed { i, card ->
            val k = i - 2
            CardView(card, cardWidth, Modifier.offset(x = cardWidth * 0.42f * k, y = cardWidth * 0.07f * abs(k)).graphicsLayer {
                rotationZ = k * 11f
                transformOrigin = TransformOrigin(0.5f, 1f)
            }, spoken = false)
        }
    }
}
