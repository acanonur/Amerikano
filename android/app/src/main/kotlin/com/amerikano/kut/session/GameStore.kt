package com.amerikano.kut.session

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.amerikano.core.Contract
import com.amerikano.core.GameState
import com.amerikano.core.Phase
import kotlinx.serialization.Serializable
import java.io.File

/** What the home screen shows about the unfinished game. */
@Serializable
data class SavedSummary(val handIndex: Int, val handCount: Int, val contract: Contract, val playerNames: List<String>)

@Serializable
private data class SavedGame(val version: Int = 1, val state: GameState, val mySeat: Int, val order: List<Int>, val summary: SavedSummary) {
    val canGoOn get() = version == 1 && state.phase != Phase.gameOver
}

/** Saves games against the computer after every move, so nothing is lost when the phone rings or the app is closed. */
object GameStore {
    var savedSummary: SavedSummary? by mutableStateOf(null)
        private set

    private val file = SaveFile(SavedGame.serializer())

    fun open(file: File) { savedSummary = this.file.open(file)?.takeIf { it.canGoOn }?.summary }

    fun save(state: GameState, mySeat: Int, order: List<Int>) {
        val summary = SavedSummary(state.handIndex, state.handCount, state.contract, state.players.map { it.name })
        savedSummary = summary
        file.save(SavedGame(state = state, mySeat = mySeat, order = order, summary = summary))
    }

    /** Writes a waiting save right now (the app goes to the background). */
    fun flush() = file.flush()

    /** The unfinished game, or null when there is none (or it cannot be read). */
    fun resume(): HostSession? {
        flush()
        val game = file.read()?.takeIf { it.canGoOn }
        if (game == null) { clear(); return null }
        return HostSession(game.state, game.mySeat, handOrder = game.order)
    }

    fun clear() {
        file.clear()
        savedSummary = null
    }
}
