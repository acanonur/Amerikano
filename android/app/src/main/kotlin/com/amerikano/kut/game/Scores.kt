package com.amerikano.kut.game

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.layout.Layout
import androidx.compose.ui.layout.Placeable
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.rememberTextMeasurer
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Constraints
import androidx.compose.ui.unit.dp
import com.amerikano.core.GameState
import com.amerikano.core.HandResult
import com.amerikano.core.Phase
import com.amerikano.core.PlayerState
import com.amerikano.core.Solver
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.AppButton
import com.amerikano.kut.ui.ButtonKind
import com.amerikano.kut.ui.CardView
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.Glyph
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.Hurry
import com.amerikano.kut.ui.SheetPanel
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.tappable

// Points: the panel at the end of a hand, and the table of all hands (docs/DESIGN.md §4.6, §4.7).

internal fun nameOf(p: PlayerState, mySeat: Int): String = if (p.id == mySeat) L("common.you") else p.name

/** Why the points were multiplied, in words (null when nothing was doubled). */
private fun multiplierText(s: GameState, r: HandResult): String? = when {
    r.multiplier <= 1 -> null
    s.contract.goOutFromHand -> L("result.doubleGoOut")
    s.lastCardWasJoker -> L("result.doubleJoker")
    else -> L("result.doubleNobody")
}

private fun deckRanOut(r: HandResult): Boolean = r.winnerSeat?.let { r.remainingHands.getOrNull(it)?.isNotEmpty() } ?: false

/** Who won the hand. When the deck ran out, nobody has finished it: the smallest hand wins. */
internal fun winnerText(w: PlayerState, r: HandResult?, mySeat: Int): String =
    if (r != null && deckRanOut(r)) { if (w.id == mySeat) L("result.smallestYou") else L("result.smallest", w.name) }
    else if (w.id == mySeat) L("result.winnerYou") else L("result.winner", w.name)

/** In one line if it fits, otherwise in two that break at the dash. Never in tiny letters, and never cut. `tight`: rather one smaller line than two. */
@Composable
private fun GoldChip(text: String, tight: Boolean = false) = Box(Modifier.background(Theme.accent, RoundedCornerShape(50)).padding(M.m, 8.dp)) {
    val one: @Composable () -> Unit = { Txt(text, Theme.bodyStrong, Theme.onAccent, maxLines = 1) }
    val two: @Composable () -> Unit = { FitText(text.replace(" — ", " —\n"), Theme.bodyStrong, Theme.onAccent, align = TextAlign.Start, maxLines = 2, least = 0.7f) }
    if (tight) FirstWideEnough(one, { Txt(text, Theme.label, Theme.onAccent, maxLines = 1) }, two) else FirstWideEnough(one, two)
}

// MARK: End of a hand, end of the game

/**
 * Who finished, what this hand cost everybody, how the game stands now and what the next hand asks for. Nothing goes on by
 * itself. As high as its content. On a screen that is too low for that (five at the table on a small phone) it gets `tight`: one
 * line for the title, and the way to the scoreboard beside the main button, so that everybody's points are in sight. It scrolls only
 * where even that is too high.
 */
@Composable
fun ResultPanel(
    s: GameState, mySeat: Int, isHost: Boolean, modifier: Modifier = Modifier, onNext: () -> Unit, onScores: () -> Unit, onHome: () -> Unit,
    onReplay: (() -> Unit)? = null, /** "Bir El Daha": the same players, the same scores, one more hand. */ onExtraHand: (() -> Unit)? = null,
) {
    val over = s.phase == Phase.gameOver
    // "3. el · 3 üçlü seri": stands on the button that starts it, so it is in sight on the smallest phone too.
    val next = s.contracts.getOrNull(s.handIndex + 1)?.let { L("common.handDetail", s.handIndex + 2, L10n.contractPhrase(it)) }
    val page = rememberScrollState()
    // Too high the first time: tight. Too high again (large letters): as usual, and it scrolls.
    var tooHigh by remember(s.handIndex, over) { mutableIntStateOf(0) }
    LaunchedEffect(page.maxValue) { if (page.maxValue in 1..<Int.MAX_VALUE) tooHigh += 1 }
    val tight = tooHigh == 1
    val beside = tight && (over || isHost)                 // the sentence for those who wait needs the whole width
    @Composable fun scores(place: Modifier) = AppButton(L("game.scoreboard"), ButtonKind.QUIET, place, onClick = onScores)
    @Composable fun main(button: @Composable (Modifier) -> Unit) = if (!beside) button(Modifier.fillMaxWidth()) else
        Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(M.s)) { scores(Modifier.weight(2f).fillMaxHeight()); button(Modifier.weight(3f).fillMaxHeight()) }
    Column(modifier.fillMaxWidth().background(Theme.surface, RoundedCornerShape(M.radiusTray)).padding(M.l), verticalArrangement = Arrangement.spacedBy(M.l)) {
        Column(Modifier.weight(1f, fill = false).verticalScroll(page), verticalArrangement = Arrangement.spacedBy(M.m)) {
            if (over) GameOver(s, mySeat, tight) else HandOver(s, mySeat, last = next == null, tight)
        }
        Column(verticalArrangement = Arrangement.spacedBy(M.s)) {
            if (over && onExtraHand != null) {
                main { AppButton(L("result.extraHand"), ButtonKind.PRIMARY, it, onClick = onExtraHand) }
                Row(Modifier.height(IntrinsicSize.Min), horizontalArrangement = Arrangement.spacedBy(M.s)) {
                    if (onReplay != null) AppButton(L("result.playAgain"), ButtonKind.SECONDARY, Modifier.weight(1f).fillMaxHeight(), onClick = onReplay)
                    AppButton(L("result.home"), ButtonKind.SECONDARY, Modifier.weight(1f).fillMaxHeight(), onClick = onHome)
                }
            } else if (over) main { AppButton(L("result.home"), ButtonKind.PRIMARY, it, onClick = onHome) }
            else if (isHost) main { AppButton(L(if (next == null) "result.finish" else "result.next"), ButtonKind.PRIMARY, it, detail = next, onClick = onNext) }
            else Column(Modifier.fillMaxWidth().padding(vertical = if (tight) M.s else M.m), horizontalAlignment = Alignment.CenterHorizontally) {
                Txt(L("result.waitHost"), Theme.bodyStrong, Theme.ink, align = TextAlign.Center)
                if (next != null && !tight) Txt(next, Theme.label, Theme.ink, align = TextAlign.Center)
            }
            if (!beside) scores(Modifier.fillMaxWidth())
        }
    }
}

@Composable
private fun Headline(title: String, text: String, tight: Boolean, sign: @Composable () -> Unit) = Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.m)) {
    sign()
    Column(Modifier.weight(1f)) {
        Txt(title, Theme.body, Theme.inkSoft)
        FitText(text, Theme.title, Theme.ink, align = TextAlign.Start, maxLines = if (tight) 1 else 2, least = if (tight) 0.6f else 0.75f)
    }
}

@Composable
private fun ColumnScope.HandOver(s: GameState, mySeat: Int, last: Boolean, tight: Boolean) {
    val r = s.lastResult ?: return
    val winner = r.winnerSeat
    Headline(L("result.handOver"), if (winner == null) L("result.draw") else winnerText(s.players[winner], r, mySeat), tight) {
        if (winner != null) Avatar(s.players[winner], 52.dp)
    }
    val doubled = multiplierText(s, r)
    if (doubled != null) GoldChip(doubled, tight) else if (deckRanOut(r)) FitText(L("result.deckEmpty"), Theme.body, Theme.inkSoft, align = TextAlign.Start, maxLines = if (tight) 1 else 2, least = 0.7f)
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        ColumnTitles(L("result.thisHand"), L("score.total"))
        val ranking = s.standings
        val hers = rowInSight(tight)
        for (p in ranking) {
            val leads = p.id == ranking.first().id
            val penalty = p.id != winner && !p.opened && s.config.notOpenedPenalty > 0
            PlayerRow(p, mySeat, listOf(L("result.plus", r.points.getOrElse(p.id) { 0 }), "${p.totalScore}"), listOf(L("result.thisHand"), L("score.total")),
                if (penalty) L("result.notOpened", s.config.notOpenedPenalty) else if (leads) L("result.leads") else null, if (p.id == mySeat) hers else Modifier, warning = penalty, leads = leads, tight = tight)
        }
    }
    if (last) Txt(L("result.lastHandDone"), Theme.body, Theme.inkSoft)
}

@Composable
private fun ColumnScope.GameOver(s: GameState, mySeat: Int, tight: Boolean) {
    val ranking = s.standings
    val first = ranking.first()
    Headline(L("result.gameOver"), if (first.id == mySeat) L("result.championYou") else L("result.champion", first.name), tight) { Glyph(Glyph.TROPHY, 48.dp, Theme.accent) }
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        ColumnTitles(L("score.total"), hint = L("result.lowestWins"))
        val hers = rowInSight(tight)
        ranking.forEachIndexed { i, p ->
            PlayerRow(p, mySeat, listOf("${p.totalScore}"), listOf(L("score.total")), L("result.handsWon", p.handsWon), if (p.id == mySeat) hers else Modifier, leads = i == 0, place = i + 1, tight = tight)
        }
    }
}

/** On a small phone with large letters her own row could be out of sight. */
@Composable
private fun rowInSight(tight: Boolean): Modifier {
    val sight = remember { BringIntoViewRequester() }
    LaunchedEffect(tight) { withFrameNanos { }; sight.bringIntoView() }
    return Modifier.bringIntoViewRequester(sight)
}

/** What the numbers mean. `hint`: a word about them, at the left where there is room for it. */
@Composable
private fun ColumnTitles(vararg titles: String, hint: String? = null) = Row(Modifier.fillMaxWidth().padding(end = M.s), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.s)) {
    if (hint != null) FitText(hint, Theme.body, Theme.inkSoft, Modifier.weight(1f), TextAlign.Start, least = 0.7f) else Spacer(Modifier.weight(1f))
    for (t in titles) FitText(t, Theme.label, Theme.inkSoft, Modifier.width(68.dp).clearAndSetSemantics { }, TextAlign.End, least = 0.7f)
}

/** One player: place, badge, name with a short note, and the points. The last number is the one that counts. */
@Composable
private fun PlayerRow(
    p: PlayerState, mySeat: Int, numbers: List<String>, titles: List<String>, note: String?, modifier: Modifier = Modifier, warning: Boolean = false, leads: Boolean, place: Int? = null, tight: Boolean,
) {
    val ink = if (leads) Theme.onAccent else Theme.ink
    val name = nameOf(p, mySeat)
    val spoken = (listOfNotNull(place?.let { "$it." }, name, note) + titles.zip(numbers) { t, n -> "$t $n" }).joinToString(", ")
    Row(
        modifier.fillMaxWidth().heightIn(min = if (tight) 46.dp else 50.dp).background(if (leads) Theme.accent else Theme.canvas, RoundedCornerShape(M.radiusChip))
            .clearAndSetSemantics { contentDescription = spoken }.padding(horizontal = M.s, vertical = if (tight) 0.dp else 2.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.s),
    ) {
        if (place != null) Txt("$place.", Theme.number, ink, Modifier.widthIn(min = 26.dp), maxLines = 1)
        Avatar(p, 34.dp)
        Column(Modifier.weight(1f)) {
            FitText(name, Theme.bodyStrong, ink, align = TextAlign.Start, least = 0.7f)
            // Always one line: then all rows are in sight on a small phone, hers too.
            if (note != null) FitText(note, Theme.small, if (leads) Theme.onAccent else if (warning) Theme.warning else Theme.inkSoft, align = TextAlign.Start, least = 0.7f)
        }
        numbers.forEachIndexed { i, n ->
            FitText(n, if (i == numbers.lastIndex) Theme.number.copy(fontWeight = FontWeight.ExtraBold) else Theme.number, ink, Modifier.width(68.dp), TextAlign.End, least = 0.7f)
        }
    }
}

// MARK: All hands of the game

@Composable
fun ScoreSheet(s: GameState, mySeat: Int, onClose: () -> Unit, hurry: Hurry? = null) {
    var detail by remember { mutableStateOf<Int?>(null) }
    val shown = detail
    SheetPanel(if (shown == null) L("score.title") else L("score.detailTitle", shown + 1), { if (shown == null) onClose() else detail = null }, hurry = hurry, footer = {
        if (shown == null) {
            val spoken = spoken(s, mySeat, L("score.total")) { it.totalScore }
            Column(
                Modifier.fillMaxWidth().clearAndSetSemantics { contentDescription = spoken }.background(Theme.accent, RoundedCornerShape(M.radiusChip)).padding(M.s, 6.dp),
            ) {
                Txt(L("score.total"), Theme.label, Theme.onAccent)
                Columns(s, "") { Number("${it.totalScore}", Theme.onAccent, bold = true) }
            }
        }
    }) { if (shown == null) AllHands(s, mySeat) { detail = it } else HandDetail(s, shown, mySeat) }
}

@Composable
private fun ColumnScope.AllHands(s: GameState, mySeat: Int, onHand: (Int) -> Unit) {
    val played = s.players.first().handScores.size
    Txt(L("result.lowestWins"), Theme.body, Theme.inkSoft)
    if (played > 0) Txt(L("score.tapRow"), Theme.body, Theme.inkSoft)
    ColumnNames(L("score.hands"), s.players.map { nameOf(it, mySeat) })
    for (i in 0 until played) {
        val shape = RoundedCornerShape(M.radiusChip)
        val spoken = spoken(s, mySeat, L("score.hand", i + 1)) { it.handScores.getOrElse(i) { 0 } }
        Columns(
            s, "${i + 1}.",
            Modifier.heightIn(min = 60.dp).clip(shape).background(Theme.surface).border(1.5.dp, Theme.line, shape).tappable { onHand(i) }
                .clearAndSetSemantics { contentDescription = spoken; onClick { onHand(i); true } }.padding(horizontal = M.s),
        ) { val v = it.handScores.getOrElse(i) { 0 }; Number("$v", Theme.ink, gold = v == 0) }
    }
}

private fun spoken(s: GameState, mySeat: Int, row: String, points: (PlayerState) -> Int): String =
    row + ": " + s.players.joinToString(", ") { nameOf(it, mySeat) + " " + L("common.points", points(it)) }

private val FIRST = 46.dp
private val GAP = 4.dp

/** One line of the score table: a narrow column (the names need the room), then one for every player. */
@Composable
private fun Columns(s: GameState, first: String, modifier: Modifier = Modifier, cell: @Composable RowScope.(PlayerState) -> Unit) =
    Row(modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(GAP)) {
        FitText(first, Theme.label, Theme.ink, Modifier.width(FIRST), TextAlign.Start)
        for (p in s.players) cell(p)
    }

/**
 * The names over their columns. When one of them is wider than its column (five at the table, large letters), every second name stands
 * a line higher with a thin line down to its numbers. So a name may be as wide as two columns.
 */
@Composable
private fun ColumnNames(title: String, names: List<String>) {
    val measurer = rememberTextMeasurer(16)
    val longest = names.maxOf { measurer.measure(it, Theme.label, maxLines = 1).size.width }
    Layout({
        Txt(title, Theme.label, Theme.ink, maxLines = 1)
        for (name in names) FitText(name, Theme.label, Theme.ink, least = 0.5f)
        repeat(names.size) { Box(Modifier.background(Theme.line)) }
    }, Modifier.fillMaxWidth().padding(horizontal = M.s).clearAndSetSemantics { }) { parts, constraints ->      // every row says the names
        val n = names.size
        val width = constraints.maxWidth
        val first = FIRST.roundToPx()
        val gap = GAP.roundToPx()
        val column = (width - first - n * gap) / n
        val two = longest > column
        /** The last name stands in the upper line, where it may reach as far to the left as the one before it leaves room. */
        fun upper(i: Int) = two && (n - 1 - i) % 2 == 0
        fun middle(i: Int) = first + gap + i * (column + gap) + column / 2
        val head = parts[0].measure(Constraints())
        val texts = ArrayList<Placeable>()
        val left = ArrayList<Int>()
        for (i in 0 until n) {
            val before = left.getOrNull(i - 2)?.let { it + texts[i - 2].width + 2 * gap } ?: 0
            texts += parts[1 + i].measure(Constraints(maxWidth = if (!two) column else if (i == n - 1) width - before else column * 2))
            left += (middle(i) - texts[i].width / 2).coerceIn(0, width - texts[i].width)
        }
        val line = maxOf(head.height, texts.maxOf { it.height })
        val stroke = 1.5.dp.roundToPx()
        val strokes = (0 until n).map { parts[1 + n + it].measure(if (upper(it)) Constraints.fixed(stroke, line) else Constraints.fixed(0, 0)) }
        layout(width, if (two) 2 * line else line) {
            head.place(0, if (two && (upper(0) || left[0] > head.width + gap)) line else 0)
            for (i in 0 until n) {
                texts[i].place(left[i], if (two && !upper(i)) line else 0)
                strokes[i].place(middle(i) - stroke / 2, line)
            }
        }
    }
}

@Composable
private fun RowScope.Number(text: String, ink: androidx.compose.ui.graphics.Color, bold: Boolean = false, gold: Boolean = false) = Box(
    Modifier.weight(1f).heightIn(min = 44.dp).then(if (gold) Modifier.background(Theme.accent, RoundedCornerShape(10.dp)) else Modifier), contentAlignment = Alignment.Center,
) { FitText(text, if (bold) Theme.number.copy(fontWeight = FontWeight.ExtraBold) else Theme.number, ink, Modifier.padding(horizontal = 3.dp)) }        // never close to the next one

/** One hand: what it asked for, who finished, why points were doubled, and the cards that were left. */
@Composable
private fun ColumnScope.HandDetail(s: GameState, index: Int, mySeat: Int) {
    // The cards that were left are only known for the hand that was finished last.
    val r = s.lastResult?.takeIf { index == s.players.first().handScores.size - 1 }
    val winner = r?.winnerSeat ?: s.players.filter { it.handScores.getOrNull(index) == 0 }.singleOrNull()?.id
    Txt(L("game.goal", L10n.contractPhrase(s.contracts[minOf(index, s.contracts.size - 1)])), Theme.bodyStrong, Theme.ink)
    if (winner != null) Txt(winnerText(s.players[winner], r, mySeat), Theme.headline, Theme.ink)
    r?.let { multiplierText(s, it) }?.let { GoldChip(it) }
    for (p in s.players) {
        val penalty = if (r != null && p.id != winner && !p.opened) s.config.notOpenedPenalty else 0
        val shape = RoundedCornerShape(M.radiusChip)
        Column(Modifier.fillMaxWidth().background(Theme.surface, shape).border(1.5.dp, Theme.line, shape).padding(M.m), verticalArrangement = Arrangement.spacedBy(6.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                FitText(nameOf(p, mySeat), Theme.bodyStrong, Theme.ink, Modifier.weight(1f), TextAlign.Start)
                Txt(L("common.points", p.handScores.getOrElse(index) { 0 } - penalty), Theme.number, Theme.ink, maxLines = 1)
            }
            if (penalty > 0) Txt(L("result.notOpened", penalty), Theme.label, Theme.warning, Modifier.fillMaxWidth(), TextAlign.End)
            val hand = r?.remainingHands?.getOrNull(p.id).orEmpty()
            val left = Solver.sortedByRank(hand).mapNotNull { id -> hand.find { it.id == id } }
            if (left.isNotEmpty()) {
                Txt(L("score.remaining"), Theme.label, Theme.inkSoft)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) { for (c in left) CardView(c, 52.dp) }
            }
        }
    }
}
