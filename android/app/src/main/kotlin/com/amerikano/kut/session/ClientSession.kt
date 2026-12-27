package com.amerikano.kut.session

import com.amerikano.core.Action
import com.amerikano.core.ClaimDesk
import com.amerikano.core.GameState
import com.amerikano.core.LobbyPolicy
import com.amerikano.core.Phase
import com.amerikano.kut.online.Room
import com.amerikano.kut.online.TableService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch

/** A seat at a table that somebody else's phone referees: it sees only its own cards and sends its moves. */
class ClientSession(
    private val service: TableService, private val code: String, private val uid: String, scope: CoroutineScope = MainScope(),
) : GameSession(scope) {
    /** The last heartbeat of the host and when it arrived here (by this phone's clock, so a wrong clock cannot matter). */
    private var lastBeat: Double? = null
    private var lastBeatArrived = Clock.now()
    /** Until when she has only just sat down. */
    private var arrival = Clock.now() + 15
    /** A random table: shorter turns. */
    private var quick = false
    private var answeredThrow: Int? = null
    private var offerTimer: Job? = null

    override val isHost get() = false
    override val isOnline get() = true
    override val roomCode get() = code
    override val canReport get() = true

    private val gameIsOver get() = state?.phase == Phase.gameOver

    init {
        service.listenView(code, uid) { s ->
            s.players.firstOrNull { it.uid == uid }?.let {
                mySeat = it.id
                // The computer has played for her while the phone had closed the app: here she is again. (The first view can be an old one.)
                if (it.isAway && Clock.now() < arrival) { arrival = 0.0; submit(Action.ImBack) }
            }
            state = adopt(s)
            if (gameIsOver) service.memory.forget() else service.memory.keep(code, uid)
            refreshOffer(s)
        }
        service.listenRoom(code) { roomChanged(it) }
        scope.launch {
            while (isActive) {
                val before = Clock.now()
                delay(5_000)
                // This phone was asleep itself: the host was not silent, nobody was listening.
                if (Clock.now() - before > 15) lastBeatArrived = Clock.now()
                if (!gameIsOver && tableProblem != TableProblem.HOST_LEFT && Clock.now() - lastBeatArrived > HOST_SILENCE) tableProblem = TableProblem.HOST_SILENT
            }
        }
    }

    /** The host says whom it is asking (`GameState.asking`); the question disappears when the time is over. */
    private fun refreshOffer(s: GameState) {
        val id = ClaimDesk.throwID(s)
        if (id == null || id == answeredThrow || s.asking?.contains(mySeat) != true) {
            offerTimer?.cancel()
            claimOffer = null
            return
        }
        if (claimOffer?.id == id) return
        claimOffer = ClaimOffer(s.discard.last(), s.lastDiscardBy ?: 0, id, seconds = LobbyPolicy.claimWindow)
        offerTimer?.cancel()
        offerTimer = scope.launch {
            delay(millis(LobbyPolicy.claimWindow))
            if (claimOffer?.id == id) claimOffer = null
        }
    }

    override fun answerClaim(take: Boolean) {
        val offer = claimOffer ?: return
        answeredThrow = offer.id
        offerTimer?.cancel()
        claimOffer = null
        if (take) claimPending = offer.id
        submit(if (take) Action.Claim else Action.PassClaim)
    }

    private fun roomChanged(room: Room?) {
        if (tableProblem == TableProblem.HOST_LEFT || gameIsOver) return
        // The room is gone, or the host left while the game was still going: nothing more will happen.
        // ("finished" is the normal end of a game; the host's last move may arrive after the room changed.)
        if (room == null || room.status == "abandoned") { tableProblem = TableProblem.HOST_LEFT; service.memory.forget(); return }
        quick = room.quick
        if (room.hostSeenAt != lastBeat) {
            lastBeat = room.hostSeenAt
            lastBeatArrived = Clock.now()
            if (tableProblem == TableProblem.HOST_SILENT) tableProblem = null
        }
    }

    override fun submit(action: Action) = service.send(code, uid, action)
    override val fullTurn get() = LobbyPolicy.turnLimit(quick)
    override fun askForTime() = service.send(code, uid, Action.MoreTime)
    override fun undo() { banner = CoachMessage("coach.noUndoOnline") }

    override fun report(seat: Int) {
        val (reported, name) = block(seat) ?: return
        service.inBackground { report(code, uid, reported, name) }
    }

    override fun close() {
        // Leaving a running game: the computer takes the seat so the others can finish.
        if (tableProblem != TableProblem.HOST_LEFT && !gameIsOver) service.send(code, uid, Action.LeaveTable)
        service.memory.forget()
        service.stopListening()
        stop()
    }

    companion object {
        /** How long the host's heartbeat (every 10 s) may be missing before the player is told. */
        const val HOST_SILENCE = 45.0
    }
}
