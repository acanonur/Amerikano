package com.amerikano.kut.game

import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.AnimationVector2D
import androidx.compose.animation.core.VectorConverter
import androidx.compose.animation.core.snap
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.scale
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.input.pointer.changedToUpIgnoreConsumed
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.isTraversalGroup
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.semantics.selected
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.traversalIndex
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.round
import androidx.compose.ui.zIndex
import com.amerikano.core.Card
import com.amerikano.core.GroupKind
import com.amerikano.core.HandGroup
import com.amerikano.kut.session.Feedback
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.AppButton
import com.amerikano.kut.ui.ButtonKind
import com.amerikano.kut.ui.CardSlot
import com.amerikano.kut.ui.CardView
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.Glyph
import com.amerikano.kut.ui.LocalReduceMotion
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.NewBadge
import com.amerikano.kut.ui.SecondTap
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.quietHeight
import com.amerikano.kut.ui.takesEveryTap
import kotlinx.coroutines.CoroutineStart
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.launch

private const val RAIL = 8f
/** The line above the cards, for letters of normal size. */
private const val HEADER = 28f

private fun isOneShort(g: HandGroup) = !g.complete && g.missing == 1 && g.kind != null

private fun captionOf(g: HandGroup, hand: List<Card>): String? {
    if (isOneShort(g)) return L("group.missingOne")
    val kind = g.kind
    if (kind == null) {
        if (g.cardIDs.size == 1 && hand.firstOrNull { it.id == g.cardIDs[0] }?.isJoker == true) return L("group.joker")
        return if (g.id == HandState.LATER && g.cardIDs.size == 1) null else L("group.loose")
    }
    return L10n.groupName(kind, if (kind == GroupKind.pair) 2 else g.cardIDs.size + if (g.complete) 0 else maxOf(g.missing, 0))
}

private fun layoutOf(hand: List<Card>, state: HandState, room: Int, width: Float, cardW: Float): HandLayout {
    val groups = state.shownGroups(hand) ?: return HandLayout.plain(state.ordered(hand).map { it.id }, room, width - 2 * RAIL, cardW)
    // A card that is still to come goes to the loose cards at the end. Its place is kept free, so it moves no other card.
    val free = List(maxOf(0, room - hand.size)) { HandLayout.FREE }
    val bunches = groups.map { g -> HandLayout.Bunch(if (g.id == HandState.LATER) g.cardIDs + free else g.cardIDs, captionOf(g, hand), isOneShort(g)) }
    return HandLayout.grouped(if (groups.lastOrNull()?.id == HandState.LATER) bunches else bunches + HandLayout.Bunch(free, null), width - 2 * RAIL, cardW)
}

/** Height of the hand once it holds `room` cards, whether they are arranged in groups or not. `font`: the letter size of this phone. */
fun handHeight(hand: List<Card>, state: HandState, room: Int, width: Float, cardW: Float, font: Float): Float =
    layoutOf(hand, state, room, width, cardW).height + HEADER * font + 2 * RAIL

/** Height of a free hand of `n` cards, for the worst case the table has to be ready for. */
fun handHeight(n: Int, width: Float, cardW: Float, font: Float): Float = HandLayout.plain(List(n) { it }, n, width - 2 * RAIL, cardW).height + HEADER * font + 2 * RAIL

/**
 * Her cards. A tap picks a card, a movement of the finger moves it to another place; a drag can never lose, play or throw a
 * card. No long press anywhere.
 */
@Composable
fun HandView(
    hand: List<Card>, state: HandState, room: Int, width: Dp, cardW: Dp, modifier: Modifier = Modifier, selected: Int? = null,
    onTray: Set<Int> = emptySet(), hinted: Set<Int> = emptySet(), /** Cards on their way to the hand: their place is kept free. */ flying: Set<Int> = emptySet(),
    onTap: (Int) -> Unit,
) {
    val cards = state.ordered(hand)
    val order = cards.map { it.id }
    val inner = width.value - 2 * RAIL
    val layout = remember(order, state.groups, room, width, cardW, L10n.turkish) { layoutOf(hand, state, room, width.value, cardW.value) }
    var dragged by remember { mutableStateOf<Int?>(null) }
    var hover by remember { mutableStateOf<Int?>(null) }
    val arranged = state.groups != null
    // The other cards make room for the one that is being moved.
    val target = hover
    val shown = if (dragged == null || dragged !in order || target == null || arranged) layout
        else HandLayout.plain((order - dragged!!).toMutableList().apply { add(target.coerceIn(0, size), dragged!!) }, room, inner, cardW.value)
    val positions = remember { HashMap<Int, Animatable<Offset, AnimationVector2D>>() }

    class Now(val layout: HandLayout, val order: List<Int>, val hand: List<Card>, val selected: Int?, val onTap: (Int) -> Unit)
    val now by rememberUpdatedState(Now(layout, order, hand, selected, onTap))

    Column(modifier.width(width).background(Theme.feltDeep, RoundedCornerShape(M.radiusPanel)).padding(RAIL.dp)) {
        Txt(L("hand.title", hand.size), Theme.label, Theme.onFelt, Modifier.height((HEADER * LocalDensity.current.fontScale).dp).semantics { heading() }, maxLines = 1)
        Box(
            Modifier.size(inner.dp, layout.height.dp).semantics { isTraversalGroup = true }.takesEveryTap().pointerInput(state) {
                coroutineScope {
                    var last = -1 to 0L                                                       // the card of the last tap, and when it was
                    awaitEachGesture {
                        val down = awaitFirstDown()
                        val from = down.position / density
                        val id = now.layout.cardAt(from, now.order, now.selected) ?: return@awaitEachGesture
                        val position = positions[id] ?: return@awaitEachGesture
                        val grab = from - (now.layout.places[id] ?: return@awaitEachGesture)
                        var point = from
                        while (true) {
                            val change = awaitPointerEvent().changes.firstOrNull { it.id == down.id } ?: break
                            point = change.position / density
                            if (change.changedToUpIgnoreConsumed()) {
                                if (change.isConsumed) break                                  // the phone took the finger away: nothing happens
                                change.consume()
                                val slot = if (dragged == id) now.layout.slotAt(point, now.order, inner) else null
                                if (dragged == id) { if (slot != null) { state.move(id, slot, now.hand); Feedback.tap() } } else {
                                    if (id != last.first || down.uptimeMillis - last.second >= SecondTap.MOMENT) now.onTap(id)
                                    last = id to change.uptimeMillis
                                }
                                break
                            }
                            if (dragged == null && (point - from).getDistance() >= 12f && id in now.order) dragged = id
                            if (dragged != id) continue
                            change.consume()
                            hover = now.layout.slotAt(point, now.order, inner)
                            launch(start = CoroutineStart.UNDISPATCHED) { position.snapTo(point - grab) }
                        }
                        dragged = null
                        hover = null
                    }
                }
            },
        ) {
            for (at in shown.gaps) CardSlot(cardW, Modifier.offset(at.x.dp, at.y.dp)) { }
            cards.forEachIndexed { i, card ->
                key(card.id) {
                    val at = shown.places[card.id] ?: Offset.Zero
                    val position = remember { positions.getOrPut(card.id) { Animatable(at, Offset.VectorConverter) } }
                    val moving = dragged == card.id
                    HandCard(
                        card, cardW, position, at, moving, if (state.staggering) i * 30 else -1, i, selected = selected == card.id, onTray = card.id in onTray,
                        hinted = card.id in hinted, hidden = card.id in flying, onTap = onTap,
                    )
                }
            }
            // Above the cards: when two have come at once, the second would cut the word on the first.
            for (id in order) if (id in state.fresh && id !in flying && id != dragged && id != selected) {
                val at = shown.places[id] ?: continue
                Box(Modifier.offset(at.x.dp, at.y.dp).zIndex(1_000f).size(cardW, shown.cardH.dp)) { NewBadge(cardW, Modifier.align(shown.badgeOn(id) ?: return@Box)) }
            }
            for (c in shown.captions) Box(
                Modifier.offset(c.at.x.dp, c.at.y.dp).zIndex(2_000f).size(c.width.dp, (HandLayout.CAPTION - 4).dp).background(Theme.feltEdge, RoundedCornerShape(50)).padding(horizontal = 6.dp),
                contentAlignment = Alignment.Center,
            ) { FitText(c.text, Theme.label, Theme.onFelt, least = 0.7f) }
            if (dragged != null && target != null) {
                val at = if (arranged) order.getOrNull(target)?.let { layout.places[it] } else shown.places[dragged!!]
                if (at != null) InsertionMark(at, shown.cardH)
            }
        }
    }
    LaunchedEffect(order) { positions.keys.retainAll(order.toSet()) }
}

/** Where the card will be put down. */
@Composable
private fun InsertionMark(at: Offset, height: Float) = Canvas(Modifier.offset((at.x - 9).dp, (at.y - 8).dp).size(18.dp, (height + 8).dp).zIndex(3_000f)) {
    val w = size.width
    drawPath(Path().apply { moveTo(0f, 0f); lineTo(w, 0f); lineTo(w / 2, w * 0.7f); close() }, Theme.accent)
    drawRect(Theme.accent, Offset(w / 2 - 3.dp.toPx(), w * 0.4f), androidx.compose.ui.geometry.Size(6.dp.toPx(), size.height - w * 0.4f))
}

@Composable
private fun HandCard(
    card: Card, width: Dp, position: Animatable<Offset, AnimationVector2D>, target: Offset, dragged: Boolean, delay: Int, index: Int,
    selected: Boolean, onTray: Boolean, hinted: Boolean, hidden: Boolean, onTap: (Int) -> Unit,
) {
    val still = LocalReduceMotion.current
    val density = LocalDensity.current.density
    LaunchedEffect(target, dragged) {
        if (dragged) return@LaunchedEffect
        val pace = AppSettings.gameSpeed.animation
        position.animateTo(target, if (still) snap() else if (delay >= 0) tween((300 * pace).toInt(), delay) else tween((200 * pace).toInt()))
    }
    Box(
        // The card she holds or has picked lies on top of everything, also of the names of the groups (2,000).
        Modifier.zIndex(if (dragged) 2_600f else if (selected) 2_500f else index.toFloat())
            .offset { (position.value * density).round() }
            .offset(y = if (selected && !dragged) -HandLayout.LIFT.dp else 0.dp)
            .spot(Spot.OneCard(card.id))
            .alpha(if (hidden) 0f else 1f)
            .scale(if (dragged) 1.08f else 1f)
            .semantics(mergeDescendants = true) {
                role = Role.Button
                this.selected = selected
                traversalIndex = index.toFloat()
                onClick { onTap(card.id); true }
            },
    ) {
        CardView(card, width, selected = selected, inTray = onTray)
        if (hinted) Box(Modifier.matchParentSize().border(6.dp, Theme.accent, RoundedCornerShape(width * 0.10f)).clearAndSetSemantics { })
    }
}

// MARK: The buttons above the hand

/**
 * Sort, arrange, undo, hint: all with words. With a card selected the first two move it to the left and to the right, for
 * people who do not like to drag.
 */
@Composable
fun HandToolbar(
    hasSelection: Boolean, wide: Boolean, twoRows: Boolean, modifier: Modifier = Modifier,
    onSort: () -> Unit, onAuto: () -> Unit, onLeft: () -> Unit, onRight: () -> Unit, onUndo: () -> Unit, onHint: () -> Unit,
) {
    @Composable fun RowScope.first() = if (hasSelection) Tool(L("hand.moveLeft"), wide, again = true, onClick = onLeft) else Tool(L("hand.sort"), wide, menu = true, onClick = onSort)
    @Composable fun RowScope.second() = if (hasSelection) Tool(L("hand.moveRight"), wide, again = true, onClick = onRight) else Tool(L("hand.autoArrange"), wide, onClick = onAuto)
    @Composable fun RowScope.rest() { Tool(L("common.undo"), wide, onClick = onUndo); Tool(L("hand.hint"), wide, onClick = onHint) }
    if (twoRows) Column(modifier, verticalArrangement = Arrangement.spacedBy(M.s)) {
        Row(horizontalArrangement = Arrangement.spacedBy(M.s)) { first(); second() }
        Row(horizontalArrangement = Arrangement.spacedBy(M.s)) { rest() }
    } else Row(modifier, horizontalArrangement = Arrangement.spacedBy(M.s)) { first(); second(); rest() }
}

fun toolbarHeight(twoRows: Boolean, button: Float): Float = if (twoRows) button * 2 + M.s.value else button

/** `menu`: opens a choice, shown by a small arrow. `again`: is meant to be pressed several times in a row. */
@Composable
private fun RowScope.Tool(text: String, wide: Boolean, menu: Boolean = false, again: Boolean = false, onClick: () -> Unit) =
    AppButton(ButtonKind.QUIET, Modifier.weight(1f).height(quietHeight()).then(if (again) Modifier.takesEveryTap() else Modifier), side = 6.dp, onClick = onClick) { ink ->
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(5.dp)) {
            FitText(text, if (wide) Theme.button else Theme.label, ink, Modifier.weight(1f, fill = false), maxLines = 2, least = 0.7f)
            if (menu) Glyph(Glyph.DOWN, 16.dp, ink)
        }
    }
