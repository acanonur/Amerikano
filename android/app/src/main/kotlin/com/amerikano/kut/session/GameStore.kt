package com.amerikano.kut.session

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.amerikano.core.Contract
import com.amerikano.core.GameJson
import com.amerikano.core.GameState
import com.amerikano.core.Phase
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.sync.Mutex
import kotlinx.coroutines.sync.withLock
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import java.io.File

/** What the home screen shows about the unfinished game. */
@Serializable
data class SavedSummary(val handIndex: Int, val handCount: Int, val contract: Contract, val playerNames: List<String>)

@Serializable
private data class SavedGame(val version: Int = 1, val state: GameState, val mySeat: Int, val order: List<Int>, val summary: SavedSummary)

/** Saves games against the computer after every move, so nothing is lost when the phone rings or the app is closed. */
object GameStore {
    var savedSummary: SavedSummary? by mutableStateOf(null)
        private set

    private var file: File? = null
    private var pending: SavedGame? = null
    private var waiting: Job? = null
    private val scope: CoroutineScope = MainScope()
    private val writing = Mutex()

    fun open(file: File) {
        this.file = file
        pending = null
        savedSummary = read()?.summary
    }

    fun save(state: GameState, mySeat: Int, order: List<Int>) {
        val summary = SavedSummary(state.handIndex, state.handCount, state.contract, state.players.map { it.name })
        pending = SavedGame(state = state, mySeat = mySeat, order = order, summary = summary)
        savedSummary = summary
        waiting?.cancel()
        waiting = scope.launch {
            delay(300)
            val game = pending ?: return@launch
            pending = null
            withContext(Dispatchers.IO) { writing.withLock { write(game) } }
        }
    }

    /** Writes a waiting save right now (the app goes to the background). */
    fun flush() {
        waiting?.cancel()
        val game = pending ?: return
        pending = null
        write(game)
    }

    /** The unfinished game, or null when there is none (or it cannot be read). */
    fun resume(): HostSession? {
        flush()
        val game = read()
        if (game == null) { clear(); return null }
        return HostSession(game.state, game.mySeat, handOrder = game.order)
    }

    fun clear() {
        waiting?.cancel()
        pending = null
        file?.delete()
        savedSummary = null
    }

    @Synchronized
    private fun write(game: SavedGame) {
        val target = file ?: return
        // First a second file, then the exchange: a phone that dies in between still has the old game.
        val fresh = File(target.path + ".new")
        runCatching {
            fresh.writeText(GameJson.encodeToString(SavedGame.serializer(), game))
            fresh.renameTo(target)
        }
    }

    private fun read(): SavedGame? = runCatching {
        GameJson.decodeFromString(SavedGame.serializer(), file!!.readText())
    }.getOrNull()?.takeIf { it.version == 1 && it.state.phase != Phase.gameOver }
}
