@file:OptIn(ExperimentalTestApi::class)

package com.amerikano.kut

import android.graphics.Bitmap
import androidx.activity.ComponentActivity
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.semantics.getOrNull
import androidx.compose.ui.test.ComposeUiTest
import androidx.compose.ui.test.DeviceConfigurationOverride
import androidx.compose.ui.test.ExperimentalTestApi
import androidx.compose.ui.test.SemanticsMatcher
import androidx.compose.ui.test.WindowInsets
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.click
import androidx.compose.ui.test.doubleClick
import androidx.compose.ui.test.getBoundsInRoot
import androidx.compose.ui.test.getUnclippedBoundsInRoot
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.isRoot
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.test.performTouchInput
import androidx.compose.ui.test.v2.runAndroidComposeUiTest
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import androidx.core.graphics.Insets
import androidx.core.view.WindowInsetsCompat
import com.amerikano.core.Action
import com.amerikano.core.Advisor
import com.amerikano.core.AwayTracker
import com.amerikano.core.Card
import com.amerikano.core.GameState
import com.amerikano.core.GroupKind
import com.amerikano.core.LobbyPolicy
import com.amerikano.core.Phase
import com.amerikano.core.Tutorial
import com.amerikano.core.afterTimeout
import com.amerikano.kut.demo.DemoScenes
import com.amerikano.kut.game.BANNER
import com.amerikano.kut.game.Coach
import com.amerikano.kut.game.CoachBanner
import com.amerikano.kut.game.FlightBoard
import com.amerikano.kut.game.GameScreen
import com.amerikano.kut.game.TutorialScreen
import com.amerikano.kut.game.felt
import com.amerikano.kut.game.tableScale
import com.amerikano.kut.online.Account
import com.amerikano.kut.online.AppUser
import com.amerikano.kut.online.Backend
import com.amerikano.kut.online.Blocked
import com.amerikano.kut.online.Lobby
import com.amerikano.kut.online.Room
import com.amerikano.kut.online.Seat
import com.amerikano.kut.online.TableMemory
import com.amerikano.kut.screens.App
import com.amerikano.kut.screens.DeleteAccountScreen
import com.amerikano.kut.screens.LobbyScreen
import com.amerikano.kut.screens.Nav
import com.amerikano.kut.screens.NewGameScreen
import com.amerikano.kut.screens.OnlineScreen
import com.amerikano.kut.screens.RulesScreen
import com.amerikano.kut.screens.SettingsScreen
import com.amerikano.kut.session.Clock
import com.amerikano.kut.session.CoachMessage
import com.amerikano.kut.session.GameSession
import com.amerikano.kut.session.GameStore
import com.amerikano.kut.session.HostSession
import com.amerikano.kut.session.Tone
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.text.L10nTable
import com.amerikano.kut.ui.AppScale
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.OverlayHost
import com.amerikano.kut.ui.fingerHeight
import com.amerikano.kut.ui.onCutText
import kotlin.coroutines.CoroutineContext
import kotlin.math.abs
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job

private fun says(text: String) = SemanticsMatcher("says '$text'") { node ->
    val words = node.config.getOrNull(SemanticsProperties.Text).orEmpty().map { it.text } + node.config.getOrNull(SemanticsProperties.ContentDescription).orEmpty()
    words.any { text in it }
}

private fun ComposeUiTest.buttons(text: String) = onAllNodes(hasClickAction() and says(text))

/** Her cards say only their name; a group on the table can hold the same card and says all of its cards. */
private fun isCard(name: String) = SemanticsMatcher("is the card '$name'") { node ->
    (node.config.getOrNull(SemanticsProperties.ContentDescription).orEmpty()).any { it == name }
}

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
    mainClock.autoAdvance = true                                     // rolling needs a clock that runs
    buttons(text)[0].performScrollTo()
    mainClock.autoAdvance = false
    pass(300)
}

/** Puts a finger on it (`twice`: like somebody who taps everything twice, as with a mouse). What she is asked to press has to be in
 *  sight and high enough for a finger. */
fun ComposeUiTest.touch(text: String, twice: Boolean = false) {
    check(offers(text)) { "no button '$text'" }
    val seen = buttons(text)[0].getBoundsInRoot()
    check(seen.bottom - seen.top > 40.dp) { "the button '$text' is only ${seen.bottom - seen.top} high" }
    buttons(text)[0].performTouchInput { if (twice) doubleClick(center) else click(center) }
    pass(200)
}

/** Puts a finger on a card of hers: near the upper left corner, the part that the next card does not cover. */
fun ComposeUiTest.touch(card: Card, twice: Boolean = false) {
    val all = onAllNodes(hasClickAction() and isCard(L10n.cardName(card)))
    check(all.fetchSemanticsNodes().isNotEmpty()) { "she has no '${L10n.cardName(card)}'" }
    all[0].performTouchInput { Offset(width * 0.15f, height * 0.2f).let { if (twice) doubleClick(it) else click(it) } }
    pass(200)
}

/** Can all of it be seen? No: it is not there, or (partly) further up or down on a page that rolls. */
fun ComposeUiTest.wholeInSight(text: String): Boolean = inSight(says(text)).firstOrNull() == true

/** The same for everything of this kind on the page. */
private fun ComposeUiTest.inSight(kind: SemanticsMatcher): List<Boolean> {
    val all = onAllNodes(kind)
    return all.fetchSemanticsNodes().indices.map {
        val seen = all[it].getBoundsInRoot()
        val whole = all[it].getUnclippedBoundsInRoot()
        abs((seen.bottom - seen.top - (whole.bottom - whole.top)).value) < 1f
    }
}

/** After a hand everybody's points have to be in sight. With large letters on a small phone the list may roll, but hers are there. */
private fun ComposeUiTest.pointsOf(players: Int) {
    val points = says("${L("score.total")} ")
    val rows = inSight(points)
    check(rows.size == players) { "the points of ${rows.size} instead of $players players" }
    if (density.fontScale <= 1f) check(rows.all { it }) { "only ${rows.count { it }} of $players players are in sight" }
    check(inSight(points and says("${L("common.you")}, ")).single()) { "her own points are not in sight" }
}

/** A card she holds in the lesson. */
fun lessonCard(rank: Int): Card = Tutorial.lessonState("", emptyList()).players[0].hand.first { it.rank == rank }

/** A place in the app, and what has to be pressed to get there. `rest`: milliseconds until everything stands still. */
class Scene(val name: String, val show: @Composable () -> Unit, val rest: Long = 1_500, val act: ComposeUiTest.() -> Unit = {})

/**
 * Goes to every scene and takes a picture of it. Whatever goes wrong on the way is noted with the name of the scene:
 * a text that is cut off, a button that is not there, and what `inspect` finds.
 */
fun photograph(scenes: List<Scene>, complaints: MutableCollection<String>, bars: Pair<Int, Int> = 24 to 24, inspect: ComposeUiTest.() -> List<String> = { emptyList() }, keep: (String, Bitmap) -> Unit) =
    runAndroidComposeUiTest<ComponentActivity> {
        var scene by mutableStateOf(scenes.first())
        var name = ""
        onCutText = { complaints += "$name: the text $it" }
        mainClock.autoAdvance = false
        setContent {
            val around = with(LocalDensity.current) {
                WindowInsetsCompat.Builder().setInsets(WindowInsetsCompat.Type.statusBars(), Insets.of(0, bars.first.dp.roundToPx(), 0, 0))
                    .setInsets(WindowInsetsCompat.Type.navigationBars(), Insets.of(0, 0, 0, bars.second.dp.roundToPx())).build()
            }
            DeviceConfigurationOverride(DeviceConfigurationOverride.WindowInsets(around)) { AppScale { key(scene) { OverlayHost { scene.show() } } } }
        }
        for (next in scenes) {
            name = next.name
            scene = next
            pass(2_500)
            try {
                next.act(this)
                pass(next.rest)
                complaints += inspect().map { "$name: $it" }
            } catch (e: IllegalStateException) { complaints += "$name: ${e.message}" } catch (e: AssertionError) { complaints += "$name: ${e.message}" }
            keep(name, onAllNodes(isRoot())[0].captureToImage().asAndroidBitmap())
        }
    }

/** Every screen of the app with prepared content, in the language that is set. */
class Scenes {
    private val her = if (L10n.turkish) "Hatice" else "Helen"
    private val demo = DemoScenes(her)
    /** A table of five, one of them with a long name. */
    private val five = DemoScenes(her, listOf("Ayşe", "Mehmet", "Zeynep", "Abdurrahman"))
    /** Nothing in a picture may move by itself: the computers never get their turn. */
    private val frozen get() = object : CoroutineScope { override val coroutineContext: CoroutineContext = Job().apply { cancel() } }

    private fun table(name: String, act: ComposeUiTest.() -> Unit = {}, rest: Long = 1_500, state: () -> GameState): Scene {
        val session by lazy { HostSession(state(), 0, scope = frozen) }
        return Scene(name, { GameScreen(session, {}, {}) }, rest, act)
    }

    /** A card on its way: `last` sends it off, the picture is taken in the middle of its flight. */
    private fun flight(name: String, vararg before: String, last: String, state: () -> GameState) =
        table(name, { before.forEach(::press); onAllNodes(hasClickAction() and says(last))[0].performSemanticsAction(SemanticsActions.OnClick) }, FlightBoard.duration / 2L, state)

    /** A seat at an online table in which nothing happens by itself. */
    private inner class OnlineTable(s: GameState) : GameSession(frozen) {
        override val isOnline get() = true
        override val roomCode get() = "K7M2P"
        init { state = s }
        fun timeRunsOut(key: String) { banner = CoachMessage(key, listOf(30), Tone.WARNING) }
        fun timeIsUp() { state = state!!.afterTimeout(0, AwayTracker()) }
        override fun submit(action: Action) {}
        override fun undo() {}
        override fun close() {}
        override fun answerClaim(take: Boolean) {}
    }

    /** Her time runs out, or has run out, after these taps. */
    private fun clock(name: String, vararg taps: String, state: () -> GameState, then: OnlineTable.() -> Unit): Scene {
        val session by lazy { OnlineTable(state()) }
        return Scene(name, { GameScreen(session, {}, {}) }) { taps.forEach(::press); runOnIdle { session.then() }; pass(1_500) }
    }

    /** Here the game is alive: it asks her about the thrown card and waits for the answer. */
    private fun asking(name: String) = Scene(name, {
        val scope = rememberCoroutineScope()
        GameScreen(remember { HostSession(demo.question(), 0, scope = scope) }, {}, {})
    }) { check(offers(L("claim.take"))) { "she is not asked" } }

    /** The lesson, played up to this step. `done`: and she has done what this step asks for. */
    private fun lesson(name: String, step: Int, done: Boolean = false) = Scene(name, { TutorialScreen {} }) {
        val toDo = mapOf(3 to L("game.drawDeck"), 4 to L("hand.autoArrange"), 6 to L("tray.put"))
        for (n in 1..step) {
            if (n < step || done) toDo[n]?.let { press(it) }
            if (n < step) press(L("common.next"))
        }
    }

    /** Everything the coach can say, each time with long words in it. */
    private fun sentences(): List<String> = L10nTable.tr.keys.filter { it.startsWith("coach.") || it in listOf("online.hostSilent", "online.awayBack", "online.timeEnds", "online.timeUp") }.sorted().map { key ->
        when (key) {
            "coach.claimAsk" -> L(key, "Abdurrahman", "10♠")
            "coach.otherTurn", "coach.turnDone" -> L(key, "Abdurrahman")
            "coach.openMissingOne" -> L(key, L10n.groupName(GroupKind.run, 7))
            "coach.missingToOpen", "coach.missingToFinish" -> L(key, 12)
            "online.timeEnds" -> L(key, 30)
            else -> if ("%" in L10n.string(key)) L(key, "10♠") else L(key)
        }
    } + (L("online.timeLeft", 30) + " — " + L("online.moreTime"))

    /** All these sentences in banners of the size they have at the table: a sentence that cannot be read in full is a complaint. */
    private fun coach(name: String) = Scene(name, {
        BoxWithConstraints(Modifier.fillMaxSize().felt().safeDrawingPadding()) {
            val phone = LocalDensity.current
            val scale = tableScale(maxWidth.value, maxHeight.value, phone.fontScale, fingerHeight().value)
            CompositionLocalProvider(LocalDensity provides Density(phone.density * scale, phone.fontScale)) {
                Column(Modifier.widthIn(max = 720.dp).verticalScroll(rememberScrollState()).padding(horizontal = M.gutter), verticalArrangement = Arrangement.spacedBy(M.s)) {
                    for (text in sentences()) CoachBanner(Coach(text, action = {}), myTurn = true, step = 1, Modifier.height((BANNER * phone.fontScale).dp))
                }
            }
        }
    })

    private fun guest() { online(); Account.continueAsGuest(her) }
    private fun member() { online(); Account.user = AppUser("me", her, isGuest = false) }
    /** With the owner's online service, as in the store, or without it, as after a fresh checkout. */
    private fun online(there: Boolean = true) { Backend.isConfigured = there; Backend.googleClientId = if (there) "somebody" else null }

    private fun lobby(quick: Boolean, host: Boolean, alone: Boolean = false): Lobby {
        val me = Seat("me", her, false)
        val friend = Seat("friend", if (!quick) "Abdurrahman" else if (L10n.turkish) "Ahmet" else "Alex", false)       // a long name must fit too
        val seats = if (alone) listOf(me) else if (host) listOf(me, friend) else listOf(friend, me)
        val room = Room("K7M2P", seats[0].uid!!, "lobby", quick, quick, if (quick) 4 else 5, seats, LobbyPolicy.quickConfig, createdAt = Clock.now(), hostSeenAt = Clock.now())
        return Lobby(room, AppUser("me", her, false), FakeNet(frozen).phone("me"), live = false).apply { if (quick) secondsLeft = 14 }
    }

    val shell = listOf(
        Scene("01-login", { online(); Account.user = null; App() }),
        Scene("01-login-offline", { online(false); Account.user = null; App() }),
        Scene("02-home", { guest(); GameStore.clear(); Nav.home(); App() }),
        Scene("03-home-continue", { guest(); GameStore.save(demo.table(), 0, emptyList()); Nav.home(); App() }),
        // With a saved game and an online table that is still open: as full as this screen can be.
        Scene("03-home-table", { member(); online(); GameStore.save(demo.table(), 0, emptyList()); Nav.home(); App() }) {
            TableMemory.phone.open = lobby(quick = false, host = false).room      // found when the page is already there
            pass(300)
            for (button in listOf("home.continue", "home.newGame", "home.backToTable", "home.howTo", "home.settings")) check(wholeInSight(L(button))) { "'${L(button)}' is not in sight" }
        },
        Scene("04-new-game", { NewGameScreen({}, {}) }),
        Scene("05-new-game-more", { NewGameScreen({}, {}) }) { press(L("newgame.advanced")) },
        Scene("06-rules", { RulesScreen {} }),
        Scene("07-settings", { remember { Blocked.clear() }; SettingsScreen {} }),
        Scene("08-name", { guest(); GameStore.clear(); Nav.home(); App() }) { press(L("home.rename")) },
        Scene("08-menu", { member(); GameStore.clear(); Nav.home(); App() }) { press(L("settings.account")) },
        lesson("09-tutorial", 1),
        lesson("10-tutorial-goal", 2),
        Scene("11-settings-blocked", { remember { Blocked.clear(); Blocked.add("somebody", "Abdurrahman") }; SettingsScreen {} }) { rollTo(L("settings.unblock")) },
        Scene("12-settings-end", { remember { Blocked.clear() }; SettingsScreen {} }) { rollTo(L("settings.terms")) },
        lesson("13-tutorial-draw", 3),
        lesson("13-tutorial-drawn", 3, done = true),
        lesson("14-tutorial-arrange", 4),
        lesson("14-tutorial-arranged", 4, done = true),
        lesson("15-tutorial-open", 5),
        lesson("16-tutorial-tray", 6),
        lesson("16-tutorial-tray-opened", 6, done = true),
        lesson("17-tutorial-throw", 7),
    )
    val online = listOf(
        Scene("40-online", { member(); OnlineScreen({}, {}) }),
        Scene("41-online-create", { member(); OnlineScreen({}, {}) }) { press(L("online.createRoom")) },
        Scene("42-lobby-quick", { LobbyScreen(lobby(quick = true, host = false), {}, {}) }),
        Scene("43-lobby-quick-host", { LobbyScreen(lobby(quick = true, host = true), {}, {}) }),
        Scene("44-lobby-friends", { LobbyScreen(lobby(quick = false, host = false), {}, {}) }),
        Scene("45-lobby-friends-host", { LobbyScreen(lobby(quick = false, host = true), {}, {}) }),
        Scene("45-lobby-close", { LobbyScreen(lobby(quick = false, host = true, alone = true), {}, {}) }) { press(L("common.back")) },
        Scene("46-delete", { member(); DeleteAccountScreen {} }),
        Scene("47-delete-verify", { member(); DeleteAccountScreen {} }) { press(L("account.delete")); press(L("account.deleteConfirm")) },
        Scene("48-online-guest", { guest(); OnlineScreen({}, {}) }),
    )
    private val thrown = demo.firstPlay().players[0].hand.maxBy { it.rank }
    val game = listOf(
        table("20-first-turn") { demo.firstTurn() },
        table("21-first-play") { demo.firstPlay() },
        table("21-first-wins") { demo.firstWins() },
        table("22-first-play-card", { press(L10n.cardName(thrown)) }) { demo.firstPlay() },
        flight("22-flight-draw", last = L("game.drawDeck")) { demo.firstTurn() },
        thrown.let { card -> flight("22-flight-throw", L10n.cardName(card), last = L("game.discardCard", card.label)) { demo.firstPlay() } },
        flight("22-flight-open", L("game.showOpening"), last = L("tray.put")) { demo.opening() },
        asking("23-question"),
        table("24-opening-ready") { demo.opening() },
        table("25-tray", { press(L("game.showOpening")) }) { demo.opening() },
        table("26-tray-empty", { press(L("game.arrangeMyself")) }) { demo.opening() },
        table("27-table") { demo.table() },
        table("28-table-hint", { press(L("hand.hint")) }) { demo.table() },
        table("29-new-group", { press(L("game.showNewGroup")) }) { demo.table() },
        table("30-arranged", { press(L("hand.autoArrange")) }) { demo.table() },
        table("31-result", { pointsOf(4) }) { demo.finishedHand() },
        table("31-won", rest = 0) { demo.wonHand() },                       // the suit signs are still falling
        table("32-game-over", { pointsOf(4) }) { demo.finishedGame() },
        table("32-five") { five.table(28uL) },
        table("32-five-result", { pointsOf(5) }) { five.finishedHand(1uL) },
        table("32-five-over", { pointsOf(5) }) { five.finishedGame(4uL) },
        table("32-five-scores", { press(L("game.help")); press(L("game.scoreboard")) }) { five.thirdHand(1uL) },
        table("32-three") { DemoScenes(her, listOf("Ayşe", "Mehmet")).table(1uL) },
        table("33-help", { press(L("game.help")) }) { demo.table() },
        // Online: her time runs out while the banner is covered by the tray or a panel, and the computer has thrown a card for her.
        clock("33-time-left", state = { demo.firstPlay() }) { timeRunsOut(GameSession.TIME_LEFT) },
        clock("33-time-tray", L("game.showOpening"), state = { demo.opening() }) { timeRunsOut(GameSession.TIME_LEFT) },
        clock("33-time-tray-ends", L("game.showOpening"), state = { demo.opening() }) { timeRunsOut(GameSession.TIME_ENDS) },
        clock("33-time-panel", L("game.help"), state = { demo.table() }) { timeRunsOut(GameSession.TIME_LEFT) },
        clock("33-time-up", state = { demo.table() }) { timeIsUp() },
        table("34-goal", { press(L("game.help")); press(L("game.helpThisHand")) }) { demo.opening() },
        table("35-scores", { press(L("game.help")); press(L("game.scoreboard")) }) { demo.thirdHand() },
        table("36-score-detail", { press(L("game.scoreboard")); press(L("score.hand", 2)) }) { demo.finishedHand() },
        table("36-score-detail-five", { press(L("game.scoreboard")); press(L("score.hand", 2)) }) { five.finishedHand(1uL) },
        // Her card fits a group in two ways: next to the joker or in its place.
        demo.table().let { s ->
            val card = s.players[0].hand.first { c -> s.melds.any { it.options(c, s.config).size > 1 } }
            table("37-where", { touch(card); press(L10n.cardName(s.melds.first { it.options(card, s.config).size > 1 }.cards[0])) }) { s }
        },
        table("37-late") { demo.late() },
        table("37-marked", { touch(demo.latePlay().run { players[0].hand.first { Advisor.legalTargets(this, 0, it.id).isNotEmpty() } }) }) { demo.latePlay() },
        // There is no room for so many whole cards on the table. A tap on it shows them.
        table("37-groups", { press(L("table.summary", demo.table().melds.size)) }) { demo.table().copy(phase = Phase.draw) },
        table("37-sort", { press(L("hand.sort")) }) { demo.firstTurn() },
        table("38-exit", { press(L("game.exit")) }) { demo.firstTurn() },
        coach("39-coach"),
    )
}
