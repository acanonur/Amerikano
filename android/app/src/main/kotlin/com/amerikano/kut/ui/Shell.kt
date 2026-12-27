package com.amerikano.kut.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.interaction.collectIsPressedAsState
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicText
import androidx.compose.foundation.text.TextAutoSize
import androidx.compose.foundation.text.modifiers.TextAutoSizeLayoutScope
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.scale
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.paneTitle
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.amerikano.kut.text.L

// The parts every screen is made of: big, labelled with words, high contrast.

/** Tests listen here: a text (or a sign) that does not fit its place, even after getting smaller. Null in the app. */
internal var onCutText: ((String) -> Unit)? = null
private fun check(text: String): ((TextLayoutResult) -> Unit)? = onCutText?.let { report -> { it.flaw()?.let { flaw -> report("'$text' $flaw") } } }

/** Null when everything can be read: no line is cut off or ends in "…", and no word is broken in the middle ("Otomati-k"). */
private fun TextLayoutResult.flaw(): String? {
    val text = layoutInput.text
    fun breaksWord(line: Int) = getLineEnd(line).let { it in 1 until text.length && text[it - 1].isLetterOrDigit() && text[it].isLetterOrDigit() }
    return when {
        didOverflowWidth || lineCount > 0 && isLineEllipsized(lineCount - 1) -> "is wider than ${size.width} px"
        didOverflowHeight -> "is ${multiParagraph.height} px high in a place of ${size.height} px"
        (0 until lineCount - 1).any(::breaksWord) -> "is broken in the middle of a word"
        else -> null
    }
}

/** The largest size at which the whole text can be read, but never below `least`. */
private data class Shrink(val most: Float, val least: Float) : TextAutoSize {
    override fun TextAutoSizeLayoutScope.getFontSize(constraints: Constraints, text: AnnotatedString): TextUnit {
        var size = most
        while (size > least && performLayout(constraints, text, size.sp).flaw() != null) size -= 0.5f
        return maxOf(size, least).sp
    }
}

/** Text in the game's own font. */
@Composable
fun Txt(
    text: String, style: TextStyle, color: Color, modifier: Modifier = Modifier, align: TextAlign = TextAlign.Start, maxLines: Int = Int.MAX_VALUE,
) = Txt(AnnotatedString(text), style, color, modifier, align, maxLines)

@Composable
fun Txt(
    text: AnnotatedString, style: TextStyle, color: Color, modifier: Modifier = Modifier, align: TextAlign = TextAlign.Start, maxLines: Int = Int.MAX_VALUE,
) = BasicText(text, modifier, style.copy(color = color, textAlign = align), check(text.text), TextOverflow.Ellipsis, maxLines = maxLines)

/** Text that gets a little smaller (never below `least` of its size) when it does not fit. It is never cut and no word is broken. */
@Composable
fun FitText(
    text: String, style: TextStyle, color: Color, modifier: Modifier = Modifier, align: TextAlign = TextAlign.Center, maxLines: Int = 1, least: Float = 0.6f,
) = BasicText(
    text, modifier, style.copy(color = color, textAlign = align), check(text), TextOverflow.Ellipsis, maxLines = maxLines,
    autoSize = Shrink(style.fontSize.value, style.fontSize.value * least),
)

// MARK: Buttons

enum class ButtonKind { PRIMARY, DANGER, READY, SECONDARY, QUIET, ON_FELT, DESTRUCTIVE, GOOGLE }

private class Look(val fill: Color, val pressed: Color, val text: Color, val border: Color?, val height: Dp, val style: TextStyle, val shrinks: Boolean, val line: Dp = 2.5.dp)

private fun ButtonKind.look(): Look = when (this) {
    ButtonKind.PRIMARY -> Look(Theme.primary, Theme.primaryPressed, Theme.onPrimary, null, M.buttonPrimary, Theme.buttonLarge, false)
    ButtonKind.DANGER -> Look(Theme.danger, Color(0xFF860D19), Theme.onPrimary, null, M.buttonPrimary, Theme.buttonLarge, false)
    ButtonKind.READY -> Look(Theme.accent, Color(0xFFCF9322), Theme.onAccent, null, M.buttonPrimary, Theme.buttonLarge, false)
    ButtonKind.SECONDARY -> Look(Theme.surface, Theme.canvasDeep, Theme.primary, Theme.primary, M.buttonSecondary, Theme.button, false)
    ButtonKind.QUIET -> Look(Theme.canvasDeep, Theme.canvasDeep, Theme.ink, null, M.buttonQuiet, Theme.button, true)
    ButtonKind.ON_FELT -> Look(Color.White, Color(0xFFEFEFEF), Theme.ink, null, M.buttonSecondary, Theme.button, true)
    ButtonKind.DESTRUCTIVE -> Look(Color.Transparent, Theme.canvasDeep, Theme.danger, Theme.danger, M.buttonQuiet, Theme.button, false)
    ButtonKind.GOOGLE -> Look(Color.White, Color(0xFFF2F2F2), Color(0xFF1F1F1F), Color(0xFF747775), M.buttonPrimary, Theme.buttonPlain, false, line = 1.5.dp)
}

@Composable
fun AppButton(
    text: String, kind: ButtonKind, modifier: Modifier = Modifier.fillMaxWidth(), detail: String? = null, height: Dp? = null, style: TextStyle? = null,
    maxLines: Int = 2, onClick: () -> Unit,
) = AppButton(kind, modifier, height, onClick = onClick) { color ->
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        FitText(text, style ?: kind.look().style, color, maxLines = maxLines, least = 0.7f)
        if (detail != null) FitText(detail, Theme.label, color, maxLines = 2, least = 0.7f)
    }
}

@Composable
fun AppButton(kind: ButtonKind, modifier: Modifier = Modifier, height: Dp? = null, side: Dp = M.m, onClick: () -> Unit, content: @Composable (Color) -> Unit) {
    val look = kind.look()
    val touch = remember { MutableInteractionSource() }
    val pressed by touch.collectIsPressedAsState()
    val shape = RoundedCornerShape(M.radiusButton)
    Box(
        modifier
            .scale(if (pressed && look.shrinks) 0.95f else 1f)
            .heightIn(min = maxOf(height ?: look.height, fingerHeight()))
            .clip(shape)
            .background(if (pressed) look.pressed else look.fill)
            .then(if (look.border != null) Modifier.border(look.line, look.border, shape) else Modifier)
            .clickable(touch, indication = null, role = Role.Button, onClick = onClick)
            .padding(horizontal = side, vertical = M.xs),
        contentAlignment = Alignment.Center,
    ) { content(look.text) }
}

/** An area that reacts to a tap but looks like nothing special by itself. */
@Composable
fun Modifier.tappable(label: String? = null, role: Role? = Role.Button, onClick: () -> Unit): Modifier =
    clickable(remember { MutableInteractionSource() }, indication = null, onClickLabel = label, role = role, onClick = onClick)

// MARK: Screens

fun Modifier.panel(): Modifier = softShadow(M.radiusPanel).background(Theme.surface, RoundedCornerShape(M.radiusPanel))

/** A paper screen: back button, big title, scrolling content and, if there is one, the one big action at the bottom. */
@Composable
fun ShellScreen(title: String, onBack: (() -> Unit)?, footer: (@Composable () -> Unit)? = null, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxSize().background(Theme.canvas).safeDrawingPadding(), horizontalAlignment = Alignment.CenterHorizontally) {
        Column(
            Modifier.weight(1f).fillMaxWidth().verticalScroll(rememberScrollState()).padding(PaddingValues(M.gutter, M.l)),
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Column(Modifier.widthIn(max = 588.dp).fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(M.l)) {
                if (onBack != null) BackButton(onBack)
                Txt(title, Theme.title, Theme.ink, Modifier.semantics { heading() })
                content()
            }
        }
        if (footer != null) {
            Box(Modifier.fillMaxWidth().padding(M.gutter, M.m), contentAlignment = Alignment.Center) {
                Box(Modifier.widthIn(max = 588.dp)) { footer() }
            }
        }
    }
}

@Composable
fun BackButton(onBack: () -> Unit) {
    AppButton(ButtonKind.QUIET, onClick = onBack) { color ->
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.s), modifier = Modifier.padding(horizontal = M.s)) {
            Glyph(Glyph.LEFT, 22.dp, color)
            Txt(L("common.back"), Theme.button, color)
        }
    }
}

/** A titled white panel that groups one question and its answers. */
@Composable
fun ShellSection(title: String, content: @Composable ColumnScope.() -> Unit) {
    Column(Modifier.fillMaxWidth().panel().padding(M.l), verticalArrangement = Arrangement.spacedBy(M.m)) {
        Txt(title, Theme.headline, Theme.ink, Modifier.semantics { heading() })
        content()
    }
}

// MARK: Choices

/** One big choice. Selected = gold, a dark border and a tick in the corner, where it takes no room from the word. */
@Composable
fun OptionButton(title: String, selected: Boolean, modifier: Modifier = Modifier, onClick: () -> Unit) {
    val shape = RoundedCornerShape(M.radiusButton)
    Box(
        modifier
            .heightIn(min = 72.dp)
            .clip(shape)
            .background(if (selected) Theme.accent else Theme.surface)
            .border(if (selected) 3.dp else 2.dp, if (selected) Theme.ink else Theme.line, shape)
            .tappable(role = Role.RadioButton, onClick = onClick)
            .semantics { this.selected = selected },
        contentAlignment = Alignment.Center,
    ) {
        FitText(title, Theme.button, if (selected) Theme.onAccent else Theme.ink, Modifier.padding(horizontal = M.s, vertical = 18.dp), maxLines = 2)
        if (selected) Box(
            Modifier.align(Alignment.TopEnd).background(Theme.ink, RoundedCornerShape(bottomStart = 10.dp)).padding(start = 6.dp, top = 5.dp, end = 8.dp, bottom = 4.dp),
        ) { Glyph(Glyph.CHECK, 14.dp, Theme.accent) }
    }
}

@Composable
fun <V> ChoiceRow(options: List<Pair<V, String>>, selection: V, vertical: Boolean = false, onChange: (V) -> Unit) {
    if (vertical) Column(verticalArrangement = Arrangement.spacedBy(M.s)) {
        for ((value, title) in options) OptionButton(title, selection == value, Modifier.fillMaxWidth()) { onChange(value) }
    } else Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(M.s)) {          // all as high as the highest
        for ((value, title) in options) OptionButton(title, selection == value, Modifier.weight(1f).fillMaxHeight()) { onChange(value) }
    }
}

@Composable
fun YesNo(isOn: Boolean, onChange: (Boolean) -> Unit) = ChoiceRow(listOf(true to L("common.yes"), false to L("common.no")), isOn, onChange = onChange)

@Composable
fun YesNoRow(title: String, isOn: Boolean, onChange: (Boolean) -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(M.s)) {
        Txt(title, Theme.bodyStrong, Theme.ink)
        YesNo(isOn, onChange)
    }
}

/** A number with a big minus and a big plus. A step that cannot be taken is drawn flat, never faded. */
@Composable
fun BigStepper(title: String, valueText: String, canDecrease: Boolean, canIncrease: Boolean, decrease: () -> Unit, increase: () -> Unit) {
    Column(verticalArrangement = Arrangement.spacedBy(M.s)) {
        Txt(title, Theme.bodyStrong, Theme.ink)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.m)) {
            StepButton("−", canDecrease, "$title −", decrease)
            Txt(valueText, Theme.number, Theme.ink, Modifier.weight(1f), TextAlign.Center)
            StepButton("+", canIncrease, "$title +", increase)
        }
    }
}

@Composable
private fun StepButton(sign: String, enabled: Boolean, label: String, onClick: () -> Unit) {
    val big = Theme.display(30)
    if (enabled) AppButton(ButtonKind.QUIET, Modifier.widthIn(min = 84.dp).takesEveryTap().semantics { contentDescription = label }, onClick = onClick) { Txt(sign, big, it, Modifier.clearAndSetSemantics { }) }
    else Box(
        Modifier.size(84.dp, M.buttonQuiet).background(Theme.canvas, RoundedCornerShape(M.radiusButton)).border(2.dp, Theme.line, RoundedCornerShape(M.radiusButton))
            .clearAndSetSemantics { },
        contentAlignment = Alignment.Center,
    ) { Txt(sign, big, Theme.inkSoft) }
}

// MARK: Panels over the screen

/** Everything that lies over the screen; the last one is on top. */
class Overlays { internal val layers = mutableStateListOf<@Composable () -> Unit>() }

val LocalOverlays = staticCompositionLocalOf { Overlays() }

/** Around the whole app. What lies below a panel cannot be touched, and TalkBack does not read it. */
@Composable
fun OverlayHost(content: @Composable () -> Unit) {
    val overlays = remember { Overlays() }
    @Composable fun layer(onTop: Boolean, what: @Composable () -> Unit) = Box(if (onTop) Modifier.fillMaxSize() else Modifier.fillMaxSize().clearAndSetSemantics { }) { what() }
    CompositionLocalProvider(LocalOverlays provides overlays) {
        Box(Modifier.fillMaxSize().ignoresSecondTaps()) {
            layer(overlays.layers.isEmpty(), content)
            overlays.layers.forEachIndexed { i, panel -> key(panel) { layer(i == overlays.layers.lastIndex, panel) } }
        }
    }
}

/** Shows its content over the whole screen for as long as it is part of the page. */
@Composable
fun Overlay(content: @Composable () -> Unit) {
    val overlays = LocalOverlays.current
    val current by rememberUpdatedState(content)
    DisposableEffect(overlays) {
        val layer: @Composable () -> Unit = { current() }
        overlays.layers.add(layer)
        onDispose { overlays.layers.remove(layer) }
    }
}

/** A question in the middle of the screen, with its buttons below each other. */
@Composable
fun AppDialog(title: String, body: String? = null, onDismiss: () -> Unit, content: @Composable ColumnScope.() -> Unit) = ModalPanel(title, body, onDismiss, content = content)

/**
 * Something she should know, with one button. It can come while she is touching something else, and then she must not miss it: a
 * tap beside it does not close it.
 */
@Composable
fun Message(title: String, body: String?, onClose: () -> Unit) = ModalPanel(title, body, onClose, byItself = true) { AppButton(L("common.ok"), ButtonKind.PRIMARY, onClick = onClose) }

/** A white panel over the screen, as high as its content. "Back" closes it, and a tap beside it as well when it has not come by itself. */
@Composable
private fun ModalPanel(title: String, body: String?, onDismiss: () -> Unit, byItself: Boolean = false, content: @Composable ColumnScope.() -> Unit) = Overlay {
    @Composable fun panel() = Box(Modifier.fillMaxSize().background(scrim).catchTouches { if (!byItself) onDismiss() }.safeDrawingPadding().padding(M.gutter), contentAlignment = Alignment.Center) {
        Column(
            Modifier.widthIn(max = 480.dp).fillMaxWidth().semantics { paneTitle = title }.catchTouches().panel().verticalScroll(rememberScrollState()).padding(M.xl),
            verticalArrangement = Arrangement.spacedBy(M.m),
        ) {
            Txt(title, Theme.headline, Theme.ink, Modifier.semantics { heading() })
            if (body != null) Txt(body, Theme.body, Theme.ink)
            content()
        }
    }
    BackHandler(onBack = onDismiss)
    if (byItself) Settling { panel() } else panel()
}

/** Something on the table behind a page cannot wait: what the button in the place of the title says, and what it does. */
class Hurry(val text: String, val onBack: () -> Unit)

/** A page over the table: title and "close" stay in place, the rest scrolls when there is a lot of it. */
@Composable
fun SheetPanel(
    title: String, onClose: () -> Unit, dark: Boolean = false, hurry: Hurry? = null, footer: (@Composable () -> Unit)? = null, content: @Composable ColumnScope.() -> Unit,
) = Overlay {
    BackHandler(onBack = onClose)
    Box(Modifier.fillMaxSize().background(scrim).catchTouches(onClose).safeDrawingPadding().padding(M.m), contentAlignment = Alignment.Center) {
        Column(
            Modifier.widthIn(max = 620.dp).fillMaxWidth().semantics { paneTitle = title }.catchTouches()
                .background(if (dark) Color(0xFF2A6145) else Theme.canvas, RoundedCornerShape(M.radiusTray)).padding(M.l),
            verticalArrangement = Arrangement.spacedBy(M.m),
        ) {
            Box {
                // The button takes the place of the title and "close", so nothing below it moves.
                Row(
                    if (hurry != null) Modifier.alpha(0f).clearAndSetSemantics { } else Modifier,
                    verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.s),
                ) {
                    FitText(title, Theme.title, if (dark) Theme.onFelt else Theme.ink, Modifier.weight(1f).semantics { heading() }, TextAlign.Start, maxLines = 2)
                    AppButton(L("common.close"), ButtonKind.QUIET, Modifier.width(120.dp), onClick = onClose)
                }
                // (With large letters it has room for one line only, and those may get smaller than on other buttons.)
                if (hurry != null) AppButton(ButtonKind.READY, Modifier.matchParentSize().semantics { liveRegion = LiveRegionMode.Assertive }, side = M.s, onClick = hurry.onBack) {
                    FitText(hurry.text, Theme.button, it, maxLines = 2, least = 0.6f)
                }
            }
            Column(Modifier.weight(1f, fill = false).fillMaxWidth().verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(M.m), content = content)
            if (footer != null) footer()
        }
    }
}

val scrim = Color.Black.copy(alpha = 0.55f)

@Composable
fun Centered(modifier: Modifier = Modifier, content: @Composable BoxScope.() -> Unit) = Box(modifier, Alignment.Center, content = content)

@Composable
fun RowScope.Push() = Spacer(Modifier.weight(1f))
