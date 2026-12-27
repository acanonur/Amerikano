package com.amerikano.kut.screens

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.width
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.amerikano.core.Card
import com.amerikano.core.Suit
import com.amerikano.kut.BuildConfig
import com.amerikano.kut.game.TutorialEnd
import com.amerikano.kut.game.TutorialScreen
import com.amerikano.kut.online.Account
import com.amerikano.kut.online.Blocked
import com.amerikano.kut.session.Feedback
import com.amerikano.kut.session.Sound
import com.amerikano.kut.settings.AppLanguage
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.settings.CardScale
import com.amerikano.kut.settings.GameSpeed
import com.amerikano.kut.text.L
import com.amerikano.kut.ui.AppButton
import com.amerikano.kut.ui.ButtonKind
import com.amerikano.kut.ui.CardView
import com.amerikano.kut.ui.ChoiceRow
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.Overlay
import com.amerikano.kut.ui.ShellScreen
import com.amerikano.kut.ui.ShellSection
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.YesNo

private val samples = listOf(Card(1001, Suit.SPADES, 1), Card(1002, Suit.HEARTS, 13), Card(1003, Suit.CLUBS, 7), Card(1004, Suit.DIAMONDS, 10))

@Composable
fun SettingsScreen(onBack: () -> Unit) {
    val links = LocalUriHandler.current
    var over by remember { mutableStateOf<Guide?>(null) }
    ShellScreen(L("settings.title"), onBack) {
        ShellSection(L("settings.cardSize")) {
            ChoiceRow(CardScale.entries.map { it to L(it.titleKey) }, AppSettings.cardScale) { AppSettings.cardScale = it }
            Row(horizontalArrangement = Arrangement.spacedBy(M.m)) { for (c in listOf(samples[1], Card(1005, Suit.SPADES, 12))) CardView(c, AppSettings.cardScale.hand, spoken = false) }
        }
        ShellSection(L("settings.fourColor")) {
            YesNo(AppSettings.fourColorDeck) { AppSettings.fourColorDeck = it }
            Row(horizontalArrangement = Arrangement.spacedBy(M.s)) { for (c in samples) CardView(c, 64.dp, spoken = false) }
            Note(L("settings.fourColorDetail"))
        }
        ShellSection(L("settings.speed")) {
            ChoiceRow(listOf(GameSpeed.slow to L("settings.speedSlow"), GameSpeed.normal to L("settings.speedNormal"), GameSpeed.fast to L("settings.speedFast")), AppSettings.gameSpeed) { AppSettings.gameSpeed = it }
            if (AppSettings.gameSpeed == GameSpeed.slow) Note(L("settings.speedSlowDetail"))
        }
        ShellSection(L("settings.askCards")) {
            ChoiceRow(listOf(false to L("settings.askUseful"), true to L("settings.askAlways")), AppSettings.askEveryCard) { AppSettings.askEveryCard = it }
            Note(L("settings.askDetail"))
        }
        ShellSection(L("settings.language")) {
            ChoiceRow(listOf(AppLanguage.system to L("settings.languageSystem"), AppLanguage.tr to "Türkçe", AppLanguage.en to "English"), AppSettings.language, onChange = AppSettings::choose)
        }
        // Switching something on also shows what it does.
        ShellSection(L("settings.sound")) { YesNo(AppSettings.soundOn) { AppSettings.soundOn = it; Sound.PLACE.play() } }
        ShellSection(L("settings.haptics")) { YesNo(AppSettings.hapticsOn) { AppSettings.hapticsOn = it; Feedback.tap() } }
        // People she has reported. Only there when there is somebody to unblock.
        if (Blocked.people.isNotEmpty()) ShellSection(L("settings.blocked")) {
            Note(L("settings.blockedDetail"))
            for ((uid, name) in Blocked.people.entries.sortedBy { it.value }) Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.m)) {
                FitText(name, Theme.bodyStrong, Theme.ink, Modifier.weight(1f), TextAlign.Start, least = 0.6f)
                AppButton(L("settings.unblock"), ButtonKind.QUIET, Modifier.width(176.dp)) { Blocked.remove(uid) }
            }
        }
        // Only people with an online account have something to delete (guests keep a name on this phone only).
        Account.user?.takeIf { !it.isGuest }?.let { user ->
            ShellSection(L("settings.account")) {
                Note(L("settings.signedInAs", user.name))
                AppButton(L("account.delete"), ButtonKind.DESTRUCTIVE) { Nav.open(Page.DELETE_ACCOUNT) }
            }
        }
        Column(verticalArrangement = Arrangement.spacedBy(M.m)) {
            AppButton(L("settings.tutorialAgain"), ButtonKind.SECONDARY) { over = Guide.TUTORIAL }
            AppButton(L("settings.rules"), ButtonKind.SECONDARY) { over = Guide.RULES }
            AppButton(L("settings.terms"), ButtonKind.SECONDARY) { runCatching { links.openUri(Links.TERMS) } }
            AppButton(L("settings.privacy"), ButtonKind.SECONDARY) { runCatching { links.openUri(Links.PRIVACY) } }
            AppButton(L("settings.support"), ButtonKind.SECONDARY) { runCatching { links.openUri(Links.SUPPORT) } }
        }
        Column(Modifier.fillMaxWidth(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(M.xs)) {
            Txt(L("home.fairness"), Theme.body, Theme.inkSoft, align = TextAlign.Center)
            Txt(L("settings.version", BuildConfig.VERSION_NAME), Theme.body, Theme.inkSoft)
        }
    }
    Guides(over) { over = null }
}

@Composable
private fun Note(text: String) = Txt(text, Theme.body, Theme.inkSoft)

enum class Guide { TUTORIAL, RULES }

/** The practice hand and the rules lie over the page they were opened from. */
@Composable
private fun Guides(guide: Guide?, onClose: () -> Unit) {
    when (guide) {
        null -> {}
        Guide.RULES -> Overlay { BackHandler(onBack = onClose); RulesScreen(onClose) }
        Guide.TUTORIAL -> Overlay { TutorialScreen { end -> onClose(); if (end == TutorialEnd.START_REAL) Nav.newGame() } }
    }
}

/** "How to play" on the first page. */
@Composable
fun HowToScreen(onBack: () -> Unit) {
    var over by remember { mutableStateOf<Guide?>(null) }
    ShellScreen(L("tutorial.title"), onBack) {
        AppButton(L("tutorial.start"), ButtonKind.PRIMARY) { over = Guide.TUTORIAL }
        AppButton(L("rules.title"), ButtonKind.SECONDARY) { over = Guide.RULES }
    }
    Guides(over) { over = null }
}
