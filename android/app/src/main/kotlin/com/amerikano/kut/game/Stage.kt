package com.amerikano.kut.game

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithCache
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.TransformOrigin
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.SubcomposeLayout
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import com.amerikano.core.Card
import com.amerikano.core.Contract
import com.amerikano.core.GroupKind
import com.amerikano.core.Meld
import com.amerikano.core.RuleConfig
import com.amerikano.core.Suit
import com.amerikano.kut.session.Clock
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.AppButton
import com.amerikano.kut.ui.ButtonKind
import com.amerikano.kut.ui.CardSlot
import com.amerikano.kut.ui.CardView
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.MeldView
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.tappable
import kotlin.math.ceil
import kotlin.math.roundToInt
import kotlinx.coroutines.delay

// The stage: the one place on the table with something to press. While somebody draws it shows the two piles; when she is
// asked about a thrown card the question takes the deck's place and the card itself stays where it is.

/** How many pages with the green table are open: the clock, the battery and the buttons of the phone are white above them (`MainActivity`). */
var tablesInSight by mutableIntStateOf(0)
    private set

@Composable
fun WhiteClock() = DisposableEffect(Unit) { tablesInSight += 1; onDispose { tablesInSight -= 1 } }

/** Green cloth with a soft light above the table. */
fun Modifier.felt(): Modifier = drawWithCache {
    val far = maxOf(size.width, size.height) * 0.62f
    val light = Brush.radialGradient(listOf(Color(0xFF36744F), Color(0x002A6145)), Offset(size.width * 0.5f, size.height * 0.34f), far)
    val shade = Brush.verticalGradient(listOf(Color(0x001E4833), Color(0xFF1E4833)), size.height / 2, size.height)
    onDrawBehind {
        drawRect(Color(0xFF2A6145))
        drawRect(light)
        drawRect(shade, Offset(0f, size.height / 2), Size(size.width, size.height / 2))
    }
}

/** The deck or the thrown cards. Gold when she can take from it, dark when it is only there to be seen. */
@Composable
fun PileTile(
    card: Card?, title: String, detail: String?, spot: Spot, modifier: Modifier = Modifier, faceDown: Boolean = false, gold: Boolean = false,
    ring: Pair<Double, Double>? = null, onClick: (() -> Unit)? = null,
) {
    val spoken = listOfNotNull(if (faceDown) null else card?.let { L10n.cardName(it) }, title, detail).filter { it.isNotEmpty() }.joinToString(". ")
    val ink = if (gold) Theme.onAccent else Theme.onFelt
    val shape = RoundedCornerShape(M.radiusPanel)
    val width = 80.dp
    Box(
        modifier.fillMaxHeight().clip(shape).background(if (gold) Theme.accent else Theme.feltDeep).then(if (onClick != null) Modifier.tappable(onClick = onClick) else Modifier)
            .clearAndSetSemantics {
                contentDescription = spoken
                if (onClick != null) { role = Role.Button; onClick { onClick(); true } }
            },
    ) {
        Column(
            Modifier.fillMaxSize().padding(6.dp), horizontalAlignment = Alignment.CenterHorizontally,
            verticalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterVertically),
        ) {
            Box(Modifier.spot(spot)) {
                if (faceDown && card != null) {                      // a pile, not a single card
                    CardView(Card.hidden, width, Modifier.offset(5.dp, 4.dp))
                    CardView(Card.hidden, width, Modifier.offset(2.5.dp, 2.dp))
                }
                if (card != null) CardView(card, width, faceDown = faceDown) else CardSlot(width)
            }
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                FitText(title, Theme.bodyStrong, ink, least = 0.7f)
                FitText(detail ?: " ", Theme.small, ink, least = 0.7f)
            }
        }
        if (ring != null) CountdownRing(ring.first, ring.second, Modifier.align(Alignment.TopEnd).padding(8.dp))
    }
}

/**
 * While she plays, the piles are small: they stay in sight, and the groups on the table get the room. The slot is as high
 * as the buttons that replace it when she picks a card, so nothing moves.
 */
@Composable
fun PileStrip(deckCount: Int, top: Card?, detail: String, modifier: Modifier = Modifier) = Row(modifier, horizontalArrangement = Arrangement.spacedBy(M.s)) {
    SmallPile(if (deckCount > 0) Card.hidden else null, L("game.deck"), L("game.drawDeckCount", deckCount), Spot.Deck, Modifier.weight(1f))
    SmallPile(top, if (top == null) L("game.pileEmpty") else L("game.pile"), detail, Spot.Discard, Modifier.weight(1f))
}

@Composable
private fun SmallPile(card: Card?, title: String, detail: String, spot: Spot, modifier: Modifier) {
    val spoken = listOfNotNull(card?.takeIf { !it.isHidden }?.let { L10n.cardName(it) }, title, detail.takeIf { it.isNotBlank() }).joinToString(". ")
    Row(
        modifier.fillMaxHeight().background(Theme.feltDeep, RoundedCornerShape(M.radiusChip)).clearAndSetSemantics { contentDescription = spoken }.padding(horizontal = 10.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        Box(Modifier.spot(spot)) { if (card != null) CardView(card, 42.dp, faceDown = card.isHidden) else CardSlot(42.dp) }
        Column(Modifier.weight(1f)) {
            FitText(title, Theme.label, Theme.onFelt, align = TextAlign.Start, least = 0.7f)
            FitText(detail, Theme.small, Theme.onFelt, align = TextAlign.Start, least = 0.7f)
        }
    }
}

/** "Do you want this card?": two buttons of the same size in the place of the deck. What it costs to take the card is on the button that takes it. */
@Composable
fun ClaimQuestion(extraCard: Boolean, modifier: Modifier = Modifier, onTake: () -> Unit, onPass: () -> Unit) {
    Column(modifier.fillMaxHeight(), verticalArrangement = Arrangement.spacedBy(M.s)) {
        AppButton(L("claim.take"), ButtonKind.READY, Modifier.weight(1f).fillMaxWidth(), detail = if (extraCard) L("game.claimDetail") else null, onClick = onTake)
        AppButton(L("claim.pass"), ButtonKind.ON_FELT, Modifier.weight(1f).fillMaxWidth(), onClick = onPass)
    }
}

/** Seconds left to answer, as a ring and as a number. */
@Composable
fun CountdownRing(start: Double, seconds: Double, modifier: Modifier = Modifier) {
    var left by remember { mutableStateOf(seconds) }
    LaunchedEffect(start) { while (true) { left = (seconds - (Clock.now() - start)).coerceIn(0.0, seconds); delay(200) } }
    Box(modifier.size(40.dp).background(Theme.surface, CircleShape).clearAndSetSemantics { }, contentAlignment = Alignment.Center) {
        Canvas(Modifier.fillMaxSize().padding(2.5.dp)) {
            val stroke = Stroke(5.dp.toPx(), cap = StrokeCap.Round)
            drawArc(Theme.line, 0f, 360f, false, style = stroke)
            drawArc(Theme.ink, -90f, 360f * (left / seconds.coerceAtLeast(1.0)).toFloat(), false, style = stroke)
        }
        Txt("${ceil(left).toInt()}", Theme.label, Theme.ink, maxLines = 1)
    }
}

/** While nobody has opened, the empty table shows what this hand asks for, as pictures. */
@Composable
fun GoalPicture(contract: Contract, modifier: Modifier = Modifier) {
    val examples = remember(contract) { goalExamples(contract) }
    val spoken = listOfNotNull(L("table.empty"), L("game.goal", L10n.contractPhrase(contract)), L10n.contractRule(contract)).joinToString(" ")
    Box(modifier.fillMaxSize().padding(8.dp).clearAndSetSemantics { contentDescription = spoken }, contentAlignment = Alignment.Center) {
        FirstThatFits({
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Txt(L10n.contractRule(contract) ?: L("table.goalExample"), Theme.body, Theme.onFelt, align = TextAlign.Center)
                if (examples.isNotEmpty()) FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), verticalArrangement = Arrangement.spacedBy(8.dp),
                ) { for (m in examples) MeldView(m, 44.dp) }
            }
        }, {
            Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(6.dp)) {
                if (contract.firstToOpenWins) Txt(L("game.firstWins"), Theme.body, Theme.onFelt, align = TextAlign.Center)       // of all rules this one must be known
                if (examples.isNotEmpty()) FlowRow(
                    horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally), verticalArrangement = Arrangement.spacedBy(6.dp),
                ) { for (m in examples) MeldView(m, 36.dp, showCaption = false) }
            }
        }, { FitText(L(if (contract.firstToOpenWins) "game.firstWins" else "table.empty"), Theme.body, Theme.onFelt, maxLines = 2) })
    }
}

/** One example per group: different numbers and suits, so nobody takes them for real cards on the table. */
private fun goalExamples(contract: Contract): List<Meld> = contract.expanded.mapIndexedNotNull { i, need ->
    val size = if (need.kind == GroupKind.pair) 2 else need.size
    val cards = List(size) { k ->
        val id = 90_000 + i * 20 + k
        if (need.kind == GroupKind.run) Card(id, Suit.entries[(i + 1) % 4], listOf(4, 6, 3, 5, 2, 7)[i % 6] + k)
        else Card(id, Suit.entries[(k + i) % 4], listOf(7, 12, 5, 9, 2, 10)[i % 6])
    }
    Meld.make(cards, allowJokers = false, config = RuleConfig(), id = 90_000 + i)
}

/** Shows the first of several versions that is not too tall for its place. */
@Composable
fun FirstThatFits(vararg versions: @Composable () -> Unit) = SubcomposeLayout { constraints ->
    val open = constraints.copy(minWidth = 0, minHeight = 0, maxHeight = Constraints.Infinity)
    var chosen = subcompose(0, versions[0]).map { it.measure(open) }
    var i = 0
    while ((chosen.maxOfOrNull { it.height } ?: 0) > constraints.maxHeight && i < versions.size - 1) {
        i += 1
        chosen = subcompose(i, versions[i]).map { it.measure(open) }
    }
    val w = chosen.maxOfOrNull { it.width } ?: 0
    val h = minOf(chosen.maxOfOrNull { it.height } ?: 0, constraints.maxHeight)
    layout(w, h) { for (p in chosen) p.place(0, 0) }
}

/** Shows the first of several versions that is not too wide for its place. The last one has to make do with the room there is. */
@Composable
fun FirstWideEnough(vararg versions: @Composable () -> Unit) = SubcomposeLayout { constraints ->
    val place = constraints.copy(minWidth = 0, minHeight = 0)
    var i = 0
    var chosen = subcompose(0, versions[0]).map { it.measure(if (versions.size == 1) place else place.copy(maxWidth = Constraints.Infinity)) }
    while (i < versions.size - 1 && chosen.any { it.width > constraints.maxWidth }) {
        i += 1
        chosen = subcompose(i, versions[i]).map { it.measure(if (i == versions.size - 1) place else place.copy(maxWidth = Constraints.Infinity)) }
    }
    layout(chosen.maxOfOrNull { it.width } ?: 0, chosen.maxOfOrNull { it.height } ?: 0) { for (p in chosen) p.place(0, 0) }
}

/** As large as it wants to be, or smaller as a whole where its place is too narrow for that. */
@Composable
fun ShrinkToFit(content: @Composable () -> Unit) = Layout(content) { parts, constraints ->
    val part = parts.single().measure(Constraints())
    val k = if (part.width > constraints.maxWidth) constraints.maxWidth / part.width.toFloat() else 1f
    layout((part.width * k).roundToInt(), (part.height * k).roundToInt()) {
        part.placeWithLayer(0, 0) { scaleX = k; scaleY = k; transformOrigin = TransformOrigin(0f, 0f) }
    }
}
