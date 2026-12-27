package com.amerikano.kut.session

import com.amerikano.core.Action
import com.amerikano.core.AwayTracker
import com.amerikano.core.Bot
import com.amerikano.core.Card
import com.amerikano.core.ClaimDesk
import com.amerikano.core.GameError
import com.amerikano.core.GameState
import com.amerikano.core.LobbyPolicy
import com.amerikano.core.Phase
import com.amerikano.core.afterTimeout
import com.amerikano.core.applying
import com.amerikano.core.turnName
import com.amerikano.core.withAway
import com.amerikano.core.withBotAt
import com.amerikano.kut.online.TableService
import com.amerikano.kut.settings.AppSettings
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** The referee: the rules are applied here. Alone against the computer, or on the phone of an online table's host. */
class HostSession(
    state: GameState, mySeat: Int, private val service: TableService? = null, private val code: String? = null, private val hostUid: String? = null,
    handOrder: List<Int> = emptyList(),
    /** A random table: shorter turns, because strangers are waiting. */
    private val quick: Boolean = false,
    scope: CoroutineScope = MainScope(),
) : GameSession(scope) {
    private class Snapshot(val state: GameState, val seat: Int)

    private var loop: Job? = null
    /** Who may have the thrown card, who is asked and in which order. */
    private var desk = ClaimDesk()
    /** Online: until when the people who were asked about this card can answer. */
    private var claimWindow: Pair<Int, Double>? = null
    /** The person in turn wants to draw from the deck, but somebody else may still want the thrown card first. */
    private var heldDraw: Int? = null
    private val history = ArrayDeque<Snapshot>()
    /** The turn that has got its time, how often it was made longer, and what was held back from somebody who had missed the one before. */
    private var timedTurn: String? = null
    private var extensionsUsed = 0
    private var heldBack = 0.0
    /** Who ran out of time how often in a row (online). Never sent to anybody. */
    private val away = AwayTracker()
    /** When this phone was last seen awake (see `noticeSleep`). */
    private var awake = Clock.now()

    override val isOnline get() = service != null
    override val roomCode get() = code
    override val canReport get() = service != null && hostUid != null

    init {
        this.mySeat = mySeat
        this.handOrder = handOrder
        this.state = if (service == null) state else adopt(state)
        if (service != null && code != null) {
            service.listenActions(code) { uid, action -> receive(action, uid) }
            // Every 10 seconds "I am still here": the other players watch this to know whether the table is alive.
            scope.launch {
                var second = 0
                while (isActive) { if (second++ % 10 == 0) service.heartbeat(code); delay(1_000); noticeSleep() }
            }
        }
        refreshUndo()
        publish()
        if (isOnline) autosave()
        drive()
    }

    override fun submit(action: Action) = handle(action, mySeat)

    override fun updateHandOrder(ids: List<Int>) {
        if (ids == handOrder) return
        handOrder = ids
        autosave()
    }

    private fun receive(action: Action, uid: String) {
        handle(action, state?.players?.firstOrNull { it.uid == uid }?.id ?: return)
    }

    /** What a person wants to do. (The computer's moves go straight to `commit`.) */
    private fun handle(action: Action, seat: Int) {
        noticeSleep()
        val before = state ?: return
        when {
            // Table management: never a move in the game.
            action == Action.MoreTime -> grantMoreTime(seat)
            action == Action.LeaveTable -> seatLeft(seat)
            action == Action.ImBack -> cameBack(seat)
            action == Action.PassClaim -> { desk.sync(before); desk.decline(seat); drive() }
            action == Action.Claim -> {
                // When they get the card is up to the desk: the player in turn comes first.
                if (seat !in before.claimEligibleSeats()) return
                desk.sync(before)
                desk.want(seat)
                if (seat == mySeat) { claimOffer = null; claimPending = ClaimDesk.throwID(before) }
                drive()
            }
            action == Action.DrawDeck && seat == before.current && before.phase == Phase.draw -> {
                // Choosing the deck sets the thrown card free. If somebody else takes it, that happens first.
                desk.sync(before)
                if (desk.step(before, windowIsOver(before), inTurnPassed = true) != ClaimDesk.Step.Nothing) { heldDraw = seat; drive() }
                else commit(action, seat, person = true)
            }
            else -> commit(action, seat, person = true)
        }
    }

    /** Plays a move for good. */
    private fun commit(action: Action, seat: Int, person: Boolean) {
        val before = state ?: return
        val after = try { before.applying(action, seat) } catch (_: GameError) { return }
        history.addLast(Snapshot(before, seat))
        if (history.size > HISTORY) history.removeFirst()
        if (seat == before.current) heldDraw = null
        // A person made a real move: they are here, so the computer gives the seat back.
        state = if (person && isOnline) after.withAway(seat, false).withThemHere(seat) else after
        changed()
    }

    // MARK: The thrown card

    private fun windowIsOver(s: GameState): Boolean {
        val (id, ends) = claimWindow ?: return false
        return isOnline && id == ClaimDesk.throwID(s) && ends <= Clock.now()
    }

    /** Opens the answering time for this card (once) and returns when it ends. */
    private fun openWindow(id: Int): Double {
        claimWindow?.let { if (it.first == id) return it.second }
        return (Clock.now() + LobbyPolicy.claimWindow).also { claimWindow = id to it }
    }

    /** Tells the asked people's phones that they are being asked (the others only learn that they are not). */
    private fun publishAsking(seats: List<Int>?) {
        val s = state ?: return
        if (!isOnline || s.asking == seats) return
        state = s.copy(asking = seats)
        publish()
    }

    override fun answerClaim(take: Boolean) {
        if (claimOffer == null) return
        claimOffer = null
        handle(if (take) Action.Claim else Action.PassClaim, mySeat)
    }

    override fun askAboutThrownCard() {
        val s = state ?: return
        if (!canAskAboutThrownCard) return
        if (isOnline) return super.askAboutThrownCard()
        desk.sync(s)
        desk.ask(mySeat)
        drive()
    }

    // MARK: Pace

    override val canHurry: Boolean
        get() = !isOnline && !hurrying && claimOffer == null && state.let { it != null && it.current != mySeat && (it.phase == Phase.draw || it.phase == Phase.play) }

    override fun hurry() { if (canHurry) { hurrying = true; drive() } }

    private fun pause(before: Action): Long = if (hurrying) 40 else AppSettings.gameSpeed.pause(before)

    override val canPlayExtraHand get() = !isOnline && state?.phase == Phase.gameOver

    override fun playExtraHand() {
        state = state?.takeIf { canPlayExtraHand }?.withExtraHand() ?: return
        history.clear()
        changed()
    }

    // MARK: People leaving, going away and coming back (online)

    /** A person left: the computer sits down with their name, so the game goes on for everybody else. (The host leaving ends it: `close`.) */
    private fun seatLeft(seat: Int) {
        val s = state ?: return
        if (!isOnline || seat == mySeat || s.players.getOrNull(seat)?.isBot != false) return
        away.acted(seat)
        state = s.withBotAt(seat)
        changed()
    }

    private fun cameBack(seat: Int) {
        val s = state ?: return
        if (!isOnline || s.players.getOrNull(seat)?.isAway != true) return
        away.acted(seat)
        state = s.withAway(seat, false)
        changed()
    }

    // MARK: Undo

    /** The position just before this player drew in the current turn. */
    private fun turnStart(): Int {
        val s = state ?: return -1
        if (isOnline || s.current != mySeat || s.phase != Phase.play) return -1
        return history.indexOfLast { it.seat == mySeat && it.state.current == mySeat && it.state.phase == Phase.draw }
    }

    private fun refreshUndo() { canUndo = turnStart() >= 0 }

    /** Takes the current turn back to its start. */
    override fun undo() {
        val i = turnStart()
        if (i < 0) { banner = CoachMessage(if (isOnline) "coach.noUndoOnline" else "coach.nothingToUndo"); return }
        state = history[i].state
        while (history.size > i) history.removeLast()
        desk = ClaimDesk()
        heldDraw = null
        banner = CoachMessage("coach.undoneTurn")
        changed()
    }

    private fun changed() {
        refreshUndo()
        publish()
        autosave()
        drive()
    }

    private fun autosave() {
        val s = state ?: return
        val over = s.phase == Phase.gameOver
        if (service == null) { if (over) GameStore.clear() else GameStore.save(s, mySeat, handOrder) }
        else if (over) service.memory.forget()
        else if (code != null && hostUid != null) service.memory.keep(code, hostUid, withRealNames(s), mySeat, handOrder)
    }

    private fun publish() {
        val s = state ?: return
        if (service == null || code == null) return
        service.publish(code, withRealNames(s))
        if (s.phase == Phase.gameOver) scope.launch { service.setStatus(code, "finished") }
    }

    // MARK: Online turn clock

    override val fullTurn get() = LobbyPolicy.turnLimit(quick)

    /** Sets (once per turn) the deadline everyone sees, and returns it. */
    private fun ensureDeadline(): Double {
        val s = state ?: return Double.MAX_VALUE
        s.turnDeadline?.let { if (timedTurn == s.turnName) return it }
        val limit = LobbyPolicy.turnLimit(quick, away.missedTurns(s.current))
        timedTurn = s.turnName
        extensionsUsed = 0
        heldBack = fullTurn - limit
        val deadline = Clock.now() + limit
        state = s.copy(turnDeadline = deadline)
        publish()
        return deadline
    }

    /** This person is at the table. After a missed turn the next one is short: they get the rest of a normal one now. */
    private fun GameState.withThemHere(seat: Int): GameState {
        away.acted(seat)
        val deadline = turnDeadline
        if (seat != current || deadline == null || timedTurn != turnName) return this
        return copy(turnDeadline = deadline + heldBack).also { heldBack = 0.0 }
    }

    /** Whoever asks for more time is there (their phone asks by itself while they are busy, see `TurnWatch`). */
    private fun grantMoreTime(seat: Int) {
        val s = state ?: return
        val deadline = s.turnDeadline ?: return
        if (!isOnline || s.current != seat || extensionsUsed >= LobbyPolicy.extensions) return
        extensionsUsed += 1
        state = s.copy(turnDeadline = deadline + LobbyPolicy.extraTime).withThemHere(seat)
        publish()
        drive()
    }

    override fun askForTime() = handle(Action.MoreTime, mySeat)

    /**
     * This phone is the referee: while it sleeps (a call, the app in the background) nobody can play, so that time belongs to
     * nobody's turn. A little is added, because moves that were sent in the meantime still have to arrive.
     */
    private fun noticeSleep() {
        val now = Clock.now()
        val slept = now - awake
        awake = now
        if (!isOnline || slept <= 5) return
        claimWindow = claimWindow?.let { (id, ends) -> id to maxOf(ends + slept, now + 5) }
        val s = state ?: return
        state = s.copy(turnDeadline = maxOf((s.turnDeadline ?: return) + slept, now + 10))
        publish()
    }

    // MARK: What happens next

    private fun drive() {
        loop?.cancel()
        loop = scope.launch { step() }
    }

    /** Works out what happens next and waits for it. Every change of the game starts this again from the top. */
    private suspend fun step() {
        noticeSleep()
        val s = state ?: return
        when (s.phase) {
            Phase.gameOver -> quiet()
            Phase.handOver -> {
                quiet()
                if (isOnline) { delay(20_000); handle(Action.NextHand, mySeat) }
            }
            Phase.draw, Phase.play -> if (thrownCardIsSettled(s)) turn(state ?: return)
        }
    }

    /** Nothing is being asked and nobody is in a hurry. */
    private fun quiet() { claimOffer = null; hurrying = false }

    /** Goes through everybody who may have the thrown card (see `ClaimDesk`). True when the player in turn can go on. */
    private suspend fun thrownCardIsSettled(s: GameState): Boolean {
        val seat = s.current
        val computer = s.players[seat].let { it.isBot || it.isAway }
        if (desk.sync(s) && !isOnline && AppSettings.askEveryCard) desk.ask(mySeat)
        val id = ClaimDesk.throwID(s)
        val card = s.discard.lastOrNull()
        if (id == null || card == null) { claimOffer = null; return true }
        when (val step = desk.step(s, windowIsOver(s), inTurnPassed = heldDraw == seat)) {
            is ClaimDesk.Step.Give -> {
                claimOffer = null
                val person = !s.players[step.seat].isBot
                // A computer's move needs a moment to be seen; a person gets the card at once.
                delay(if (person) 0 else if (heldDraw == null) pause(Action.Claim) else 150)
                commit(Action.Claim, step.seat, person)
                return false
            }
            is ClaimDesk.Step.Ask -> {
                hurrying = false
                if (isOnline) {
                    val ends = openWindow(id)
                    if (!computer) ensureDeadline()                          // the clock of the person in turn runs on
                    publishAsking(step.seats)
                    if (mySeat in step.seats) offer(card, id, s.lastDiscardBy, LobbyPolicy.claimWindow) else claimOffer = null
                    delay(millis(ends - Clock.now() + 0.1))
                    noticeSleep()                                           // then there is some time left
                    if (windowIsOver(s)) { claimOffer = null; publishAsking(null) }
                    drive()
                } else if (claimOffer?.id != id) {
                    // Against the computer there is no clock. The card lands on the pile first, then the game waits for the answer.
                    delay((450 * AppSettings.gameSpeed.animation).toLong())
                    offer(card, id, s.lastDiscardBy, null)
                }
                return false
            }
            ClaimDesk.Step.Nothing -> {
                claimOffer = null
                // Somebody said yes while the person in turn is still deciding: they get the card when the time is over.
                if (isOnline && !computer && desk.somebodyWants && !windowIsOver(s)) {
                    val ends = openWindow(id)
                    ensureDeadline()
                    delay(millis(ends - Clock.now() + 0.1))
                    drive()
                    return false
                }
                return true
            }
        }
    }

    private fun offer(card: Card, id: Int, from: Int?, seconds: Double?) {
        if (claimOffer?.id != id) claimOffer = ClaimOffer(card, from ?: 0, id, seconds = seconds)
    }

    /** The player in turn: a computer plays (after a pause, so its move can be followed); online a person has a clock. */
    private suspend fun turn(s: GameState) {
        val seat = s.current
        if (s.players[seat].isBot || s.players[seat].isAway) {
            val action = Bot.nextAction(s, seat)
            delay(pause(action))
            commit(action, seat, person = false)
            return
        }
        if (seat == mySeat) hurrying = false
        if (heldDraw == seat) {
            heldDraw = null
            commit(Action.DrawDeck, seat, person = true)
            return
        }
        if (!isOnline) return
        while (true) {
            val left = ensureDeadline() - Clock.now()
            if (left <= 0) break
            delay(millis(left) + 1)
            noticeSleep()                                                   // then there is some time left
        }
        // Time is up: the draw and one discard are played for them, nothing that matters. The second time in a row the
        // computer keeps the seat until they say they are back.
        state = state?.afterTimeout(seat, away) ?: return
        changed()
    }

    override fun close() {
        // The host leaving ends an online game for everybody: the others are told, instead of waiting for ever.
        if (service != null && code != null && state?.phase != Phase.gameOver) service.inBackground { setStatus(code, "abandoned") }
        service?.memory?.forget()
        service?.stopListening()
        if (!isOnline) GameStore.flush()
        stop()
    }

    override fun report(seat: Int) {
        if (service == null || code == null || hostUid == null) return
        val (reported, name) = block(seat) ?: return
        service.inBackground { report(code, hostUid, reported, name) }
    }

    private companion object { const val HISTORY = 40 }
}
