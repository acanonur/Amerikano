package com.amerikano.kut.ui

import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Box
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.input.pointer.PointerEventPass
import androidx.compose.ui.input.pointer.changedToDown
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay

/**
 * Many people tap twice, as they have learned with a mouse, and a trembling finger touches the glass again. The second tap would
 * take back the first (a card is picked and put down again) or press what has come up in its place. So a tap at the place of the
 * last one only counts after a moment.
 */
object SecondTap {
    /** In milliseconds, from the end of one tap to the beginning of the next. */
    const val MOMENT = 400L
    private var place: Offset? = null
    private var time = 0L

    internal fun isIt(at: Offset, now: Long, near: Float) = now - time in 0 until MOMENT && place?.let { (at - it).getDistance() < near } == true
    internal fun ended(at: Offset?, now: Long) { place = at; time = now }
    internal fun isWelcome() { place = null }
}

/** Around the whole app. */
fun Modifier.ignoresSecondTaps(): Modifier = pointerInput(Unit) {
    val near = 24.dp.toPx()
    awaitPointerEventScope {
        while (true) {
            val down = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.changedToDown() } ?: continue
            val second = SecondTap.isIt(down.position, down.uptimeMillis, near)
            if (second) down.consume()
            var end = down
            while (end.pressed) {
                end = awaitPointerEvent(PointerEventPass.Initial).changes.firstOrNull { it.id == down.id } ?: break
                if (second) end.consume()
            }
            SecondTap.ended(end.position.takeIf { (it - down.position).getDistance() < near }, end.uptimeMillis)
        }
    }
}

/** For what is meant to be tapped several times in a row: one more step, the card beside the last one, a word in a line of text. */
fun Modifier.takesEveryTap(): Modifier = pointerInput(Unit) { awaitPointerEventScope { while (true) { awaitPointerEvent(PointerEventPass.Final); SecondTap.isWelcome() } } }

/** Takes every touch, so nothing below can be hit by accident. */
fun Modifier.catchTouches(onTap: () -> Unit = {}): Modifier = pointerInput(onTap) { detectTapGestures { onTap() } }

/**
 * Around something that comes up by itself. She may just be tapping what was there before, and would press a button she has not
 * even seen. So for a moment it takes no touch.
 */
@Composable
fun Settling(content: @Composable () -> Unit) {
    var settled by remember { mutableStateOf(false) }
    LaunchedEffect(Unit) { delay(700); settled = true }
    Box(if (settled) Modifier else Modifier.pointerInput(Unit) { awaitPointerEventScope { while (true) awaitPointerEvent(PointerEventPass.Initial).changes.forEach { it.consume() } } }) { content() }
}
