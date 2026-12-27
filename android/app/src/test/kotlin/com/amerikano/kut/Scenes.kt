@file:OptIn(ExperimentalTestApi::class)

package com.amerikano.kut

import androidx.compose.runtime.Composable
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.click
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import com.amerikano.core.GameState
import com.amerikano.core.LobbyPolicy
import com.amerikano.kut.demo.DemoScenes
import com.amerikano.kut.game.GameScreen
import com.amerikano.kut.game.TutorialScreen
import com.amerikano.kut.online.Account
import com.amerikano.kut.online.AppUser
import com.amerikano.kut.online.Backend
import com.amerikano.kut.online.Blocked
import com.amerikano.kut.online.Lobby
import com.amerikano.kut.online.Room
import com.amerikano.kut.online.Seat
import com.amerikano.kut.screens.App
import com.amerikano.kut.screens.DeleteAccountScreen
import com.amerikano.kut.screens.LobbyScreen
import com.amerikano.kut.screens.Nav
import com.amerikano.kut.screens.NewGameScreen
import com.amerikano.kut.screens.OnlineScreen
import com.amerikano.kut.screens.RulesScreen
import com.amerikano.kut.screens.SettingsScreen
import com.amerikano.kut.session.Clock
import com.amerikano.kut.session.GameStore
import com.amerikano.kut.session.HostSession
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlin.coroutines.CoroutineContext

private fun says(text: String) = SemanticsMatcher("says '$text'") { node ->
    val words = node.config.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text } + node.config.getOrNull(SemanticsProperties.ContentDescription).orEmpty()
    words.any { text in it }
}

private fun ComposeUiTest.buttons(text: String) = onAllNodes(hasClickAction() and says(text))

/** Is there something to press whose words (or spoken words) contain `text`? */
fun ComposeUiTest.offers(text: String): Boolean = buttons(text).fetchSemanticsNodes().isNotEmpty()

/** Lets time go by in small steps, so that whatever waits for something else gets its turn. */
fun ComposeUiTest.pass(ms: Long) {
    var left = ms
    while (left > 0) { waitForIdle(); mainClock.advanceTimeBy(minOf(left, 100)); left -= 100 }
    waitForIdle()
}

/** Presses it, wherever it is (also further down on a long page). */
fun ComposeUiTest.press(text: String) {
    check(offers(text)) { "no button '$text'" }
    buttons(text)[0].performSemanticsAction(SemanticsActions.OnClick)
    pass(1_500)
}

/** Rolls a long page until it can be seen. */
fun ComposeUiTest.rollTo(text: String) {
    check(offers(text)) { "no button '$text'" }
    buttons(text)[0].performScrollTo()
    pass(300)
}

/** Puts a finger on it. `corner`: near the upper left corner, the part of a card that the next card does not cover. */
fun ComposeUiTest.touch(text: String, corner: Boolean = false) {
    check(offers(text)) { "no button '$text'" }
    buttons(text)[0].performTouchInput { click(if (corner) Offset(width * 0.15f, height * 0.2f) else center) }
    pass(200)
}

/** A place in the app, and what has to be pressed to get there. */
class Scene(val name: String, val show: @Composable () -> Unit, val act: ComposeUiTest.() -> Unit = {})

/** Every screen of the app with prepared content, in the language that is set. */
class Scenes {
    private val her = if (L10n.turkish) "Hatice" else "Helen"
    private val demo = DemoScenes(her)
    /** Nothing in a picture may move by itself: the computers never get their turn. */
    private val frozen get() = object : CoroutineScope { override val coroutineContext: CoroutineContext = Job().apply { cancel() } }

    private fun table(name: String, act: ComposeUiTest.() -> Unit = {}, state: () -> GameState): Scene {
        val session by lazy { HostSession(state(), 0, scope = frozen) }
        return Scene(name, { GameScreen(session, {}, {}) }, act)
    }

    /** Here the game is alive: it asks her about the thrown card and waits for the answer. */
    private fun asking(name: String) = Scene(name, {
        val scope = rememberCoroutineScope()
        GameScreen(remember { HostSession(demo.question(), 0, scope = scope) }, {}, {})
    }) { check(offers(L("claim.take"))) { "she is not asked" } }

    private fun guest() { Account.continueAsGuest(her) }
    private fun member() { Account.user = AppUser("me", her, isGuest = false) }

    private fun lobby(quick: Boolean, host: Boolean): Lobby {
        val me = Seat("me", her, false)
        val friend = Seat("friend", if (L10n.turkish) "Ahmet" else "Alex", false)
        val seats = if (host) listOf(me, friend) else listOf(friend, me)
        val room = Room("K7M2P", seats[0].uid!!, "lobby", quick, quick, if (quick) 4 else 5, seats, LobbyPolicy.quickConfig, createdAt = Clock.now(), hostSeenAt = Clock.now())
        return Lobby(room, AppUser("me", her, false), FakeNet(frozen).phone("me"), live = false).apply { if (quick) secondsLeft = 14 }
    }

    val shell = listOf(
        Scene("01-login", { Account.user = null; App() }),
        Scene("02-home", { guest(); GameStore.clear(); Nav.home(); App() }),
        Scene("03-home-continue", { guest(); GameStore.save(demo.table(), 0, emptyList()); Nav.home(); App() }),
        Scene("04-new-game", { NewGameScreen({}, {}) }),
        Scene("05-new-game-more", { NewGameScreen({}, {}) }) { press(L("newgame.advanced")) },
        Scene("06-rules", { RulesScreen {} }),
        Scene("07-settings", { remember { Blocked.clear() }; SettingsScreen {} }),
        Scene("08-menu", { guest(); Nav.home(); App() }) { press(L("home.rename")) },
        Scene("09-tutorial", { TutorialScreen {} }),
        Scene("10-tutorial-goal", { TutorialScreen {} }) { press("7"); press(L("common.next")) },
        Scene("11-settings-blocked", { remember { Blocked.clear(); Blocked.add("somebody", "Kemal") }; SettingsScreen {} }) { rollTo(L("settings.unblock")) },
        Scene("12-settings-end", { remember { Blocked.clear() }; SettingsScreen {} }) { rollTo(L("settings.terms")) },
    )
    val online = listOf(
        Scene("40-online", { member(); Backend.isConfigured = true; OnlineScreen({}, {}) }),
        Scene("41-online-create", { member(); OnlineScreen({}, {}) }) { press(L("online.createRoom")) },
        Scene("42-lobby-quick", { LobbyScreen(lobby(quick = true, host = false), {}, {}) }),
        Scene("43-lobby-quick-host", { LobbyScreen(lobby(quick = true, host = true), {}, {}) }),
        Scene("44-lobby-friends", { LobbyScreen(lobby(quick = false, host = false), {}, {}) }),
        Scene("45-lobby-friends-host", { LobbyScreen(lobby(quick = false, host = true), {}, {}) }),
        Scene("46-delete", { member(); DeleteAccountScreen {} }),
        Scene("47-delete-verify", { member(); DeleteAccountScreen {} }) { press(L("account.delete")); press(L("account.deleteConfirm")) },
        Scene("48-online-guest", { guest(); OnlineScreen({}, {}) }),
    )
    val game = listOf(
        table("20-first-turn") { demo.firstTurn() },
        table("21-first-play") { demo.firstPlay() },
        table("22-first-play-card", { press("10") }) { demo.firstPlay() },
        asking("23-question"),
        table("24-opening-ready") { demo.opening() },
        table("25-tray", { press(L("game.showOpening")) }) { demo.opening() },
        table("26-tray-empty", { press(L("game.arrangeMyself")) }) { demo.opening() },
        table("27-table") { demo.table() },
        table("28-table-hint", { press(L("hand.hint")) }) { demo.table() },
        table("29-new-group", { press(L("game.showNewGroup")) }) { demo.table() },
        table("30-arranged", { press(L("hand.autoArrange")) }) { demo.table() },
        table("31-result") { demo.finishedHand() },
        table("32-game-over") { demo.finishedGame() },
        table("33-help", { press(L("game.help")) }) { demo.table() },
        table("34-goal", { press(L("game.help")); press(L("game.helpThisHand")) }) { demo.opening() },
        table("35-scores", { press(L("game.help")); press(L("game.scoreboard")) }) { demo.finishedHand().let { s -> s.copy(phase = com.amerikano.core.Phase.play) } },
        table("36-score-detail", { press(L("game.scoreboard")); press(L("score.hand", 2)) }) { demo.finishedHand() },
        table("37-sort", { press(L("hand.sort")) }) { demo.firstTurn() },
        table("38-exit", { press(L("game.exit")) }) { demo.firstTurn() },
    )
}
