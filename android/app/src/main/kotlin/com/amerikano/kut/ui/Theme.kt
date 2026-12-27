package com.amerikano.kut.ui

import android.provider.Settings
import androidx.compose.animation.core.AnimationSpec
import androidx.compose.animation.core.FiniteAnimationSpec
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.PlatformTextStyle
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.LineHeightStyle
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.em
import androidx.compose.ui.unit.min
import androidx.compose.ui.unit.sp
import com.amerikano.core.Suit
import com.amerikano.kut.R
import com.amerikano.kut.settings.AppSettings
import kotlin.math.roundToInt

/** The look of the game. The same colours and sizes as App/Views/Theme.swift; see docs/DESIGN.md. */
object Theme {
    // Paper
    val canvas = Color(0xFFFFF7EC)
    val canvasDeep = Color(0xFFF6E7D2)
    val surface = Color(0xFFFFFFFF)
    val ink = Color(0xFF1A1614)
    val inkSoft = Color(0xFF4A423C)
    val line = Color(0xFFDCC9AE)

    // Brand
    val primary = Color(0xFF8E2436)
    val primaryPressed = Color(0xFF74192B)
    val onPrimary = Color(0xFFFFFFFF)
    val accent = Color(0xFFE6A62C)
    val onAccent = Color(0xFF1A1614)
    val success = Color(0xFF10663A)
    val warning = Color(0xFF8A4B00)
    val danger = Color(0xFFA31220)

    // Table
    val feltDeep = Color(0xFF1F4A35)
    val feltEdge = Color(0xFF17382A)
    val onFelt = Color(0xFFFFFFFF)
    val feltGradient = Brush.verticalGradient(listOf(Color(0xFF2A6145), Color(0xFF225238)))

    // Cards
    val cardFace = Color(0xFFFFFFFF)
    val cardInk = Color(0xFF111111)
    val cardBack = Color(0xFF8E2436)
    val cardEdge = Color(0xFF3A2E24)
    val cardLattice = Color(0xFFFFF6E7)
    val jokerInk = Color(0xFF6A2E86)

    fun suitColor(suit: Suit?, fourColor: Boolean): Color {
        val red = Color(0xFFA80D26)
        return when (suit) {
            null -> jokerInk
            Suit.SPADES -> cardInk
            Suit.HEARTS -> red
            Suit.DIAMONDS -> if (fourColor) Color(0xFF0B4FA8) else red
            Suit.CLUBS -> if (fourColor) Color(0xFF10663A) else cardInk
        }
    }

    // People at the table (white text on each has at least 6 : 1)
    private val people = listOf(Color(0xFF8E2436), Color(0xFF0B4FA8), Color(0xFF6A2E86), Color(0xFF8A4B00), Color(0xFF0F6B6B))
    fun person(seat: Int): Color = people[seat.mod(people.size)]

    // Type. A font of our own, so a decorative system font cannot break a screen.
    val rounded = FontFamily(
        Font(R.font.nunito_regular, FontWeight.Normal), Font(R.font.nunito_semibold, FontWeight.SemiBold),
        Font(R.font.nunito_bold, FontWeight.Bold), Font(R.font.nunito_extrabold, FontWeight.ExtraBold),
    )
    fun text(size: TextUnit, weight: FontWeight = FontWeight.Normal, lineHeight: TextUnit = 1.22.em) = TextStyle(
        fontFamily = rounded, fontSize = size, fontWeight = weight, lineHeight = lineHeight,
        platformStyle = PlatformTextStyle(includeFontPadding = false),
        lineHeightStyle = LineHeightStyle(LineHeightStyle.Alignment.Center, LineHeightStyle.Trim.None),
    )
    fun display(size: Int = 40) = text(size.sp, FontWeight.Bold, 1.1.em)
    val title = text(30.sp, FontWeight.Bold)
    val headline = text(26.sp, FontWeight.Bold)
    val body = text(20.sp)
    val bodyStrong = text(20.sp, FontWeight.Bold)
    val button = text(22.sp, FontWeight.Bold)
    val buttonLarge = text(24.sp, FontWeight.Bold)
    /** The phone's own letters, for Google's button. */
    val buttonPlain = button.copy(fontFamily = FontFamily.SansSerif, fontWeight = FontWeight.Medium)
    val label = text(18.sp, FontWeight.Bold)
    val number = text(22.sp, FontWeight.Bold)
    val small = text(17.sp)
}

/** Fixed distances. */
object M {
    val xs = 4.dp
    val s = 8.dp
    val m = 12.dp
    val l = 16.dp
    val xl = 24.dp
    val gutter = 16.dp
    val minTap = 56.dp
    val buttonPrimary = 68.dp
    val buttonSecondary = 60.dp
    val buttonQuiet = 56.dp
    val coachBanner = 88.dp
    val radiusChip = 14.dp
    val radiusButton = 18.dp
    val radiusPanel = 20.dp
    val radiusTray = 24.dp
}

/** True when the phone asks for less movement ("Remove animations"). */
val LocalReduceMotion = staticCompositionLocalOf { false }

/** Pixels per dp of the phone itself. Everything is drawn a little smaller on a small phone; a finger stays as big as it is. */
private val LocalPhoneDensity = staticCompositionLocalOf { 0f }

/** 48 dp on the glass, measured in the dp of the place where it is used: no button may be lower than this. */
@Composable
fun fingerHeight(): Dp = 48.dp * (LocalPhoneDensity.current / LocalDensity.current.density).coerceAtLeast(1f)

/** The height of a quiet button: 56, or more where everything is drawn much smaller. */
@Composable
fun quietHeight(): Dp = maxOf(M.buttonQuiet, fingerHeight())

/**
 * Makes every phone show the same screen. The layout is drawn for a window of at least 390 x 740; a smaller phone draws
 * everything a little smaller instead of cutting something off, and a tablet draws everything a third larger. Very large
 * system text is limited to x 1.35, as on the iPhone.
 */
@Composable
fun AppScale(content: @Composable () -> Unit) {
    val context = LocalContext.current
    BoxWithConstraints(Modifier.fillMaxSize()) {
        val base = LocalDensity.current
        val density = remember(base, maxWidth, maxHeight) {
            val fits = minOf(maxWidth / 390.dp, maxHeight / 740.dp)
            val unit = if (min(maxWidth, maxHeight) >= 600.dp) fits.coerceIn(1f, 1.3f) else fits.coerceIn(0.72f, 1f)
            Density(base.density * unit, base.fontScale.coerceAtMost(1.35f))
        }
        val still = remember { Settings.Global.getFloat(context.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
        CompositionLocalProvider(LocalDensity provides density, LocalPhoneDensity provides base.density, LocalReduceMotion provides still, content = content)
    }
}

/** A movement of `millis` at normal game speed; none at all when the phone asks for less movement. */
@Composable
fun <T> anim(millis: Int = 300): FiniteAnimationSpec<T> =
    if (LocalReduceMotion.current) snap() else tween((millis * AppSettings.gameSpeed.animation).toInt())

@Composable
fun <T> animSpec(millis: Int = 300): AnimationSpec<T> = anim(millis)

/**
 * A soft shadow below something round-cornered, as on the iPhone for the same numbers: darkest at the edge, gone at a bit
 * more than twice `blur`. Drawn by hand, in rings too thin to be seen: the same on every phone, and cheap.
 */
fun Modifier.softShadow(corner: Dp, alpha: Float = 0.12f, blur: Dp = 6.dp, down: Dp = 2.dp): Modifier = drawBehind {
    val reach = blur.toPx() * 2.2f
    val rings = (reach / 1.5f).roundToInt().coerceIn(6, 16)
    val thick = reach / rings
    fun dark(from: Float) = Color.Black.copy(alpha = alpha * 0.5f * (1 - from / reach) * (1 - from / reach))
    drawRoundRect(dark(0f), Offset(0f, down.toPx()), size, CornerRadius(corner.toPx()))
    for (i in 0 until rings) {
        val grow = thick * (i + 0.5f)
        drawRoundRect(
            dark(grow), Offset(-grow, -grow + down.toPx()), Size(size.width + 2 * grow, size.height + 2 * grow),
            CornerRadius(corner.toPx() + grow), Stroke(thick),
        )
    }
}
