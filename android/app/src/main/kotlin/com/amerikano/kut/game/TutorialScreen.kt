package com.amerikano.kut.game

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.geometry.RoundRect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathFillType
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.semantics.LiveRegionMode
import androidx.compose.ui.semantics.liveRegion
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.traversalIndex
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.dp
import com.amerikano.core.Action
import com.amerikano.core.Card
import com.amerikano.core.Meld
import com.amerikano.core.Phase
import com.amerikano.core.Solver
import com.amerikano.core.Tutorial
import com.amerikano.core.applying
import com.amerikano.kut.session.Feedback
import com.amerikano.kut.session.Sound
import com.amerikano.kut.session.Tone
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.AppButton
import com.amerikano.kut.ui.ButtonKind
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.Logo
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.MeldView
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.catchTouches
import kotlinx.coroutines.CoroutineScope

enum class TutorialEnd { SKIPPED, START_REAL, CLOSED }

private enum class Aim { GOAL, PILES, TRAY, BANNER, BUTTON, HAND }

private const val STEPS = 7
/** These steps only show something. Without a way forward from the start she would see nothing but "skip the lesson". */
private val JUST_LOOKING = setOf(1, 2, 5)
/** In these she does something, and then a sentence says what came of it. */
private val DOING = setOf(3, 4, 6)

/** One real hand with prepared cards, one idea per step. Every step waits for her; nothing plays by itself. */
private class Lesson(scope: CoroutineScope) {
    var game by mutableStateOf(Tutorial.lessonState(L("common.you"), listOf("Ayşe", "Mehmet", "Zeynep")))
        private set
    var step by mutableIntStateOf(1)
        private set
    /** She has done what this step asks for. */
    var done by mutableStateOf(false)
        private set
    var selected by mutableStateOf<Int?>(null)
        private set
    /** Her opening, once the cards are arranged. */
    var groups by mutableStateOf<List<List<Int>>>(emptyList())
        private set
    var trayOpen by mutableStateOf(false)
        private set
    var finished by mutableStateOf(false)
        private set
    private var dealt = false
    val hand = HandState(scope) { if (dealt && step == 1) done = true }
    val cards: List<Card> get() = game.players[0].hand
    val opened: Boolean get() = game.players[0].opened

    init { hand.reset(cards); dealt = true }

    fun tap(id: Int) {
        if (step != 1 && step != STEPS) return
        Feedback.tap()
        selected = if (selected == id) null else id
        if (step == 1) done = true
    }

    fun draw(action: Action) {
        if (step != 3 || done) return
        game = game.applying(action, 0)
        hand.sync(cards)
        Sound.SLIDE.play()
        done = true
    }

    fun arrange() {
        if (step != 4 || done) return
        groups = Solver.findOpening(cards, game.contract, game.config).orEmpty().map { g -> g.map { it.id } }
        hand.autoArrange(cards, game.contract, game.config)
        Sound.SLIDE.play()
        done = true
    }

    fun showTray() { if (step == 5) { Feedback.tap(); next() } }

    fun putDown() {
        if (step != 6 || done) return
        game = game.applying(Action.Open(groups, null), 0)
        trayOpen = false
        Sound.OPENED.play()
        done = true
    }

    fun discard() {
        val id = selected ?: return
        if (step != STEPS) return
        game = game.applying(Action.Discard(id), 0)
        Sound.PLACE.play()
        AppSettings.hasSeenTutorial = true
        finished = true
    }

    fun next() {
        if (step == 5) trayOpen = true
        selected = null
        done = false
        step += 1
    }
}

@Composable
fun TutorialScreen(onEnd: (TutorialEnd) -> Unit) {
    val scope = rememberCoroutineScope()
    val lesson = remember { Lesson(scope) }
    val places = remember { mutableStateMapOf<Aim, Rect>() }
    val skip = { AppSettings.hasSeenTutorial = true; onEnd(TutorialEnd.SKIPPED) }
    BackHandler { if (lesson.finished) onEnd(TutorialEnd.CLOSED) else skip() }
    WhiteClock()
    Box(Modifier.fillMaxSize().felt().catchTouches()) {
        if (lesson.finished) Finished(onEnd) else {
            BoxWithConstraints(Modifier.fillMaxSize().safeDrawingPadding(), contentAlignment = Alignment.TopCenter) {
                val density = LocalDensity.current
                // The most room is needed when her cards lie in three rows: she has arranged them.
                val scale = (maxHeight.value / (628f + 170f * density.fontScale)).coerceIn(0.6f, 1f)
                CompositionLocalProvider(LocalDensity provides Density(density.density * scale, density.fontScale)) {
                    LessonTable(lesson, minOf(maxWidth.value / scale, 560f)) { aim -> Modifier.onGloballyPositioned { places[aim] = it.boundsInRoot() } }
                }
            }
            Spotlight(
                // What to touch, and once she has done it, what came of it.
                when (lesson.step) {
                    1 -> listOf(Aim.HAND)
                    2 -> listOf(Aim.GOAL)
                    3 -> listOf(if (lesson.done) Aim.HAND else Aim.PILES)
                    4 -> listOf(if (lesson.done) Aim.HAND else Aim.BUTTON)
                    5 -> listOf(Aim.BANNER)
                    6 -> listOf(Aim.TRAY)
                    else -> listOf(Aim.HAND, Aim.BUTTON)
                }.mapNotNull { places[it] },
            ) { Bubble(lesson, skip) }
        }
    }
}

@Composable
private fun LessonTable(lesson: Lesson, width: Float, aim: (Aim) -> Modifier) {
    val s = lesson.game
    val inner = (width - 2 * M.gutter.value).dp
    val card = lesson.cards.firstOrNull { it.id == lesson.selected }
    // As at the real table: the tray takes the place of everything above her cards.
    val tray = lesson.trayOpen && !lesson.opened
    // At the top there is room for the golden frame around the first line, below the clock.
    Column(Modifier.widthIn(max = width.dp).fillMaxSize().padding(start = M.gutter, end = M.gutter, top = M.l, bottom = M.s), verticalArrangement = Arrangement.spacedBy(M.m)) {
        FitText(L("game.goal", L10n.contractPhrase(s.contract)), Theme.bodyStrong, Theme.onFelt, aim(Aim.GOAL).fillMaxWidth().heightIn(min = 36.dp), maxLines = 2, least = 0.8f)
        Box(Modifier.weight(1f).fillMaxWidth(), contentAlignment = Alignment.Center) {
            when {
                lesson.opened -> Groups(s.melds.filter { it.owner == 0 }, L("table.mine"), Theme.onFelt, aim(Aim.TRAY))
                tray -> Column(aim(Aim.TRAY).fillMaxWidth().background(Theme.surface, RoundedCornerShape(M.radiusPanel)).padding(M.m), verticalArrangement = Arrangement.spacedBy(M.s)) {
                    val hand = lesson.cards.associateBy { it.id }
                    Groups(lesson.groups.mapIndexedNotNull { i, ids -> Meld.make(ids.mapNotNull { hand[it] }, allowJokers = false, config = s.config, id = i) }, L("tray.title"), Theme.ink)
                    if (lesson.step == 6) AppButton(L("tray.put"), ButtonKind.READY, onClick = lesson::putDown)
                }
                lesson.step > 3 -> PileStrip(s.deck.size, s.discard.lastOrNull(), "", Modifier.height(76.dp))
                else -> Row(aim(Aim.PILES).height(190.dp), horizontalArrangement = Arrangement.spacedBy(M.s)) {
                    val canDraw = lesson.step == 3 && !lesson.done
                    val top = s.discard.lastOrNull()
                    PileTile(Card.hidden, L("game.drawDeck"), L("game.drawDeckCount", s.deck.size), Spot.Deck, Modifier.weight(1f), faceDown = true, gold = canDraw, onClick = { lesson.draw(Action.DrawDeck) })
                    PileTile(top, if (top == null) L("game.pileEmpty") else L("game.drawDiscard", top.label), null, Spot.Discard, Modifier.weight(1f), gold = canDraw && top != null, onClick = { lesson.draw(Action.DrawDiscard) })
                }
            }
        }
        val ready = lesson.groups.isNotEmpty() && !lesson.opened
        if (!tray) {
            val coach = when {
                lesson.opened -> Coach(if (card != null) L("coach.discardConfirm", card.label) else L("coach.discardPrompt"))
                // The banner is what step 5 is about.
                ready -> Coach(L("coach.openReady"), Tone.READY, action = if (lesson.step == 5) lesson::showTray else null)
                lesson.step > 3 || lesson.done && lesson.step == 3 -> Coach(L("coach.arrange"))
                else -> Coach(L("coach.yourTurnDraw"))
            }
            CoachBanner(coach, myTurn = true, step = if (lesson.step < 3 || lesson.step == 3 && !lesson.done) 0 else if (lesson.opened) 2 else 1, modifier = aim(Aim.BANNER).height((BANNER * LocalDensity.current.fontScale).dp))
            // The next button is always in the same place; what cannot be done yet is quiet, never faded.
            if (lesson.step == STEPS) AppButton(if (card != null) L("game.discardCard", card.label) else L("game.step.discard"), if (card != null) ButtonKind.PRIMARY else ButtonKind.QUIET, aim(Aim.BUTTON).fillMaxWidth(), height = M.buttonPrimary, onClick = lesson::discard)
            else AppButton(L("hand.autoArrange"), if (lesson.step == 4 && !lesson.done) ButtonKind.PRIMARY else ButtonKind.QUIET, aim(Aim.BUTTON).fillMaxWidth(), height = M.buttonPrimary, onClick = lesson::arrange)
        }
        // A place is kept free for the card she draws, so no other card moves. The drawn card gets a frame.
        HandView(
            lesson.cards, lesson.hand, lesson.cards.size + (if (s.phase == Phase.draw) 1 else 0), inner, 92.dp, aim(Aim.HAND), selected = lesson.selected,
            onTray = if (tray) lesson.groups.flatten().toSet() else emptySet(),
            hinted = if (lesson.step == 3 && lesson.done) setOf(lesson.cards.last().id) else emptySet(), onTap = lesson::tap,
        )
    }
}

@Composable
private fun Groups(melds: List<Meld>, title: String, ink: Color, modifier: Modifier = Modifier) = Column(modifier.fillMaxWidth(), verticalArrangement = Arrangement.spacedBy(M.s)) {
    Txt(title, Theme.bodyStrong, ink)
    FlowRow(horizontalArrangement = Arrangement.spacedBy(M.s), verticalArrangement = Arrangement.spacedBy(M.s)) { for (m in melds) MeldView(m, 56.dp) }
}

/** Everything is dark except the place this step is about; the text stands where there is room for it. */
@Composable
private fun Spotlight(targets: List<Rect>, bubble: @Composable () -> Unit) {
    var origin by remember { mutableStateOf(Offset.Zero) }
    var middle by remember { mutableStateOf(0f) }
    if (targets.isEmpty()) return
    val hole = targets.reduce { a, b -> Rect(minOf(a.left, b.left), minOf(a.top, b.top), maxOf(a.right, b.right), maxOf(a.bottom, b.bottom)) }
    Box(Modifier.fillMaxSize().onGloballyPositioned { origin = it.positionInRoot(); middle = it.size.height / 2f }) {
        Canvas(Modifier.fillMaxSize()) {
            val open = RoundRect(hole.translate(-origin).inflate(8.dp.toPx()), CornerRadius(22.dp.toPx()))
            drawPath(Path().apply { fillType = PathFillType.EvenOdd; addRect(Rect(Offset.Zero, size)); addRoundRect(open) }, Color.Black.copy(alpha = 0.66f))
            drawPath(Path().apply { addRoundRect(open) }, Theme.accent, style = Stroke(4.dp.toPx()))
        }
        Box(
            Modifier.fillMaxSize().safeDrawingPadding().padding(M.gutter, M.s),
            contentAlignment = if (hole.center.y - origin.y > middle) Alignment.TopCenter else Alignment.BottomCenter,
        ) { bubble() }
    }
}

@Composable
private fun Bubble(lesson: Lesson, onSkip: () -> Unit) {
    val shape = RoundedCornerShape(M.radiusPanel)
    Column(
        Modifier.widthIn(max = 528.dp).fillMaxWidth().semantics { traversalIndex = -1f }.background(Theme.surface, shape).border(3.dp, Theme.accent, shape).catchTouches().padding(M.l),
        verticalArrangement = Arrangement.spacedBy(M.m),
    ) {
        Txt("${lesson.step} / $STEPS", Theme.label, Theme.inkSoft)
        Txt(L(if (lesson.done && lesson.step in DOING) "tutorial.step${lesson.step}.done" else "tutorial.step${lesson.step}"), Theme.body, Theme.ink, Modifier.semantics { liveRegion = LiveRegionMode.Polite })
        if (lesson.step < STEPS && (lesson.done || lesson.step in JUST_LOOKING)) AppButton(L("common.next"), ButtonKind.PRIMARY, onClick = lesson::next)
        AppButton(L("common.skip"), ButtonKind.QUIET, onClick = onSkip)
    }
}

@Composable
private fun Finished(onEnd: (TutorialEnd) -> Unit) = Column(
    Modifier.fillMaxSize().background(Theme.canvas).safeDrawingPadding().padding(M.gutter, M.xl), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(M.xl),
) {
    Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(M.l, Alignment.CenterVertically)) {
        Logo(120.dp)
        Txt(L("tutorial.done"), Theme.display(), Theme.primary, align = TextAlign.Center)
        Txt(L("app.tagline"), Theme.body, Theme.inkSoft, align = TextAlign.Center)
    }
    Column(Modifier.widthIn(max = 520.dp), verticalArrangement = Arrangement.spacedBy(M.m)) {
        AppButton(L("tutorial.playReal"), ButtonKind.PRIMARY) { onEnd(TutorialEnd.START_REAL) }
        AppButton(L("common.close"), ButtonKind.QUIET) { onEnd(TutorialEnd.CLOSED) }
    }
}
