package com.amerikano.kut.screens

import androidx.activity.compose.BackHandler
import androidx.compose.animation.Crossfade
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.amerikano.core.GameState
import com.amerikano.core.PlayerState
import com.amerikano.kut.game.GameScreen
import com.amerikano.kut.online.Account
import com.amerikano.kut.online.AppUser
import com.amerikano.kut.online.Lobby
import com.amerikano.kut.online.Room
import com.amerikano.kut.online.RoomService
import com.amerikano.kut.online.TableMemory
import com.amerikano.kut.session.GameSession
import com.amerikano.kut.session.GameStore
import com.amerikano.kut.session.HostSession
import com.amerikano.kut.ui.OverlayHost
import com.amerikano.kut.ui.anim

enum class Page { NEW_GAME, ONLINE, HOW_TO, SETTINGS, DELETE_ACCOUNT }

/** Where the player is. Lives as long as the app, so nothing is lost when the phone builds the screen again. */
object Nav {
    private val pages = mutableStateListOf<Page>()
    val page: Page? get() = pages.lastOrNull()
    var lobby by mutableStateOf<Lobby?>(null)
        private set
    var game by mutableStateOf<GameSession?>(null)
        private set

    fun open(page: Page) { pages.add(page) }
    fun back() { pages.removeLastOrNull() }
    fun home() { pages.clear() }

    /** A new game replaces the saved one: the home screen asks first. */
    var asksToReplace by mutableStateOf(false)
    fun newGame() { home(); if (GameStore.savedSummary != null) asksToReplace = true else open(Page.NEW_GAME) }

    fun wait(at: Lobby) { lobby = at }
    fun leaveLobby() { lobby?.leave(); lobby = null }

    /** To the online table she was sitting at when the phone closed the app. */
    fun goBack(table: Room, user: AppUser) {
        val service = RoomService()
        if (table.status == "lobby") wait(Lobby(table, user, service)) else TableMemory.phone.goBack(table, user.uid, service)?.let(::play)
    }

    fun play(session: GameSession) { leaveLobby(); home(); game = session }
    fun leaveGame() { game = null }

    /** The same players and rules again (only against the computer). */
    fun playAgain(old: GameSession) {
        val s = old.state ?: return
        old.close()
        game = HostSession(GameState.new(s.players.map { PlayerState(it.id, it.name, it.uid, it.isBot, it.botLevel) }, s.config), old.mySeat)
    }
}

private sealed interface Place {
    data object Login : Place
    data class Shell(val page: Page?) : Place
    data class Waiting(val lobby: Lobby) : Place
    data class Table(val game: GameSession) : Place
}

@Composable
fun App() = OverlayHost {
    val game = Nav.game
    val lobby = Nav.lobby
    val place = if (game != null) Place.Table(game) else if (Account.user == null) Place.Login else if (lobby != null) Place.Waiting(lobby) else Place.Shell(Nav.page)
    BackHandler(place is Place.Shell && place.page != null) { Nav.back() }
    Crossfade(place, animationSpec = anim(180), label = "page") { at ->
        when (at) {
            Place.Login -> LoginScreen()
            is Place.Table -> GameScreen(at.game, onExit = Nav::leaveGame, onReplay = if (at.game.isOnline) null else ({ Nav.playAgain(at.game) }))
            is Place.Waiting -> LobbyScreen(at.lobby, onStart = Nav::play, onBack = Nav::leaveLobby)
            is Place.Shell -> when (at.page) {
                null -> HomeScreen()
                Page.NEW_GAME -> NewGameScreen(Nav::back, Nav::play)
                Page.ONLINE -> OnlineScreen(Nav::back, Nav::wait)
                Page.HOW_TO -> HowToScreen(Nav::back)
                Page.SETTINGS -> SettingsScreen(Nav::back)
                Page.DELETE_ACCOUNT -> DeleteAccountScreen(Nav::back)
            }
        }
    }
}
