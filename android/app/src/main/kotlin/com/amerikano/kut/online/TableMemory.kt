package com.amerikano.kut.online

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.amerikano.core.GameState
import com.amerikano.core.withAway
import com.amerikano.kut.session.ClientSession
import com.amerikano.kut.session.Clock
import com.amerikano.kut.session.GameSession
import com.amerikano.kut.session.HostSession
import com.amerikano.kut.session.SaveFile
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.MainScope
import kotlinx.serialization.Serializable
import java.io.File

/**
 * The online table this person sits at. A phone closes apps in the background: for a call, for want of memory, or because somebody
 * wiped it away. That is not leaving the table, so the home screen shows the way back for as long as the table is open. The phone
 * of the host is the referee, so there the whole game is kept.
 */
class TableMemory {
    @Serializable
    data class Kept(
        val code: String, val uid: String,
        /** When something last happened at the table. */
        val at: Double,
        /** Only on the phone of the host, once the game has begun. */
        val state: GameState? = null, val seat: Int = 0, val order: List<Int> = emptyList(),
    )

    private val file = SaveFile(Kept.serializer())
    internal var kept: Kept? = null
        private set
    private var looking: TableService? = null
    /** The table she can go back to. The home screen looks for it. */
    var open by mutableStateOf<Room?>(null)
        internal set

    fun load(file: File) { kept = this.file.open(file) }
    fun flush() = file.flush()

    fun keep(code: String, uid: String, state: GameState? = null, seat: Int = 0, order: List<Int> = emptyList()) {
        kept = Kept(code, uid, Clock.now(), state, seat, order).also(file::save)
    }

    /**
     * One person has one seat: the one at another table is given up. The way back is no longer needed, and the home screen must stop
     * looking: it would take the game that starts here for one without a referee.
     */
    fun sitDown(code: String, uid: String, service: TableService) {
        stopLooking()
        kept?.takeIf { it.code != code }?.let { giveUp(it, service) }
        keep(code, uid)
    }

    private fun giveUp(k: Kept, service: TableService) {
        forget()
        service.inBackground { if (k.state != null) setStatus(k.code, "abandoned") else leaveRoom(k.code, k.uid) }
    }

    /** She has left, or the table is closed. */
    fun forget() {
        stopLooking()
        kept = null
        file.clear()
    }

    /** The home screen is there: is this person still sitting at a table? */
    fun look(uid: String, service: TableService) {
        val k = kept?.takeIf { it.uid == uid } ?: return
        stopLooking()
        if (Clock.now() - k.at > TOO_LATE) return giveUp(k, service)
        looking = service
        service.listenRoom(k.code) { room ->
            if (room?.isFromBefore(uid) == true) return@listenRoom
            if (room?.isOpenWith(uid) != true) forget()
            else if (room.status == "playing" && room.hostUid == uid && k.state == null) {
                // The phone was gone before it had written down the game it referees: the others are told, so nobody waits for ever.
                forget()
                service.inBackground { setStatus(k.code, "abandoned") }
            } else open = room
        }
    }

    fun stopLooking() {
        looking?.stopListening()
        looking = null
        open = null
    }

    /** Back to the running game, as the referee or as a guest. */
    fun goBack(room: Room, uid: String, service: TableService, scope: CoroutineScope = MainScope()): GameSession? {
        val k = kept ?: return null
        stopLooking()
        if (room.hostUid != uid) return ClientSession(service, room.code, uid, scope)
        // Nobody could play while the referee was gone, so the person in turn gets the full time again.
        val state = (k.state ?: return null).withAway(k.seat, false).copy(turnDeadline = null)
        return HostSession(state, k.seat, service, room.code, uid, k.order, room.quick, scope)
    }

    companion object {
        /** Half an hour later the others have long gone. */
        const val TOO_LATE = 30 * 60.0
        /** The table this phone sits at. */
        val phone = TableMemory()
    }
}
