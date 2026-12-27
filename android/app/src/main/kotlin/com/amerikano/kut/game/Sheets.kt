package com.amerikano.kut.game

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.amerikano.core.Advisor
import com.amerikano.core.GameState
import com.amerikano.core.LayOffOption
import com.amerikano.core.PlayerState
import com.amerikano.kut.screens.RulesScreen
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.AppButton
import com.amerikano.kut.ui.AppDialog
import com.amerikano.kut.ui.ButtonKind
import com.amerikano.kut.ui.CardChip
import com.amerikano.kut.ui.Glyph
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.MeldView
import com.amerikano.kut.ui.Overlay
import com.amerikano.kut.ui.Hurry
import com.amerikano.kut.ui.SheetPanel
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.tappable

/** Everything that opens over the table. */
@Composable
fun TableSheets(table: TableState, s: GameState, onExit: () -> Unit) {
    val close = { table.sheet = null }
    val session = table.session
    val hurry = table.hurry()?.let { Hurry(it, close) }
    when (val sheet = table.sheet) {
        null -> {}
        Sheet.Exit -> AppDialog(L("game.exitTitle"), L(if (!session.isOnline) "game.exitBody" else if (session.isHost) "game.exitBodyHost" else "game.exitBodyGuest"), close) {
            AppButton(L("game.exitStay"), ButtonKind.SECONDARY, onClick = close)
            AppButton(L("game.exit"), if (session.isOnline) ButtonKind.DANGER else ButtonKind.PRIMARY, onClick = onExit)
        }
        Sheet.Sort -> AppDialog(L("hand.sort"), onDismiss = close) {
            AppButton(L("hand.sortByRank"), ButtonKind.SECONDARY) { close(); table.sort(byRank = true) }
            AppButton(L("hand.sortBySuit"), ButtonKind.SECONDARY) { close(); table.sort(byRank = false) }
            AppButton(L("common.cancel"), ButtonKind.QUIET, onClick = close)
        }
        Sheet.Help -> SheetPanel(L("game.help"), close, hurry = hurry) {
            fun go(to: Sheet) = { table.sheet = to }
            AppButton(L("game.helpThisHand"), ButtonKind.SECONDARY, onClick = go(Sheet.Goal))
            AppButton(L("game.scoreboard"), ButtonKind.SECONDARY, onClick = go(Sheet.Scores))
            AppButton(L("game.helpHowTo"), ButtonKind.SECONDARY, onClick = go(Sheet.Rules))
            // At a table with other people (maybe strangers) a player can be reported from here as well as from the lobby.
            if (session.canReport) AppButton(L("game.reportPlayer"), ButtonKind.SECONDARY, onClick = go(Sheet.Report))
            AppButton(L("game.helpTutorial"), ButtonKind.SECONDARY, onClick = go(Sheet.Tutorial))
        }
        Sheet.Goal -> SheetPanel(L("game.helpThisHand"), close, hurry = hurry) { Goal(s, table.seat) }
        Sheet.Scores -> ScoreSheet(s, table.seat, close, hurry)
        Sheet.Table -> SheetPanel(L("table.title"), close, dark = true, hurry = hurry) {
            Melds(s, table.seat, table.targets(s).mapTo(HashSet()) { it.meld }, 320.dp, table.selected) { if (table.selected != null) { close(); table.tapGroup(it) } }
        }
        Sheet.Rules -> Overlay { BackHandler(onBack = close); RulesScreen(close) }
        // The tutorial runs on a deal of its own; the game is never touched.
        Sheet.Tutorial -> Overlay { TutorialScreen { close() } }
        Sheet.Report -> ReportFlow(s.players.filter { it.id != table.seat && !it.isBot && it.uid != null }, { session.report(it.id) }, close)
        is Sheet.LayOff -> SheetPanel(L("table.frontOrBack"), close, dark = true, hurry = hurry) {
            for (option in sheet.options) LayOffChoice(sheet, option) { table.layOff(sheet.card, sheet.meld, option) }
        }
    }
}

/** Two pictures first, words second: how the group looks afterwards. */
@Composable
private fun LayOffChoice(sheet: Sheet.LayOff, option: LayOffOption, onPick: () -> Unit) = Column(
    Modifier.fillMaxWidth().clip(RoundedCornerShape(M.radiusPanel)).background(Theme.accent).tappable(onClick = onPick).padding(M.m),
    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(8.dp),
) {
    MeldView(sheet.meld.applying(option, sheet.card).first, 56.dp, showCaption = false, maxWidth = 300.dp)
    Txt(L(when (option) { LayOffOption.RunLow -> "table.toFront"; is LayOffOption.Swap -> "table.swapJoker"; else -> "table.toBack" }), Theme.buttonLarge, Theme.onAccent, align = TextAlign.Center)
}

/** What this hand asks for, and what she has of it. */
@Composable
private fun ColumnScope.Goal(s: GameState, seat: Int) {
    val hand = s.players[seat].hand.associateBy { it.id }
    Txt(L("game.goal", L10n.contractPhrase(s.contract)), Theme.headline, Theme.ink)
    L10n.contractRule(s.contract)?.let { Txt(it, Theme.body, Theme.ink) }
    for (item in Advisor.contractProgress(s, seat)) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.m)) {
        val color = if (item.satisfied) Theme.success else Theme.warning
        Box(Modifier.size(34.dp).background(color, CircleShape), contentAlignment = Alignment.Center) { Glyph(if (item.satisfied) Glyph.CHECK else Glyph.CLOSE, 20.dp, Color.White) }
        Column(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(4.dp)) {
            val name = L10n.groupName(item.kind, item.size)
            Txt(if (item.satisfied) L("tray.ok", name) else name, Theme.bodyStrong, color)
            val cards = item.cardIDs.mapNotNull { hand[it] }
            if (item.satisfied && cards.isNotEmpty()) FlowRow(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) { for (c in cards) CardChip(c) }
            else if (!item.satisfied && item.size - item.have == 1) Txt(L("group.missingOne"), Theme.body, Theme.warning)
        }
    }
}

/** "Report a player": asks once before anything is sent, and says thank you afterwards. */
@Composable
fun ReportFlow(players: List<PlayerState>, onReport: (PlayerState) -> Unit, onClose: () -> Unit) {
    var target by remember { mutableStateOf(players.singleOrNull()) }
    var thanks by remember { mutableStateOf(false) }
    val p = target
    if (thanks) AppDialog(L("report.thanksTitle"), L("report.thanksBody"), onClose) { AppButton(L("common.ok"), ButtonKind.PRIMARY, onClick = onClose) }
    else if (p != null) AppDialog(L("report.title"), L("report.body", p.name), onClose) {
        AppButton(L("report.confirm"), ButtonKind.DANGER) { onReport(p); thanks = true }
        AppButton(L("common.cancel"), ButtonKind.QUIET, onClick = onClose)
    }
    else AppDialog(L("game.reportPlayer"), L(if (players.isEmpty()) "game.reportNobody" else "game.reportWho"), onClose) {
        for (q in players) AppButton(q.name, ButtonKind.SECONDARY) { target = q }
        AppButton(L("common.close"), ButtonKind.QUIET, onClick = onClose)
    }
}
