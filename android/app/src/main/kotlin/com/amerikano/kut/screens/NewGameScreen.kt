package com.amerikano.kut.screens

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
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
import androidx.compose.ui.unit.dp
import com.amerikano.core.BotLevel
import com.amerikano.core.GameState
import com.amerikano.core.HandOrder
import com.amerikano.core.PlayerState
import com.amerikano.core.RuleConfig
import com.amerikano.core.RuleSets
import com.amerikano.kut.game.TutorialEnd
import com.amerikano.kut.game.TutorialScreen
import com.amerikano.kut.online.Account
import com.amerikano.kut.session.GameSession
import com.amerikano.kut.session.GameStore
import com.amerikano.kut.session.HostSession
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.AppButton
import com.amerikano.kut.ui.BigStepper
import com.amerikano.kut.ui.ButtonKind
import com.amerikano.kut.ui.ChoiceRow
import com.amerikano.kut.ui.Glyph
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.Overlay
import com.amerikano.kut.ui.ShellScreen
import com.amerikano.kut.ui.ShellSection
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.YesNoRow
import com.amerikano.kut.ui.panel

/** Against the computer: three short questions, all answered the way she answered them last time. */
@Composable
fun NewGameScreen(onBack: () -> Unit, onStart: (GameSession) -> Unit) {
    var players by remember { mutableIntStateOf(AppSettings.lastPlayerCount.takeIf { it in 3..5 } ?: 4) }
    var level by remember { mutableStateOf(AppSettings.lastBotLevel ?: if (AppSettings.hasSeenTutorial) BotLevel.normal else BotLevel.easy) }
    var config by remember { mutableStateOf(RuleConfig(handsToPlay = AppSettings.gameLength.takeIf { it > 0 })) }
    var tutorial by remember { mutableStateOf(false) }

    fun start() {
        AppSettings.lastPlayerCount = players
        AppSettings.lastBotLevel = level
        AppSettings.gameLength = config.handsToPlay ?: 0
        val names = listOf("Ayşe", "Mehmet", "Zeynep", "Kemal", "Elif").shuffled()
        val me = PlayerState(0, Account.user?.name ?: L("common.you"), Account.user?.uid, isBot = false)
        GameStore.clear()
        onStart(HostSession(GameState.new(listOf(me) + (1 until players).map { PlayerState(it, names[it - 1], isBot = true, botLevel = level) }, config), 0))
    }

    ShellScreen(L("newgame.title"), onBack, footer = {
        AppButton(L("newgame.start"), ButtonKind.PRIMARY) { if (AppSettings.hasSeenTutorial) start() else tutorial = true }
    }) {
        ShellSection(L("newgame.players")) { ChoiceRow((3..5).map { it to L("newgame.playerCount", it) }, players) { players = it } }
        ShellSection(L("newgame.level")) {
            ChoiceRow(listOf(BotLevel.easy to L("newgame.levelEasy"), BotLevel.normal to L("newgame.levelNormal"), BotLevel.hard to L("newgame.levelHard")), level) { level = it }
            Txt(L(when (level) { BotLevel.easy -> "newgame.levelEasyHint"; BotLevel.normal -> "newgame.levelNormalHint"; BotLevel.hard -> "newgame.levelHardHint" }), Theme.label, Theme.inkSoft)
        }
        ShellSection(L("newgame.length")) { GameLength(config) { config = it } }
        RuleOptions(config) { config = it }
    }
    // She asked for a game: skipping the practice hand, or finishing it and saying so, starts it.
    if (tutorial) Overlay { TutorialScreen { end -> tutorial = false; if (end != TutorialEnd.CLOSED) start() } }
}

/** A short game by default. One more hand can always be added at the end. */
@Composable
fun GameLength(config: RuleConfig, onChange: (RuleConfig) -> Unit) = ChoiceRow(
    listOf(4 to L("newgame.lengthShort", 4), 8 to L("newgame.lengthMedium", 8), 0 to L("newgame.lengthLong", RuleSets.find(config.ruleSetId).hands.size)), config.handsToPlay ?: 0,
) { onChange(config.copy(handsToPlay = it.takeIf { n -> n > 0 })) }

/** "More settings": folded away. Also used by the table for friends. What she unfolds rolls into sight, otherwise nothing seems to happen. */
@Composable
fun RuleOptions(config: RuleConfig, onChange: (RuleConfig) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val sight = remember { BringIntoViewRequester() }
    LaunchedEffect(open) { if (open) { withFrameNanos { }; sight.bringIntoView() } }
    Column(Modifier.bringIntoViewRequester(sight), verticalArrangement = Arrangement.spacedBy(M.l)) {
        AppButton(ButtonKind.QUIET, Modifier.fillMaxWidth(), onClick = { open = !open }) { ink ->
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.s)) {
                Txt(L("newgame.advanced"), Theme.button, ink)
                Glyph(if (open) Glyph.UP else Glyph.DOWN, 20.dp, ink)
            }
        }
        if (open) Column(Modifier.fillMaxWidth().panel().padding(M.l), verticalArrangement = Arrangement.spacedBy(M.l)) {
            Question(L("newgame.handList")) { ChoiceRow(RuleSets.all.map { it.id to L10n.ruleSetName(it.id) }, config.ruleSetId, vertical = true) { onChange(config.copy(ruleSetId = it)) } }
            Question(L("newgame.handOrder")) {
                ChoiceRow(listOf(HandOrder.sequential to L("newgame.orderSequential"), HandOrder.random to L("newgame.orderRandom")), config.handOrder) { onChange(config.copy(handOrder = it)) }
            }
            val limit = config.outOfTurnPickLimit
            BigStepper(L("newgame.claimLimit"), "$limit", limit > 0, limit < 5, { onChange(config.copy(outOfTurnPickLimit = limit - 1)) }, { onChange(config.copy(outOfTurnPickLimit = limit + 1)) })
            YesNoRow(L("newgame.claimExtra"), config.outOfTurnPickExtraCard) { onChange(config.copy(outOfTurnPickExtraCard = it)) }
            YesNoRow(L("newgame.newGroups"), config.newGroupsAfterOpening) { onChange(config.copy(newGroupsAfterOpening = it)) }
            val penalty = config.notOpenedPenalty
            BigStepper(L("newgame.notOpenedPenalty"), L("common.points", penalty), penalty > 0, penalty < 200, { onChange(config.copy(notOpenedPenalty = penalty - 50)) }, { onChange(config.copy(notOpenedPenalty = penalty + 50)) })
        }
    }
}

@Composable
private fun Question(title: String, answers: @Composable () -> Unit) = Column(verticalArrangement = Arrangement.spacedBy(M.s)) {
    Txt(title, Theme.bodyStrong, Theme.ink)
    answers()
}
