package com.amerikano.kut.game

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.amerikano.core.Card
import com.amerikano.core.Tray
import com.amerikano.core.TrayRules
import com.amerikano.kut.session.Feedback
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.AppButton
import com.amerikano.kut.ui.ButtonKind
import com.amerikano.kut.ui.CardSlot
import com.amerikano.kut.ui.CardView
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.Glyph
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.cardHeight
import com.amerikano.kut.ui.tappable

/**
 * The tray opens over the table while groups are put together (docs/DESIGN.md §4.5). What fits where is worked out in `Tray`
 * and `TrayRules` (core); here it is only shown, with all groups in sight at once.
 */
@Composable
fun TrayView(
    hand: List<Card>, rules: TrayRules, tray: Tray, width: Dp, cardW: Dp, notice: String?, modifier: Modifier = Modifier,
    onChange: (Tray) -> Unit, onHelp: () -> Unit, onOpen: (groups: List<List<Int>>, discard: Int?) -> Unit, onNotReady: (String) -> Unit, onClose: () -> Unit,
) {
    val check = rules.check(tray, hand)
    val half = (width - M.m * 2 - M.s) / 2
    Column(modifier.fillMaxWidth().background(Theme.surface, RoundedCornerShape(M.radiusTray)).padding(M.m), verticalArrangement = Arrangement.spacedBy(M.s)) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.s)) {
            Column(Modifier.weight(1f)) {
                FitText(L(if (rules.mode == TrayRules.Mode.newGroups) "tray.titleNewGroup" else "tray.title"), Theme.headline, Theme.ink,
                    Modifier.semantics { heading() }, TextAlign.Start)
                if (rules.mode == TrayRules.Mode.opening) FitText(L("tray.needed"), Theme.body, Theme.ink, align = TextAlign.Start)
            }
            AppButton(L("common.close"), ButtonKind.QUIET, Modifier.width(120.dp), onClick = onClose)
        }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()), verticalArrangement = Arrangement.spacedBy(M.m)) {
            if (rules.mode == TrayRules.Mode.opening)
                FlowRow(horizontalArrangement = Arrangement.spacedBy(6.dp), verticalArrangement = Arrangement.spacedBy(6.dp)) { for (need in check.needs) NeedChip(need) }
            else Txt(L(if (rules.mode == TrayRules.Mode.goOut) "tray.goOutRule" else "tray.newGroupRule"), Theme.body, Theme.ink)

            for (row in rowsOf(tray, half - PAD * 2, cardW)) Row(Modifier.height(IntrinsicSize.Max), horizontalArrangement = Arrangement.spacedBy(M.s)) {
                for (i in row) Plate(
                    i, tray, check.plates[i], hand, (if (row.size == 1) half * 2 + M.s else half) - PAD * 2, cardW, Modifier.weight(1f).fillMaxHeight(),
                    onSelect = { onChange(tray.select(i)) }, onCard = { Feedback.tap(); onChange(tray.tap(it, hand, rules)) },
                )
            }
            if (rules.mode == TrayRules.Mode.goOut) Column(plateLook(false), verticalArrangement = Arrangement.spacedBy(6.dp)) {
                Txt(L("tray.discardSlot"), Theme.label, Theme.onFelt)
                val rest = hand.firstOrNull { it.id == check.left.singleOrNull() }
                if (rest != null) CardView(rest, cardW) else CardSlot(cardW)
            }
            if (notice != null) Txt(notice, Theme.bodyStrong, Theme.warning)
            // The opening has a plate for every group from the start, and a card that fits nowhere opens a plate itself.
            if (rules.mode == TrayRules.Mode.goOut && !tray.hasEmptyPlate) AppButton(L("tray.newGroup"), ButtonKind.SECONDARY) { onChange(tray.addPlate()) }
        }
        val reason = if (check.ready) null else notReady(rules.mode, check)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.s)) {
            AppButton(L(if (rules.mode == TrayRules.Mode.goOut) "tray.finishHand" else "tray.put"), ButtonKind.READY, Modifier.weight(1f)) {
                if (reason == null) onOpen(tray.groups, if (rules.mode == TrayRules.Mode.goOut) check.left.firstOrNull() else null) else onNotReady(reason)
            }
            // Always in sight: they never scroll away.
            if (reason != null) AppButton(L("tray.help"), ButtonKind.QUIET, Modifier.width(138.dp), onClick = onHelp)
            else if (rules.mode == TrayRules.Mode.newGroups && !tray.hasEmptyPlate)
                AppButton(L("tray.newGroup"), ButtonKind.QUIET, Modifier.width(150.dp), height = M.buttonPrimary) { onChange(tray.addPlate()) }
        }
        if (reason != null) FitText(reason, Theme.body, Theme.warning, Modifier.fillMaxWidth(), TextAlign.Start, maxLines = 2, least = 0.8f)
    }
}

private val PAD = 10.dp

/** What is still missing before the tray can go to the table. */
private fun notReady(mode: TrayRules.Mode, check: TrayRules.Check): String = when (mode) {
    TrayRules.Mode.newGroups -> L("tray.newGroupRule")
    TrayRules.Mode.goOut -> L("tray.goOutRule")
    TrayRules.Mode.opening -> check.missing.joinToString(", ") { L10n.groupName(it.kind, it.size) }.let { if (it.isEmpty()) L("tray.invalid") else L("tray.cannotYet", it) }
}

/** Two plates in a row, as long as their cards can still be read there. */
private fun rowsOf(tray: Tray, room: Dp, cardW: Dp): List<List<Int>> {
    fun narrow(i: Int) = tray.plates.size > 1 && tray.plates[i].size.let { it < 2 || (room - cardW) / (it - 1) >= cardW * 0.34f }
    val rows = ArrayList<MutableList<Int>>()
    for (i in tray.plates.indices) {
        val last = rows.lastOrNull()
        if (last != null && last.size == 1 && narrow(i) && narrow(last[0])) last.add(i) else rows.add(mutableListOf(i))
    }
    return rows
}

/** A group of the contract: with a tick when it is there, otherwise only its outline. */
@Composable
private fun NeedChip(need: TrayRules.Need) {
    val done = need.cards.isNotEmpty()
    val name = L10n.groupName(need.kind, need.size)
    val ink = if (done) Color.White else Theme.ink
    val shape = RoundedCornerShape(50)
    Row(
        Modifier.clearAndSetSemantics { contentDescription = L(if (done) "tray.ok" else "tray.cannotYet", name) }
            .background(if (done) Theme.success else Theme.canvas, shape).border(2.dp, if (done) Theme.success else Theme.inkSoft, shape).padding(12.dp, 6.dp),
        verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        if (done) Glyph(Glyph.CHECK, 20.dp, ink) else Box(Modifier.size(18.dp).border(2.dp, ink, CircleShape))
        Txt(name, Theme.label, ink, maxLines = 1)
    }
}

private fun plateLook(active: Boolean, modifier: Modifier = Modifier): Modifier {
    val shape = RoundedCornerShape(16.dp)
    return modifier.fillMaxWidth().clip(shape).background(Theme.feltDeep).then(if (active) Modifier.border(5.dp, Theme.accent, shape) else Modifier)
}

@Composable
private fun Plate(
    i: Int, tray: Tray, status: TrayRules.Status, hand: List<Card>, room: Dp, cardW: Dp, modifier: Modifier, onSelect: () -> Unit, onCard: (Int) -> Unit,
) {
    val ids = tray.plates[i]
    val step = if (ids.size > 1) minOf(cardW * HandLayout.WIDEST, (room - cardW) / (ids.size - 1)) else 0.dp
    Column(plateLook(i == tray.active && tray.plates.size > 1, modifier).tappable(onClick = onSelect).padding(PAD), verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Txt(L("tray.groupN", i + 1), Theme.label, Theme.onFelt)
        if (ids.isEmpty()) CardSlot(cardW)
        else Box(Modifier.size(cardW + step * (ids.size - 1), cardHeight(cardW))) {
            ids.forEachIndexed { k, id -> hand.firstOrNull { it.id == id }?.let { CardView(it, cardW, Modifier.offset(x = step * k).tappable { onCard(id) }) } }
        }
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            if (status is TrayRules.Status.Complete) Glyph(Glyph.CHECK, 18.dp, Theme.onFelt)
            Txt(when (status) {
                TrayRules.Status.Empty -> L("tray.tapCards")
                TrayRules.Status.Unfinished -> L("tray.needMore")
                is TrayRules.Status.Complete -> L10n.groupName(status.kind, status.size)       // with the tick: short enough for one line in half a tray
                is TrayRules.Status.Impossible -> L("tray.invalid") + " — " + L(if (status.setLike) "tray.invalidSet" else "tray.invalidRun")
            }, Theme.label, Theme.onFelt)
        }
    }
}
