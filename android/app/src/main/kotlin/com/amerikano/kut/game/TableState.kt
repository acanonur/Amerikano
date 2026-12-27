package com.amerikano.kut.game

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.amerikano.core.Action
import com.amerikano.core.Advisor
import com.amerikano.core.Card
import com.amerikano.core.GameState
import com.amerikano.core.HintKind
import com.amerikano.core.LayOffOption
import com.amerikano.core.Meld
import com.amerikano.core.Move
import com.amerikano.core.Phase
import com.amerikano.core.Planner
import com.amerikano.core.Tray
import com.amerikano.core.TrayRules
import com.amerikano.core.cardsToDraw
import com.amerikano.kut.session.CoachMessage
import com.amerikano.kut.session.Feedback
import com.amerikano.kut.session.GameSession
import com.amerikano.kut.session.TableProblem
import com.amerikano.kut.session.Tone
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** What can be done with this hand right now. */
class Insight(
    /** A complete opening, when there is one. */
    val opening: List<List<Int>>? = null,
    /** After the opening: new sets or runs that could go to the table. */
    val newGroups: List<List<Int>> = emptyList(),
    /** Cards still missing to open (or to finish, in a hand that is played out in one go). */
    val missing: Int = 0,
    /** A card that fits a group on the table; a joker only when nothing else does. */
    val fitting: Int? = null,
) {
    val groups: List<List<Int>>? get() = opening ?: newGroups.ifEmpty { null }
    /** Something can go to the table. */
    val canMeld get() = groups != null || fitting != null

    companion object {
        fun of(s: GameState, seat: Int): Insight {
            val me = s.players[seat]
            if (s.current != seat || s.phase != Phase.play) return Insight()
            if (!me.opened) {
                val opening = Advisor.canOpenNow(s, seat)
                return Insight(opening, missing = if (opening == null) Planner.missing(me.hand, s.contract, s.config) else 0)
            }
            val fits = me.hand.filter { Advisor.legalTargets(s, seat, it.id).isNotEmpty() }
            return Insight(newGroups = Advisor.newGroupsNow(s, seat), fitting = (fits.firstOrNull { !it.isJoker } ?: fits.firstOrNull())?.id)
        }
    }
}

/** What lies over the table. */
sealed interface Sheet {
    data object Help : Sheet
    data object Goal : Sheet
    data object Scores : Sheet
    data object Table : Sheet
    data object Rules : Sheet
    data object Report : Sheet
    data object Sort : Sheet
    data object Exit : Sheet
    data object Tutorial : Sheet
    /** The card fits this group in more than one way. */
    data class LayOff(val card: Card, val meld: Meld, val options: List<LayOffOption>) : Sheet
}

/**
 * Everything the table remembers between two moves: which card is picked, what is on the tray, what was said and which
 * cards are still travelling. The rules live in the session; here is what her taps mean.
 */
class TableState(val session: GameSession, private val scope: CoroutineScope, /** The phone asks for less movement. */ private val still: Boolean = false) {
    val hand = HandState(scope) { session.updateHandOrder(it); touched() }
    val board = FlightBoard()

    var selected by mutableStateOf<Int?>(null)
        private set
    var tray by mutableStateOf<Tray?>(null)
        private set
    var trayNotice by mutableStateOf<String?>(null)
        private set
    /** Cards with a gold frame: the answer to "Hint". */
    var hinted by mutableStateOf<Set<Int>>(emptySet())
        private set
    private var over by mutableStateOf<Sheet?>(null)
    var sheet: Sheet?
        get() = over
        set(value) { over = value; touched() }
    /** The panel at the end of a hand waits until the last card has been seen on the pile. */
    var showResult by mutableStateOf(false)
        private set
    private var said by mutableStateOf<CoachMessage?>(null)
    private var dismissed by mutableStateOf<CoachMessage?>(null)
    private var turnDone by mutableStateOf(false)
    /** The card she threw in her last turn. */
    private var thrown by mutableStateOf<Int?>(null)
    private val trayHistory = ArrayList<Tray>()
    private var last: GameState? = null

    init { session.state?.let(::update) }

    fun attach() { session.listener = ::update }
    fun detach() { session.listener = null }

    val seat: Int get() = session.mySeat
    private val state: GameState? get() = session.state?.takeIf { seat in it.players.indices }

    // MARK: The position

    private var insightOf: GameState? = null
    private var insight = Insight()

    fun insight(s: GameState): Insight {
        if (s !== insightOf) { insightOf = s; insight = Insight.of(s, seat) }
        return insight
    }

    /** The moves whose cards are still travelling. */
    fun moving(s: GameState): List<Move> = board.pending(s, still || session.hurrying)

    fun targets(s: GameState): List<Advisor.Target> = selected?.let { Advisor.legalTargets(s, seat, it) }.orEmpty()

    /** Milliseconds a card is on its way (0 when nothing moves). */
    private val cardTime: Long get() = if (still) 0 else FlightBoard.duration.toLong()

    private fun after(millis: Long, work: () -> Unit) { scope.launch { delay(millis); work() } }

    /** The game has moved on. */
    fun update(s: GameState) {
        if (seat !in s.players.indices) return
        val old = last
        last = s
        val me = s.players[seat]
        val newest = s.moves?.lastOrNull()
        val over = s.phase == Phase.handOver || s.phase == Phase.gameOver
        if (old == null) {
            hand.restore(session.handOrder)
            hand.sync(me.hand)
            board.begin(s.handIndex, newest?.seq ?: 0)
            showResult = over
            thrown = lastThrown(s)?.id
            return
        }
        if (s.handIndex != old.handIndex) {
            hand.reset(me.hand)
            board.begin(s.handIndex, newest?.seq ?: 0)
            forget()
            showResult = false
            turnDone = false
        } else {
            hand.sync(me.hand)
            if (me.hand.none { it.id == selected }) selected = null
            tray = tray?.keepOnly(me.hand)
            if (newest?.seq != old.moves?.lastOrNull()?.seq) moved(s, newest)
        }
        // Her turn is over (she played, or online the clock did it for her): nothing stays selected or on the tray.
        if (s.current != old.current && s.current != seat) { selected = null; clearTray(); if (sheet is Sheet.LayOff) this.over = null }
        if (isMyTurn(s) && !(isMyTurn(old) && s.handIndex == old.handIndex)) {
            turnDone = false
            thrown = null
            if (s.phase == Phase.draw) after(cardTime) { Feedback.yourTurn() }
        }
        if (over && s.phase != old.phase) {
            selected = null
            clearTray()
            after(if (session.hurrying) 400 else cardTime + 800) {
                val now = state ?: return@after
                if (now.phase != Phase.handOver && now.phase != Phase.gameOver) return@after
                showResult = true
                if ((if (now.phase == Phase.gameOver) now.standings.first().id else now.lastResult?.winnerSeat) == seat) Feedback.won()
            }
        } else if (!over) showResult = false
    }

    private fun isMyTurn(s: GameState) = s.current == seat && (s.phase == Phase.draw || s.phase == Phase.play)

    /** Something was played. The cards fly by themselves; here only the sounds, and the cases without flights. */
    private fun moved(s: GameState, move: Move?) {
        said = null                         // what was said about the position before this move is no longer true
        hinted = emptySet()
        val seq = move?.seq ?: 0
        if (board.hand != s.handIndex || seq <= (board.landed ?: 0)) return board.begin(s.handIndex, seq)         // undo
        if (session.hurrying || still || board.pending(s, still = false).isEmpty()) board.skipTo(seq)
        if (session.hurrying || move == null) return
        val (sound, late) = FlightBoard.sound(move)
        after(if (late) cardTime * 85 / 100 else 0) { sound.play() }
    }

    private fun clearTray() { tray = null; trayHistory.clear(); trayNotice = null }
    private fun forget() { selected = null; clearTray(); said = null; hinted = emptySet() }

    /** Any action of hers takes away the last hint and the message of the session. */
    private fun clearMessages() { said = null; hinted = emptySet(); dismissed = session.banner; touched() }

    /** Online nobody who is doing something is hurried (see `TurnWatch`). */
    private fun touched() = session.touched(reading = tray != null || sheet != null)

    /** The card that was thrown from her seat last, as long as she has done nothing else since. */
    private fun lastThrown(s: GameState): Card? = s.lastMove(seat)?.takeIf { it.kind == Move.Kind.discard }?.card

    // MARK: What the banner says

    private fun say(m: CoachMessage, hint: String? = null, action: (() -> Unit)? = null) = Coach(L(m.key, *m.args.toTypedArray()), m.tone, hint, action)
    private fun say(key: String, vararg args: Any, tone: Tone = Tone.INFO, action: (() -> Unit)? = null) = say(CoachMessage(key, args.toList(), tone), action = action)

    /** 0 = draw, 1 = open or add, 2 = throw. "Open" only when there is something to open or to add. */
    fun step(s: GameState): Int? = when {
        !isMyTurn(s) -> null
        s.phase == Phase.draw -> 0
        lastCard(s) != null -> 2
        if (selected == null) insight(s).canMeld else targets(s).isNotEmpty() -> 1
        else -> 2
    }

    fun coach(s: GameState): Coach {
        val me = s.players[seat]
        // An online table has a problem, or the computer has been playing for her.
        if (session.tableProblem == TableProblem.HOST_SILENT) return say("online.hostSilent", tone = Tone.WARNING)
        if (me.isAway) return say("online.awayBack", tone = Tone.WARNING) { session.submit(Action.ImBack) }
        // A question that waits for her answer.
        session.claimOffer?.let {
            val left = (s.config.outOfTurnPickLimit - me.claimsUsed).coerceAtLeast(0)
            return say(CoachMessage("coach.claimAsk", listOf(s.players.getOrNull(it.from)?.name ?: "", it.card.label), Tone.READY), L("game.claimLeft", left))
        }
        said?.let { return say(it) }
        session.banner?.takeIf { it !== dismissed }?.let { return clock() ?: say(it) }
        if (!isMyTurn(s)) {
            if (s.phase != Phase.draw && s.phase != Phase.play) return say("coach.arrange")
            if (session.claimPending != null) return say("coach.claimPending")
            session.whoLeft?.let { return say("online.someoneLeft", it) }
            // Online her time was up and the computer has thrown a card for her. She may not have seen it.
            lastThrown(s)?.let { if (session.isOnline && it.id != thrown) return say("online.timeUp", it.label, tone = Tone.WARNING) }
            val hurry = session.canHurry
            return say(CoachMessage(if (turnDone) "coach.turnDone" else "coach.otherTurn", listOf(s.players[s.current].name)),
                if (hurry) L("coach.hurry") else null, if (hurry) session::hurry else null)
        }
        if (s.phase == Phase.draw) return say(if (s.cardsToDraw == 0) "coach.deckOver" else "coach.yourTurnDraw")
        lastCard(s)?.let { last -> return say("coach.lastCard", tone = Tone.READY, action = if (selected == null) ({ clearMessages(); Feedback.tap(); selected = last }) else null) }
        me.hand.firstOrNull { it.id == selected }?.let { c ->
            return when {
                targets(s).isNotEmpty() -> say("coach.pickTarget", tone = Tone.READY)
                // A joker she has just taken off the table cannot be played this turn: say so, never stay silent.
                c.isJoker && c.id in me.frozenJokers -> say("coach.jokerFrozen", tone = Tone.WARNING)
                c.isJoker -> say("coach.jokerWarning", tone = Tone.WARNING)
                else -> say("coach.discardConfirm", c.label)
            }
        }
        val insight = insight(s)
        if (!me.opened) return when {
            !s.canOpenNow(seat) -> say("coach.cannotOpenYet")
            insight.opening != null -> say("coach.openReady", tone = Tone.READY) { openTray(insight.opening) }
            else -> say(distance(s))
        }
        return when {
            !s.canLayOff(seat) -> say("coach.layOffWait")
            insight.newGroups.isNotEmpty() -> say("coach.newGroupReady", tone = Tone.READY) { openTray(insight.newGroups) }
            insight.fitting != null -> say("coach.layOffAvailable", tone = Tone.READY) { clearMessages(); Feedback.tap(); selected = insight.fitting }
            else -> say("coach.discardPrompt")
        }
    }

    /** The clock of her turn, when she has done nothing for a while (online). Whatever she touches then gives her more time. */
    fun clock(): Coach? {
        val message = session.banner?.takeIf { it.isClock } ?: return null
        val text = L(message.key, *message.args.toTypedArray())
        return if (message.key == GameSession.TIME_LEFT) Coach(text + " — " + L("online.moreTime"), Tone.WARNING, action = ::clearMessages) else Coach(text, Tone.WARNING)
    }

    /** The same on a page that covers the banner: back to the table. Where it needs two lines, it breaks at the dash. */
    fun hurry(): String? = session.banner?.takeIf { it.isClock }?.let {
        L(GameSession.TIME_LEFT, *it.args.toTypedArray()) + " — " + L("home.backToTable").replace(' ', '\u00A0')
    }

    /** She only has to throw this card to win the hand. Also when it is a joker: then the points of the others even count twice. */
    private fun lastCard(s: GameState): Int? = s.players[seat].hand.singleOrNull()?.id.takeIf { s.current == seat && s.phase == Phase.play }

    /** How far she is from opening, in cards: the one number everybody at the table is thinking about. */
    private fun distance(s: GameState): CoachMessage {
        val missing = insight(s).missing
        if (s.contract.goOutFromHand) return CoachMessage("coach.missingToFinish", listOf(missing))
        if (missing != 1) return CoachMessage("coach.missingToOpen", listOf(missing))
        val open = Advisor.contractProgress(s, seat).filter { !it.satisfied }.singleOrNull()
        return if (open != null && open.size - open.have == 1) CoachMessage("coach.openMissingOne", listOf(L10n.groupName(open.kind, open.size))) else CoachMessage("coach.missingOneToOpen")
    }

    // MARK: Her moves

    fun tapCard(id: Int) {
        val s = state ?: return
        clearMessages()
        Feedback.tap()
        val t = tray
        if (t == null) { selected = if (selected == id) null else id; return }
        changeTray(t.tap(id, s.players[seat].hand, trayRules(s)))
    }

    fun deselect() { clearMessages(); selected = null }

    fun draw(action: Action) {
        clearMessages()
        selected = null
        session.submit(action)
        Feedback.move()
    }

    fun discard(card: Card) {
        clearMessages()
        selected = null
        turnDone = true
        thrown = card.id
        session.submit(Action.Discard(card.id))
        Feedback.move()
    }

    fun answer(take: Boolean) { clearMessages(); Feedback.move(); session.answerClaim(take) }
    fun askAboutThrownCard() { clearMessages(); session.askAboutThrownCard() }

    fun sort(byRank: Boolean) {
        val s = state ?: return
        clearMessages()
        selected = null
        if (byRank) hand.sortByRank(s.players[seat].hand) else hand.sortBySuit(s.players[seat].hand)
        Feedback.tap()
    }

    fun autoArrange() {
        val s = state ?: return
        clearMessages()
        selected = null
        hand.autoArrange(s.players[seat].hand, s.contract, s.config)
        said = CoachMessage("coach.autoArranged")
        Feedback.tap()
    }

    fun nudge(by: Int) {
        hand.nudge(selected ?: return, by, state?.players?.get(seat)?.hand ?: return)
        Feedback.tap()
    }

    /** First the last step on the tray, then the last change of her card order, then (against the computer) the whole turn. */
    fun undo() {
        val s = state ?: return
        said = null
        hinted = emptySet()
        Feedback.tap()
        touched()
        if (tray != null && trayHistory.isNotEmpty()) { tray = trayHistory.removeAt(trayHistory.size - 1); trayNotice = null; return }
        selected = null
        if (hand.undo(s.players[seat].hand)) return
        dismissed = null
        clearTray()
        session.undo()
    }

    fun hint() {
        val s = state ?: return
        clearMessages()
        val me = s.players[seat]
        lastCard(s)?.let { selected = it; hinted = setOf(it); return }
        val top = s.discard.lastOrNull()?.label ?: ""
        val h = session.hint()
        said = when (h?.kind) {
            HintKind.drawDeck -> CoachMessage(if (s.cardsToDraw == 0) "coach.deckOver" else "coach.hintDeck", tone = Tone.READY)
            HintKind.drawDiscard -> CoachMessage("coach.hintPile", listOf(top), Tone.READY)
            HintKind.claim -> {
                if (session.claimOffer == null) session.askAboutThrownCard()
                CoachMessage("coach.claimOffer", listOf(top), Tone.READY)
            }
            HintKind.openNow, HintKind.newGroup -> {
                hinted = h.groups.flatten().toSet()
                CoachMessage(if (h.kind == HintKind.openNow) "coach.openReady" else "coach.newGroupReady", tone = Tone.READY)
            }
            HintKind.layOff -> {
                hinted = h.cardIDs.toSet()
                selected = h.cardIDs.firstOrNull()
                CoachMessage("coach.pickTarget", tone = Tone.READY)
            }
            HintKind.wait -> CoachMessage("coach.otherTurn", listOf(s.players[s.current].name))
            // Nothing to open or to add: the useful advice is which card to let go.
            HintKind.discard, HintKind.cannotOpenYet, HintKind.needCards -> {
                val card = me.hand.firstOrNull { it.id == (h.discardID ?: h.cardIDs.firstOrNull()) }
                if (card == null) distance(s) else {
                    selected = card.id
                    hinted = setOf(card.id)
                    CoachMessage("coach.hintThrow", listOf(card.label), Tone.READY)
                }
            }
            HintKind.none, null -> CoachMessage("coach.noHint")
        }
    }

    // MARK: The tray

    fun trayRules(s: GameState) = TrayRules(s, s.players[seat].opened)

    fun changeTray(new: Tray) {
        val old = tray ?: return
        if (old.plates != new.plates) trayHistory.add(old)
        trayNotice = null
        tray = new
        touched()
    }

    /** `groups`: worked out by the coach; null = an empty tray for her own ideas. */
    fun openTray(groups: List<List<Int>>?) {
        val s = state ?: return
        clearMessages()
        clearTray()
        selected = null
        tray = if (groups != null) Tray.of(groups) else trayRules(s).emptyTray
        touched()
    }

    fun closeTray() { clearMessages(); clearTray() }
    fun trayIsNotReady(reason: String) { trayNotice = reason; touched(); Feedback.tap() }

    /** "Help me": the coach fills the tray, or says what is missing. */
    fun fillTray() {
        val s = state ?: return
        clearMessages()
        insight(s).groups?.let { return changeTray(Tray.of(it)) }
        trayNotice = if (s.players[seat].opened) L("tray.noNewGroup") else {
            val missing = Advisor.contractProgress(s, seat).filter { !it.satisfied }.joinToString(", ") { L10n.groupName(it.kind, it.size) }
            if (missing.isEmpty()) L("coach.noHint") else L("tray.cannotYet", missing)
        }
    }

    /** Everything on the tray goes to the table: her opening, or (after it) one new group per plate. */
    fun commitTray(groups: List<List<Int>>, discard: Int?) {
        val s = state ?: return
        clearMessages()
        clearTray()
        selected = null
        if (discard != null) thrown = discard
        Feedback.move()
        if (s.players[seat].opened) for (g in groups) session.submit(Action.NewGroup(g)) else session.submit(Action.Open(groups, discard))
    }

    // MARK: Adding a card to a group

    fun tapGroup(meld: Meld) {
        val s = state ?: return
        clearMessages()
        val card = s.players[seat].hand.firstOrNull { it.id == selected } ?: return
        if (s.current != seat || s.phase != Phase.play) return
        if (!s.canLayOff(seat)) { said = CoachMessage("coach.layOffWait", tone = Tone.WARNING); return }
        val all = Advisor.legalTargets(s, seat, card.id)
        val options = all.firstOrNull { it.meld == meld.id }?.options.orEmpty()
        when (options.size) {
            0 -> said = CoachMessage(if (all.isEmpty()) "coach.noTarget" else "coach.pickTarget", tone = Tone.WARNING)
            1 -> layOff(card, meld, options[0])
            else -> sheet = Sheet.LayOff(card, meld, options)
        }
    }

    fun layOff(card: Card, meld: Meld, option: LayOffOption) {
        sheet = null
        selected = null
        session.submit(Action.LayOff(card.id, meld.id, option))
        Feedback.move()
    }
}
