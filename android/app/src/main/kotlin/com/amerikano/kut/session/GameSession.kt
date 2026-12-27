package com.amerikano.kut.session

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.amerikano.core.Action
import com.amerikano.core.Advisor
import com.amerikano.core.Card
import com.amerikano.core.ClaimDesk
import com.amerikano.core.GameState
import com.amerikano.core.Hint
import com.amerikano.core.LobbyPolicy
import com.amerikano.core.Phase
import com.amerikano.core.TurnWatch
import com.amerikano.core.turnName
import com.amerikano.kut.online.Blocked
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** Seconds since 1 January 2001: how an iPhone writes a date, so the times in a shared game mean the same everywhere. */
object Clock {
    const val from1970 = 978_307_200.0
    var now: () -> Double = { System.currentTimeMillis() / 1000.0 - from1970 }
}

enum class Tone { INFO, READY, WARNING }

/** A sentence for the banner: a text key and its values. */
data class CoachMessage(val key: String, val args: List<Any> = emptyList(), val tone: Tone = Tone.INFO) {
    /** The clock of her turn speaks. */
    val isClock get() = key == GameSession.TIME_LEFT || key == GameSession.TIME_ENDS
}

/** "Do you want this card?": somebody threw a card that this player may take out of turn. */
data class ClaimOffer(
    val card: Card,
    /** The seat that threw it. */
    val from: Int,
    /** Which throw this is about (`ClaimDesk.throwID`). */
    val id: Int,
    val started: Double = Clock.now(),
    /** Online the others are waiting, so there is a clock. Null against the computer: the game waits for the answer. */
    val seconds: Double? = null,
)

/** Something is wrong with an online table that the player should be told about. */
enum class TableProblem {
    /** The host has not been heard from for a while (phone locked, app closed, no network). */
    HOST_SILENT,
    /** The host ended the game or left it: there is nothing to wait for. */
    HOST_LEFT,
}

/** What the table talks to: a game this phone referees (`HostSession`) or a seat at somebody else's table (`ClientSession`). */
abstract class GameSession(val scope: CoroutineScope = MainScope()) {
    private var current by mutableStateOf<GameState?>(null)
    var state: GameState?
        get() = current
        protected set(value) {
            noticeWhoLeft(current, value)
            current = value
            stateChanged()
            if (value != null) listener?.invoke(value)
        }

    /** The table on the screen: hears about every new position before it is drawn. */
    var listener: ((GameState) -> Unit)? = null

    /** A message that stays until the player does something. */
    var banner by mutableStateOf<CoachMessage?>(null)
        protected set
    var tableProblem by mutableStateOf<TableProblem?>(null)
        protected set
    var canUndo by mutableStateOf(false)
        protected set
    var claimOffer by mutableStateOf<ClaimOffer?>(null)
        protected set
    /** Online: this player said yes, and the player in turn (who has the first right) has not decided yet. */
    var claimPending by mutableStateOf<Int?>(null)
        protected set
    var hurrying by mutableStateOf(false)
        protected set

    /** The player's own card order, kept so a saved game comes back the way it was. */
    var handOrder: List<Int> = emptyList()
        protected set
    var mySeat: Int = 0
        protected set

    open val isHost get() = true
    open val isOnline get() = false
    open val roomCode: String? get() = null

    abstract fun submit(action: Action)
    abstract fun undo()
    abstract fun close()
    abstract fun answerClaim(take: Boolean)

    /** The player tapped the thrown card although nobody asked: it does not obviously help, but it is their decision. */
    val canAskAboutThrownCard: Boolean
        get() = claimOffer == null && claimPending == null && state?.claimEligibleSeats()?.contains(mySeat) == true

    open fun askAboutThrownCard() {
        val s = state ?: return
        if (!canAskAboutThrownCard) return
        claimOffer = ClaimOffer(s.discard.last(), s.lastDiscardBy ?: 0, ClaimDesk.throwID(s) ?: return)
    }

    /** Against the computer: the others finish their moves at once. */
    open val canHurry get() = false
    open fun hurry() {}
    /** Against the computer, after the last hand: the same players go on for one more, with the scores as they are. */
    open val canPlayExtraHand get() = false
    open fun playExtraHand() {}

    /** Online: the people at the table can be reported, which also blocks them. */
    open val canReport get() = false
    open fun report(seat: Int) {}

    open fun updateHandOrder(ids: List<Int>) { handOrder = ids }

    /** The coach's suggestion. Never plays anything. */
    fun hint(): Hint? = state?.let { Advisor.hint(it, mySeat) }

    // MARK: Names (online)

    /** What everybody at the table is really called, by seat. Reports and the other phones get these names. */
    private var realNames: List<String> = emptyList()
    /** Seats that are only called "Player 2" on this phone (see `Blocked`). It stays that way at this table: a computer that takes over keeps the name of the person who left. */
    private val nameless = HashSet<Int>()

    /** Takes a position in which the names are real and gives back the one this phone shows. */
    protected fun adopt(s: GameState): GameState {
        realNames = s.players.map { it.name }
        return hidingNames(s)
    }

    private fun hidingNames(s: GameState): GameState {
        for (p in s.players) if (p.id != mySeat && Blocked.hides(realNames.getOrElse(p.id) { p.name }, p.uid)) nameless += p.id
        return s.withNames { if (it in nameless) Blocked.standIn(it) else null }
    }

    /** For the other phones: each of them decides for itself which names it shows. */
    protected fun withRealNames(s: GameState): GameState = s.withNames { if (it in nameless) realNames.getOrNull(it) else null }

    private fun GameState.withNames(name: (Int) -> String?): GameState =
        if (nameless.isEmpty()) this else copy(players = players.map { p -> name(p.id)?.let { p.copy(name = it) } ?: p })

    /** Blocks the person in this seat: their name disappears at once. Returns their account and what a report calls them. */
    protected fun block(seat: Int): Pair<String, String>? {
        val s = state ?: return null
        val p = s.players.getOrNull(seat)?.takeIf { it.id != mySeat } ?: return null
        val uid = p.uid ?: return null
        Blocked.add(uid, p.name)
        state = hidingNames(s)
        return uid to realNames.getOrElse(seat) { p.name }
    }

    // MARK: Somebody leaves (online)

    /** Who has left: a computer plays in their seat. */
    private val left = mutableStateListOf<String>()
    /** Said while the others play, so it never hides what she has to do in her own turn. */
    val whoLeft: String? get() = left.firstOrNull()
    /** Since when it can be read. */
    private var leftShown = 0.0

    private fun noticeWhoLeft(old: GameState?, new: GameState?) {
        if (!isOnline || old == null || new == null) return
        val gone = new.players.filter { it.isBot && old.players.getOrNull(it.id)?.isBot == false }.map { it.name }
        if (left.isEmpty()) leftShown = Clock.now()
        left += gone
        if (left.isEmpty() || isHers(old) == isHers(new)) return
        // Her turn begins: it has been said, unless there was no time to read it. Then it comes back after her turn.
        if (isHers(new) && Clock.now() - leftShown > 5) left.removeAt(0)
        leftShown = Clock.now()
    }

    private fun isHers(s: GameState) = s.current == mySeat && (s.phase == Phase.draw || s.phase == Phase.play)

    private fun stateChanged() {
        val s = state
        if (claimPending != null && claimPending != s?.let { ClaimDesk.throwID(it) }) claimPending = null
        watchTheClock()
    }

    // MARK: The clock of her turn (online)

    private val watch = TurnWatch()
    private var clock: Job? = null
    /** The longest time a turn can begin with at this table. */
    protected open val fullTurn: Double get() = LobbyPolicy.turnLimit(quick = false)
    /** Asks the referee for more time. */
    protected open fun askForTime() {}

    /**
     * She did something. Nobody who is busy is hurried: when the time gets short, this phone asks for more by itself, and at once when
     * she is being reminded. `reading`: she looks at the tray or at a panel, where people think longer before the next tap.
     */
    fun touched(reading: Boolean = false) {
        watch.touched(Clock.now(), reading)
        if (reminded) watchTheClock()
    }

    private val reminded get() = banner.let { it != null && it.isClock }

    private fun watchTheClock() {
        clock?.cancel()
        val s = state
        val deadline = s?.turnDeadline
        if (!isOnline || s == null || deadline == null || !isHers(s)) return remind(null)
        clock = scope.launch {
            while (isActive) when (val step = watch.step(s.turnName, deadline, fullTurn, drawing = s.phase == Phase.draw, now = Clock.now())) {
                is TurnWatch.Step.Wait -> { remind(null); delay(millis(step.seconds) + 1) }
                TurnWatch.Step.Ask -> { remind(null); askForTime() }
                is TurnWatch.Step.Remind -> { remind(CoachMessage(if (watch.canAsk) TIME_LEFT else TIME_ENDS, listOf(step.seconds), Tone.WARNING)); delay(millis(step.wait) + 1) }
            }
        }
    }

    private fun remind(message: CoachMessage?) {
        if (message == null) { if (reminded) banner = null; return }
        if (!reminded) Feedback.yourTurn()
        if (banner != message) banner = message
    }

    protected fun stop() = scope.cancel()

    companion object {
        /** So many seconds are left, and she can have more. */
        const val TIME_LEFT = "online.timeLeft"
        /** She has had more time twice: after so many seconds the computer plays for her. */
        const val TIME_ENDS = "online.timeEnds"
        fun millis(seconds: Double): Long = (seconds * 1000).toLong().coerceAtLeast(0)
    }
}
