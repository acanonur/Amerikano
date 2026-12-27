@file:OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)

package com.amerikano.kut

import com.amerikano.core.Bot
import com.amerikano.core.GameState
import com.amerikano.core.Move
import com.amerikano.core.Phase
import com.amerikano.core.RuleConfig
import com.amerikano.kut.online.Lobby
import com.amerikano.kut.online.Room
import com.amerikano.kut.session.GameSession
import com.amerikano.kut.session.TableProblem
import com.amerikano.kut.settings.AppSettings
import com.amerikano.kut.settings.GameSpeed
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.MainScope
import kotlinx.coroutines.asCoroutineDispatcher
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.test.setMain
import java.io.File
import java.util.concurrent.Executors
import kotlin.system.exitProcess

/**
 * Somebody with an Android phone at an online table, without the phone: the lobby, the referee, the guest and the way back to a
 * table are the app's own code, only the network is `PlainNet`. So a real iPhone app can play with it on a Mac, where no Android
 * emulator runs (Tools/ios_together.py). Two of them can also play with each other.
 *
 *     java -jar other-phone.jar <Anna or Berta> <folder in which they tell each other what a screen cannot show>
 */
fun main(args: Array<String>) {
    val (me, folder) = args
    Dispatchers.setMain(Executors.newSingleThreadExecutor().asCoroutineDispatcher())
    L10n.turkish = true
    AppSettings.gameSpeed = GameSpeed.fast
    val phone = OtherPhone(me, File(folder))
    exitProcess(try { runBlocking(Dispatchers.Main) { phone.play() }; 0 } catch (e: Throwable) { phone.giveUp(e); 1 })
}

/** The same meeting as in UITests/PlaysTogetherTests.swift. */
private class OtherPhone(private val me: String, private val folder: File) {
    private val other = if (me == "Anna") "Berta" else "Anna"
    private val memory = File(folder, "table-of-$me.json").apply { delete() }
    private lateinit var account: PlainNet.SignedIn
    private lateinit var net: PlainNet
    /** Everything that runs in the app. It ends when the phone closes the app. */
    private var app = MainScope()

    suspend fun play() {
        account = PlainNet.signIn(me)
        net = PlainNet(account, memory)
        strangersPlayAWholeHand()
        friendsAtTheTableOf("Anna")
        friendsAtTheTableOf("Berta")
        delay(1_000)                                             // the last letters to the server
        println("PLAYED: $me has met $other at three tables")
    }

    // MARK: A random table

    /** Anna opens it, Berta finds it, it starts by itself. They play a hand; then Berta leaves and Anna is told. */
    private suspend fun strangersPlayAWholeHand() {
        if (me == "Berta") hear("Anna waits at a random table", 900)
        val lobby = lobby(net.quickMatch(account.user))
        if (me == "Anna") tell("waits at a random table")
        val table = sitDown(lobby)
        see("the end of the hand", 1_800) { table.winner != null }
        val hers = table.winner!!; val others = exchange("winner", hers)
        check(hers == others) { "$me reads that $hers has won, $other reads $others" }
        val thrown = exchange("thrown", table.thrown.joinToString("\n")).lines()
        for (card in thrown.dropLast(1)) check(card in table.seen) { "$other has thrown $card, but $me has never seen it: ${table.seen}" }
        println("PLAYED: $me: $hers went out, ${thrown.size} cards of $other have arrived")

        see("the second hand", 90) { table.state.handIndex == 1 && table.state.phase == Phase.draw }
        table.aTurn()
        if (me == "Anna") see("that $other has left", 300) { table.session.whoLeft == other }
        table.leave()
    }

    // MARK: A table with a code

    /** The host opens it, the guest types the code. Both phones close the app in the middle of the game and come back. */
    private suspend fun friendsAtTheTableOf(host: String) {
        val here = "at the table of $host"
        val room = if (me == host) net.createRoom(account.user, RuleConfig(handsToPlay = 4), 4, isPublic = false, quick = false).also { tell("has opened a table", it.code) }
        else net.joinRoom(hear("$host has opened a table", 600).lowercase(), account.user)
        val lobby = lobby(room)
        var table = sitDown(lobby)
        table.aTurn()

        for (person in listOf(host, if (host == "Anna") "Berta" else "Anna")) {
            if (person == me) {
                table.waitForMyTurn()                             // then the other one is not in the middle of a move
                closeTheApp()
                tell("has closed the app $here")
                if (me == host) hear("$other cannot reach the host", 300)
                table = openTheAppAgain(room.code)
                tell("is back $here")
            } else {
                hear("$person has closed the app $here", 600)
                if (person == host) {
                    see("that the host is silent", 120) { table.session.tableProblem == TableProblem.HOST_SILENT }
                    tell("cannot reach the host")
                }
                hear("$person is back $here", 300)
                see("a table that goes on", 60) { table.session.tableProblem == null }
            }
            table.aTurn()
        }

        if (host == "Berta") {
            if (me == "Anna") {
                table.session.report(table.state.players.single { it.name == other }.id)
                see("another name for her", 20) { table.state.players.none { it.name == other } && table.state.players.any { it.name.startsWith(L("common.player") + " ") } }
                tell("has blocked her")
            } else hear("Anna has blocked her", 600)
        }
        if (me != host) see("that the table is closed", 600) { table.session.tableProblem == TableProblem.HOST_LEFT }
        table.leave()
    }

    private fun lobby(room: Room) = Lobby(room, account.user, net, scope = scope(), gameScope = ::scope)
    /** Ends with the app. */
    private fun scope() = CoroutineScope(app.coroutineContext + kotlinx.coroutines.SupervisorJob(app.coroutineContext[kotlinx.coroutines.Job]))

    private suspend fun sitDown(lobby: Lobby): Table {
        see("both people", 300) { lobby.room.people.map { it.name }.sorted() == listOf("Anna", "Berta") }
        if (lobby.isHost && !lobby.room.quick) lobby.start()
        see("the first cards", 120) { lobby.started?.state != null }
        return Table(lobby.started!!)
    }

    /** As in MainActivity: before the phone can close the app, it is stopped. Nobody at the table is told anything. */
    private fun closeTheApp() {
        net.memory.flush()
        app.cancel()
        net.stopListening()
    }

    private suspend fun openTheAppAgain(code: String): Table {
        app = MainScope()
        net = PlainNet(account, memory)
        net.memory.look(account.user.uid, net)                    // the home screen
        see("the way back", 30) { net.memory.open?.code == code }
        val session = checkNotNull(net.memory.goBack(net.memory.open!!, account.user.uid, net, scope())) { "there is no way back" }
        see("the cards", 30) { session.state != null }
        return Table(session)
    }

    // MARK: At the table

    /** What this person sees at a table, and what they do there: they play sensibly with what is on their own screen. */
    private inner class Table(val session: GameSession) {
        val state: GameState get() = session.state!!
        /** The cards this person has thrown, and those of the other one, in the first hand. */
        val thrown = ArrayList<String>()
        val seen = ArrayList<String>()
        /** Who went out in the first hand. */
        var winner: String? = null
        private val known = HashSet<Int>()
        private var newest = -1
        private var plays = true
        private val eyes = scope()

        init {
            session.listener = ::look
            look(state)
            eyes.launch { while (isActive) { delay(1_200); if (plays) think() } }
        }

        private fun look(s: GameState) {
            check(s.eventSeq >= newest) { "the game has gone back from move $newest to ${s.eventSeq}" }
            newest = s.eventSeq
            val people = s.players.filter { !it.isBot }
            check(people.all { it.name == me || it.name == other || it.name.startsWith(L("common.player") + " ") }) { "strangers see more than the first name: ${people.map { it.name }}" }
            if (!session.isHost && (s.phase == Phase.draw || s.phase == Phase.play)) {
                check(s.players.all { p -> p.id == session.mySeat || p.hand.all { it.isHidden } } && s.deck.all { it.isHidden } && s.seed == null) { "the host has sent cards that $me may not see" }
            }
            if (s.handIndex == 0) for (move in s.moves.orEmpty()) if (move.kind == Move.Kind.discard && known.add(move.seq)) {
                val card = L10n.cardName(move.card!!).lowercase()
                if (move.seat == session.mySeat) thrown += card else if (s.players[move.seat].name == other) seen += card
            }
            if (s.phase == Phase.handOver && s.handIndex == 0) winner = s.players[s.lastWinnerSeat!!].name
        }

        private var answered: Any? = null
        private var answeredAt = 0L

        private fun think() {
            val s = session.state ?: return
            if (session.claimOffer != null) return session.answerClaim(Bot.wantsClaim(s, session.mySeat))
            if (s.current != session.mySeat || s.phase != Phase.draw && s.phase != Phase.play || session.tableProblem != null) return
            // The answer of the referee takes a moment. If it never comes, the move was too late, and she thinks again.
            val now = listOf(s.handIndex, s.phase, s.moves?.lastOrNull()?.seq)
            if (now == answered && System.currentTimeMillis() - answeredAt < 8_000) return
            answered = now
            answeredAt = System.currentTimeMillis()
            session.submit(Bot.nextAction(s, session.mySeat))
        }

        private val turns get() = state.let { it.handIndex * 100 + it.players[session.mySeat].turnsTaken }

        /** Until this person has had one more turn. */
        suspend fun aTurn() {
            val before = turns
            see("a turn of $me", 600) { goesOn() && turns > before && state.current != session.mySeat }
        }

        suspend fun waitForMyTurn() {
            plays = false
            see("the turn of $me", 600) { goesOn() && state.current == session.mySeat && state.phase == Phase.draw && session.claimOffer == null }
        }

        /** Without this a table that was closed by mistake would not be noticed: the clock of the referee plays for everybody. */
        private fun goesOn(): Boolean {
            check(session.tableProblem != TableProblem.HOST_LEFT) { "$me is told that the host has left, but nobody has" }
            return true
        }

        fun leave() {
            eyes.cancel()
            session.close()
        }
    }

    // MARK: Telling each other

    private suspend fun see(what: String, seconds: Int, there: () -> Boolean) {
        val end = System.currentTimeMillis() + seconds * 1_000
        while (!there()) {
            check(System.currentTimeMillis() < end) { "$me does not see $what" }
            check(!File(folder, "letters/$other has given up").exists()) { "$me waits in vain for $what" }
            delay(200)
        }
    }

    private fun tell(what: String, more: String = "") {
        println("PLAYED: $me $what ${more.replace("\n", ", ")}")
        val letters = File(folder, "letters").apply { mkdirs() }
        val letter = File(letters, ".$me").apply { writeText(more) }
        letter.renameTo(File(letters, "$me $what"))
    }

    private suspend fun hear(letter: String, seconds: Int): String {
        val file = File(folder, "letters/$letter")
        see(letter, seconds) { file.exists() }
        return file.readText()
    }

    private suspend fun exchange(what: String, words: String): String { tell(what, words); return hear("$other $what", 120) }

    fun giveUp(e: Throwable) { e.printStackTrace(System.out); tell("has given up", "$e") }
}
