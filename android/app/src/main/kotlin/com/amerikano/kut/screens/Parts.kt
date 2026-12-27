package com.amerikano.kut.screens

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.text.input.InputTransformation
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.TextFieldState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.unit.dp
import com.amerikano.kut.ui.LocalReduceMotion
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.takesEveryTap

/** The public web pages (docs/). The iPhone app has the same list in AppLinks.swift. */
object Links {
    const val TERMS = "https://acanonur.github.io/Amerikano/terms.html"
    const val PRIVACY = "https://acanonur.github.io/Amerikano/privacy.html"
    const val SUPPORT = "https://acanonur.github.io/Amerikano/support.html"
}

fun Context.activity(): Activity? = generateSequence(this) { (it as? ContextWrapper)?.baseContext }.firstNotNullOfOrNull { it as? Activity }

/** "Please wait": a turning ring and what is happening. */
@Composable
fun Busy(text: String, modifier: Modifier = Modifier) = Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.m)) {
    val turn by rememberInfiniteTransition(label = "busy").animateFloat(0f, 360f, infiniteRepeatable(tween(1_100, easing = LinearEasing)), label = "busy")
    val still = LocalReduceMotion.current
    Canvas(Modifier.size(28.dp).padding(2.dp)) {
        val stroke = Stroke(4.dp.toPx(), cap = StrokeCap.Round)
        drawArc(Theme.line, 0f, 360f, false, style = stroke)
        drawArc(Theme.primary, if (still) -90f else turn, 100f, false, style = stroke)
    }
    Txt(text, Theme.bodyStrong, Theme.ink, Modifier.weight(1f))
}

/** What she fills in and the button that goes with it: both stay in sight while the keyboard is open. `more`: changes when something is added. */
@Composable
fun AboveKeyboard(more: Any? = null, content: @Composable ColumnScope.() -> Unit) {
    val sight = remember { BringIntoViewRequester() }
    val keyboard = WindowInsets.ime.getBottom(LocalDensity.current)
    LaunchedEffect(keyboard, more) { if (keyboard > 0) { withFrameNanos { }; sight.bringIntoView() } }
    Column(Modifier.bringIntoViewRequester(sight), Arrangement.spacedBy(M.m), Alignment.CenterHorizontally, content)
}

/** One line of text to fill in: big, with a dark frame. */
@Composable
fun Field(
    state: TextFieldState, label: String, modifier: Modifier = Modifier, style: TextStyle = Theme.body, capitals: Boolean = false, input: InputTransformation? = null, onDone: () -> Unit = {},
) {
    val shape = RoundedCornerShape(M.radiusButton)
    BasicTextField(
        state, modifier.fillMaxWidth().takesEveryTap().semantics { contentDescription = label }, inputTransformation = input, textStyle = style.copy(color = Theme.ink), cursorBrush = SolidColor(Theme.primary),
        lineLimits = TextFieldLineLimits.SingleLine,
        keyboardOptions = KeyboardOptions(
            if (capitals) KeyboardCapitalization.Characters else KeyboardCapitalization.Words, autoCorrectEnabled = false, imeAction = ImeAction.Done,
            // Only when she touches it. Before Android 9 the first field of a page is chosen by the phone itself, and the keyboard would cover the button.
            showKeyboardOnFocus = false,
        ),
        onKeyboardAction = { close -> onDone(); close() },
        decorator = { inner ->
            Box(
                Modifier.heightIn(min = M.buttonSecondary).background(Theme.surface, shape).border(2.dp, Theme.ink, shape).padding(horizontal = M.l),
                contentAlignment = Alignment.CenterStart,
            ) {
                if (state.text.isEmpty()) Txt(label, style, Theme.inkSoft, maxLines = 1)
                inner()
            }
        },
    )
}
