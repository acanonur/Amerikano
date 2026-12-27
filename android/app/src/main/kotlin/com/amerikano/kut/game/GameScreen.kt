package com.amerikano.kut.game

import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedVisibility
import androidx.compose.animation.ExitTransition
import androidx.compose.animation.fadeIn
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
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.relocation.BringIntoViewRequester
import androidx.compose.foundation.relocation.bringIntoViewRequester
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.key
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Density
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.amerikano.core.Action
import com.amerikano.core.Card
import com.amerikano.core.GameState
import com.amerikano.core.Meld
import com.amerikano.core.Move
import com.amerikano.core.Phase
import com.amerikano.core.PlayerState
import com.amerikano.core.cardsToDraw
import com.amerikano.kut.session.Feedback
import com.amerikano.kut.session.GameSession
import com.amerikano.kut.session.TableProblem
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.AppButton
import com.amerikano.kut.ui.ButtonKind
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.Glyph
import com.amerikano.kut.ui.LocalReduceMotion
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.MeldView
import com.amerikano.kut.ui.Message
import com.amerikano.kut.ui.Settling
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt
import com.amerikano.kut.ui.anim
import com.amerikano.kut.ui.catchTouches
import com.amerikano.kut.ui.fingerHeight
import com.amerikano.kut.ui.quietHeight
import com.amerikano.kut.ui.scrim
import com.amerikano.kut.ui.tappable
import kotlin.math.roundToInt

private const val MAX_WIDTH = 720f
/** "This hand: …" and the code of the table, for letters of normal size. */
private const val GOAL = 28f
private const val CODE = 22f
internal const val BANNER = 104f
/** The two piles while somebody draws, and the row that takes their place while she plays. */
private const val PILES = 190f
private const val ACTIONS = 76f
private val gap = M.s.value

private fun handWidth(width: Float) = (minOf(width, MAX_WIDTH) - 2 * M.gutter.value).coerceAtLeast(240f)

/** Heights that depend on the phone. `font`: its letter size. `button`: high enough for a finger, however small the table is drawn. */
private class Heights(val font: Float, val button: Float) {
    val goal = GOAL * font
    val code = CODE * font
    val banner = BANNER * font
    fun plates(compact: Boolean) = plateHeight(compact, font)
    fun isNarrow(width: Float) = width < 420f * font
    fun tools(width: Float) = toolbarHeight(isNarrow(width), button)
}

/** The card table (docs/DESIGN.md §4.4). `onReplay`: the same players and rules again, only against the computer. */
@Composable
fun GameScreen(session: GameSession, onExit: () -> Unit, onReplay: (() -> Unit)? = null) {
    val scope = rememberCoroutineScope()
    val still = LocalReduceMotion.current
    val table = remember(session) { TableState(session, scope, still).apply { attach() } }
    DisposableEffect(table) { onDispose { table.detach() } }
    val leave = { session.close(); onExit() }

    // An online table stops for everybody when a phone goes to sleep, so the screen stays on.
    val view = LocalView.current
    DisposableEffect(view, session.isOnline) { view.keepScreenOn = session.isOnline; onDispose { view.keepScreenOn = false } }
    LaunchedEffect(session.claimOffer?.id) { if (session.claimOffer != null) Feedback.offer() }

    WhiteClock()
    Box(Modifier.fillMaxSize().felt()) {
        val s = session.state?.takeIf { session.mySeat in it.players.indices }
        if (s == null) {
            BackHandler(onBack = leave)
            Waiting(session.tableProblem == TableProblem.HOST_SILENT, leave)
        } else {
            BackHandler { if (table.tray != null) table.closeTray() else table.sheet = Sheet.Exit }
            val over = (s.phase == Phase.handOver || s.phase == Phase.gameOver) && table.showResult
            // The table is laid out on a canvas that is a little larger than a short phone, and shrunk to fit.
            BoxWithConstraints((if (over) Modifier.clearAndSetSemantics { } else Modifier).fillMaxSize().safeDrawingPadding()) {
                val density = LocalDensity.current
                val scale = tableScale(maxWidth.value, maxHeight.value, density.fontScale, fingerHeight().value)
                CompositionLocalProvider(LocalDensity provides Density(density.density * scale, density.fontScale), LocalFlightBoard provides table.board) {
                    Table(table, s, maxWidth.value / scale, maxHeight.value / scale)
                }
            }
            AnimatedVisibility(over, enter = fadeIn(anim(250)), exit = ExitTransition.None) {
                val won = (if (s.phase == Phase.gameOver) s.standings.first().id else s.lastResult?.winnerSeat) == table.seat
                Settling {
                    Box(Modifier.fillMaxSize().background(scrim).catchTouches()) {
                        if (won) Celebration()
                        Box(Modifier.fillMaxSize().safeDrawingPadding().padding(M.m), contentAlignment = Alignment.Center) {
                            ResultPanel(
                                s, table.seat, session.isHost, Modifier.widthIn(max = 560.dp), onNext = { session.submit(Action.NextHand) },
                                onScores = { table.sheet = Sheet.Scores }, onHome = leave, onReplay = onReplay,
                                onExtraHand = if (session.canPlayExtraHand) session::playExtraHand else null,
                            )
                        }
                    }
                }
            }
            TableSheets(table, s, leave)
        }
    }
    // The host left (or closed) the table while the game was running: nothing more will happen, say so and go home.
    if (session.tableProblem == TableProblem.HOST_LEFT) Message(L("online.hostLeftTitle"), L("online.hostLeftBody"), leave)
}

/** If the game never arrives (the host left, or the connection dropped) there must be a way out. */
@Composable
private fun Waiting(silent: Boolean, onExit: () -> Unit) = Column(
    Modifier.fillMaxSize().safeDrawingPadding().padding(M.l), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(M.xl, Alignment.CenterVertically),
) {
    Txt(L("common.loading"), Theme.headline, Theme.onFelt)
    if (silent) Txt(L("online.hostSilent"), Theme.bodyStrong, Theme.onFelt, align = TextAlign.Center)
    AppButton(L("game.exit"), ButtonKind.ON_FELT, Modifier.width(280.dp), onClick = onExit)
}

// MARK: Fitting the table to the screen

/**
 * The table never scrolls. The size depends only on the screen, the card size and the text size, never on the game, so
 * nothing jumps while she plays. Big phones and tablets get 1.
 */
internal fun tableScale(width: Float, height: Float, font: Float, finger: Float): Float {
    var scale = 1f
    while (scale > 0.56f) {
        if (worstCase(width / scale, Heights(font, maxOf(M.buttonQuiet.value, finger / scale))) <= height / scale) return scale
        scale -= 0.04f
    }
    return 0.56f
}

/** The highest stack that is still allowed: small plates, smaller cards, two lines of short groups on the table, both piles and 15 cards. */
private fun worstCase(width: Float, h: Heights): Float {
    val cardW = (AppSettings.cardScale.hand.value * 0.85f).roundToInt().toFloat()
    return h.button + h.goal + h.plates(true) + 64 + h.banner + PILES + h.tools(width) + handHeight(15, handWidth(width), cardW, h.font) + 7 * gap
}

private class Sizes(val cardW: Float, val compactPlates: Boolean)

/**
 * Her cards and the players' plates keep one size while she draws, plays and opens: they are worked out for the draw, the
 * moment that needs the most room. Only the table in between grows and shrinks, so nothing she looks at or touches moves.
 */
private fun sizes(s: GameState, table: TableState, room: Int, width: Float, height: Float, h: Heights): Sizes {
    val base = AppSettings.cardScale.hand.value
    val hand = s.players[table.seat].hand
    /** What is left for the table while she draws, with plates of full height. */
    fun left(factor: Float): Float {
        val cards = handHeight(hand, table.hand, room, handWidth(width), (base * factor).roundToInt().toFloat(), h.font)
        val top = h.button + h.goal + if (table.session.roomCode != null) h.code else 0f
        return height - 7 * gap - top - h.plates(false) - h.banner - PILES - h.tools(width) - cards
    }
    // With groups on the table her cards and the plates give up some of their room for two rows of small cards.
    val need = if (s.melds.isEmpty()) 90f else 170f
    val factor = listOf(1f, 0.95f, 0.9f).firstOrNull { left(it) >= need } ?: 0.85f
    return Sizes((base * factor).roundToInt().toFloat(), left(factor) < need)
}

// MARK: The table

@Composable
private fun Table(table: TableState, s: GameState, width: Float, height: Float) {
    val session = table.session
    val me = s.players[table.seat]
    val myTurn = s.current == table.seat && (s.phase == Phase.draw || s.phase == Phase.play)
    val playing = myTurn && s.phase == Phase.play
    val stage = if (playing) ACTIONS else PILES
    val room = me.hand.size + if (playing) 0 else 1                 // during a turn she holds one card more
    val h = Heights(LocalDensity.current.fontScale, quietHeight().value)
    val size = sizes(s, table, room, width, height, h)
    val own = handWidth(width).dp
    val tray = table.tray
    val moving = table.moving(s)
    val flights = moving.mapNotNull { FlightBoard.flight(it, s, table.seat) }

    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.TopCenter) {
        Column(Modifier.widthIn(max = MAX_WIDTH.dp).fillMaxSize().padding(start = M.gutter, end = M.gutter, bottom = M.s), verticalArrangement = Arrangement.spacedBy(M.s)) {
            // The tray covers the banner. When her time runs out, the clock speaks in the place of the top bar.
            val clock = if (tray != null) table.clock() else null
            if (clock != null) CoachBanner(clock, myTurn = true, step = null, Modifier.height((h.button + h.goal + h.code).dp))
            else TopBar(s, session.roomCode, h, onExit = { table.sheet = Sheet.Exit }, onHelp = { table.sheet = Sheet.Help })
            if (tray != null) TrayView(
                me.hand, table.trayRules(s), tray, own, AppSettings.cardScale.tray, table.trayNotice, Modifier.weight(1f),
                onChange = table::changeTray, onHelp = table::fillTray, onOpen = table::commitTray, onNotReady = table::trayIsNotReady, onClose = table::closeTray,
            ) else {
                Plates(s, table.seat, size.compactPlates)
                TableSection(table, s, FlightBoard.hiddenOnTable(moving, s), Modifier.weight(1f).spot(Spot.Table))
                CoachBanner(table.coach(s), myTurn, table.step(s), Modifier.height(h.banner.dp))
                Box(Modifier.fillMaxWidth().height(stage.dp)) {
                    if (playing) Actions(table, s, me) else Piles(table, s, canDraw = myTurn, landing = moving.any { it.kind == Move.Kind.discard })
                }
            }
            HandToolbar(
                hasSelection = table.selected != null && tray == null, wide = width >= 600, twoRows = h.isNarrow(width), Modifier.fillMaxWidth(),
                onSort = { table.sheet = Sheet.Sort }, onAuto = table::autoArrange, onLeft = { table.nudge(-1) }, onRight = { table.nudge(1) }, onUndo = table::undo, onHint = table::hint,
            )
            HandView(
                me.hand, table.hand, room, own, size.cardW.dp, Modifier.spot(Spot.Hand), selected = table.selected.takeIf { tray == null }, onTray = tray?.cards.orEmpty(),
                hinted = table.hinted, flying = flights.mapNotNullTo(HashSet()) { (it.to as? Spot.OneCard)?.id }, onTap = table::tapCard,
            )
        }
        FlightLayer(flights, table.board)
    }
}

@Composable
private fun TopBar(s: GameState, code: String?, h: Heights, onExit: () -> Unit, onHelp: () -> Unit) = Column {
    Row(Modifier.height(h.button.dp), verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.s)) {
        AppButton(L("game.exit"), ButtonKind.QUIET, Modifier.width(96.dp), onClick = onExit)
        FitText(L("game.handOf", s.handIndex + 1, s.handCount), Theme.bodyStrong, Theme.onFelt, Modifier.weight(1f), least = 0.7f)
        AppButton("? " + L("game.help"), ButtonKind.QUIET, Modifier.width(132.dp), onClick = onHelp)
    }
    FitText(L("game.goal", L10n.contractPhrase(s.contract)), Theme.bodyStrong, Theme.onFelt, Modifier.fillMaxWidth().height(h.goal.dp).semantics { heading() }, TextAlign.Start, least = 0.6f)
    if (code != null) FitText(code, Theme.label, Theme.onFelt, Modifier.height(h.code.dp), TextAlign.Start)
}

/** In turn order from her left, so the ring moves the way the game does. */
@Composable
private fun Plates(s: GameState, seat: Int, compact: Boolean) = BoxWithConstraints {
    val others = (1 until s.players.size).map { (seat + it) % s.players.size }
    val stacked = namesNeedALine(others.map { s.players[it].name }, (maxWidth - 6.dp * (others.size - 1)) / others.size)
    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
        for (i in others) PlayerPlate(s.players[i], s.current == i && (s.phase == Phase.draw || s.phase == Phase.play), s.lastMove(i), compact, stacked, Modifier.weight(1f))
    }
}

// MARK: The groups on the table

/**
 * All groups are in sight at all times: with whole cards and their names as long as there is room for that, then as small cards,
 * and where even these would be hard to read (a crowded table while the others play) in short.
 */
@Composable
private fun TableSection(table: TableState, s: GameState, flying: Set<Int>, modifier: Modifier) = BoxWithConstraints(modifier.fillMaxWidth()) {
    val (width, height) = maxWidth to maxHeight
    val shape = RoundedCornerShape(M.radiusPanel)
    val light = Modifier.fillMaxSize().background(Theme.feltDeep.copy(alpha = 0.55f), shape)
    val owners = s.players.map { p -> s.melds.filter { it.owner == p.id } }.filter { it.isNotEmpty() }
    val targets = table.targets(s).mapTo(HashSet()) { it.meld }
    val line = 25 * LocalDensity.current.fontScale
    when {
        owners.isEmpty() && height < 90.dp -> Box(Modifier.fillMaxSize().background(Theme.feltDeep, shape).padding(horizontal = M.m), contentAlignment = Alignment.CenterStart) {
            FitText(L("table.empty"), Theme.bodyStrong, Theme.onFelt, align = TextAlign.Start, maxLines = 2, least = 0.75f)
        }
        owners.isEmpty() -> Box(light) { GoalPicture(s.contract) }
        SmallLayout.wholeHeight(owners, AppSettings.cardScale.meld.value, width.value, line) <= height.value ->
            Box(light.padding(M.s)) { Melds(s, table.seat, targets, width, table.selected, flying, marked = true, onTap = table::tapGroup) }
        else -> AllInSight(table, owners.flatten(), targets, flying, width, height)
    }
}

/** A tap shows the groups large, with the names of their owners. Only on a small card group that takes her card it adds the card. */
@Composable
private fun AllInSight(table: TableState, melds: List<Meld>, targets: Set<Int>, flying: Set<Int>, width: Dp, height: Dp) {
    val air = if (height < 120.dp) 4 else 12
    val cards = SmallLayout.arrange(melds, width.value - 42, height.value - 2 * air)
    val marksTable = cards == null && targets.isNotEmpty()
    val shape = RoundedCornerShape(M.radiusPanel)
    val spoken = if (marksTable) L("coach.pickTarget") else L("table.summary", melds.size)
    Box(
        Modifier.fillMaxSize().clip(shape).background(Theme.feltDeep).then(if (marksTable) Modifier.border(3.dp, Theme.accent, shape) else Modifier)
            .tappable { table.sheet = Sheet.Table }.semantics { contentDescription = spoken }.padding(end = M.s),
        contentAlignment = Alignment.CenterEnd,
    ) { Glyph(Glyph.RIGHT, 18.dp, Theme.onFelt) }
    if (cards != null) Box(Modifier.fillMaxSize().padding(start = 10.dp - (SmallLayout.GAP / 2).dp), contentAlignment = Alignment.CenterStart) {
        SmallCards(cards, targets, flying, Modifier.wrapContentSize(unbounded = true), onTap = table::tapGroup)
    } else MiniGroups(melds, targets, flying, Modifier.fillMaxSize().padding(start = 8.dp, top = 4.dp, end = 30.dp, bottom = 4.dp))
}

/**
 * All groups, sorted by who put them down. `marked`: cards can fly to them. The card she has picked can belong to a group further
 * down. She is asked to tap that group, so it rolls into sight (and nothing moves when it is there already).
 */
@Composable
fun Melds(
    s: GameState, seat: Int, targets: Set<Int>, width: Dp, picked: Int?, flying: Set<Int> = emptySet(), marked: Boolean = false, onTap: (Meld) -> Unit,
) = Column(verticalArrangement = Arrangement.spacedBy(M.s)) {
    if (s.melds.isEmpty()) Txt(L("table.empty"), Theme.body, Theme.onFelt)
    val groups = s.players.map { p -> p to s.melds.filter { it.owner == p.id } }.filter { it.second.isNotEmpty() }
    val wanted = groups.flatMap { it.second }.firstOrNull { it.id in targets }?.id
    val sight = remember { BringIntoViewRequester() }
    LaunchedEffect(picked, wanted) { if (wanted != null) { withFrameNanos { }; sight.bringIntoView() } }
    for ((p, own) in groups) {
        Txt(if (p.id == seat) L("table.mine") else L("table.ofPlayer", L10n.possessive(p.name)), Theme.label, Theme.onFelt)
        FlowRow(horizontalArrangement = Arrangement.spacedBy(M.s), verticalArrangement = Arrangement.spacedBy(M.s)) {
            for (m in own) key(m.id) {
                MeldView(
                    m, AppSettings.cardScale.meld,
                    (if (marked) Modifier.spot(Spot.Group(m.id)) else Modifier).then(if (m.id == wanted) Modifier.bringIntoViewRequester(sight) else Modifier)
                        // TalkBack calls only those a button that take the card. A tap on another group is answered in the banner.
                        .then(if (m.id in targets) Modifier.tappable { onTap(m) } else Modifier.catchTouches { onTap(m) }),
                    highlighted = m.id in targets, maxWidth = width - 16.dp, flying = flying,
                )
            }
        }
    }
}

// MARK: The stage: the only place with something to press

@Composable
private fun Actions(table: TableState, s: GameState, me: PlayerState) {
    val insight = table.insight(s)
    val groups = insight.groups
    val card = me.hand.firstOrNull { it.id == table.selected }
    Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(M.s), verticalAlignment = Alignment.CenterVertically) {
        when {
            card != null -> {
                AppButton(L("game.discardCard", card.label), ButtonKind.PRIMARY, Modifier.weight(1f)) { table.discard(card) }
                AppButton(L("game.deselect"), ButtonKind.QUIET, Modifier.width(118.dp), height = M.buttonPrimary, onClick = table::deselect)
            }
            groups != null -> {
                AppButton(L(if (me.opened) "game.showNewGroup" else "game.showOpening"), ButtonKind.READY, Modifier.weight(1f)) { table.openTray(groups) }
                AppButton(L("game.arrangeMyself"), ButtonKind.QUIET, Modifier.width(138.dp), height = M.buttonPrimary) { table.openTray(null) }
            }
            else -> PileStrip(s.cardsToDraw, s.discard.lastOrNull(), pileDetail(s, table.seat), Modifier.fillMaxSize())
        }
    }
}

/**
 * The deck on the left, the thrown cards on the right; always the same two places. When she is asked about the thrown card,
 * the answers take the deck's place. `landing`: the last thrown card is still on its way and not on the pile yet. The words
 * name it already: it is the one she would get.
 */
@Composable
private fun Piles(table: TableState, s: GameState, canDraw: Boolean, landing: Boolean) = Row(Modifier.fillMaxSize(), horizontalArrangement = Arrangement.spacedBy(M.s)) {
    val session = table.session
    val next = s.discard.lastOrNull()
    val top = if (landing) s.discard.getOrNull(s.discard.size - 2) else next
    val offer = session.claimOffer
    val left = s.cardsToDraw
    val over = canDraw && left == 0          // nothing to draw: the hand ends when she taps the deck
    if (offer != null) ClaimQuestion(s.config.outOfTurnPickExtraCard, Modifier.weight(1f), onTake = { table.answer(true) }, onPass = { table.answer(false) }) else PileTile(
        if (left == 0) null else Card.hidden, L(if (over) "game.endHand" else if (canDraw) "game.drawDeck" else "game.deck"),
        if (over) L("game.deckOver") else L("game.drawDeckCount", left), Spot.Deck, Modifier.weight(1f), faceDown = true,
        gold = canDraw, onClick = if (canDraw) ({ table.draw(Action.DrawDeck) }) else null,
    )
    PileTile(
        top, if (next == null) L("game.pileEmpty") else if (canDraw) L("game.drawDiscard", next.label) else L("game.pile"), pileDetail(s, table.seat), Spot.Discard, Modifier.weight(1f),
        gold = (canDraw && next != null) || offer != null, ring = offer?.seconds?.let { offer.started to it },
        onClick = if (canDraw && next != null) ({ table.draw(Action.DrawDiscard) }) else if (offer == null && session.canAskAboutThrownCard) table::askAboutThrownCard else null,
    )
}

/** Who threw the card on top. */
private fun pileDetail(s: GameState, seat: Int): String {
    val who = s.topThrownBy?.takeIf { it in s.players.indices } ?: return ""
    return if (who == seat) L("game.thrownByYou") else L("game.thrownBy", s.players[who].name)
}
