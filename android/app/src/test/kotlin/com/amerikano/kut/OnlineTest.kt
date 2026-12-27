@file:OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)

package com.amerikano.kut

import com.amerikano.core.Action
import com.amerikano.core.Bot
import com.amerikano.core.GameState
import com.amerikano.core.LobbyPolicy
import com.amerikano.core.Phase
import com.amerikano.core.PlayerState
import com.amerikano.core.RuleConfig
import com.amerikano.core.applying
import com.amerikano.kut.game.TableState
import com.amerikano.kut.online.Blocked
import com.amerikano.kut.online.Lobby
import com.amerikano.kut.online.Room
import com.amerikano.kut.online.TableMemory
import com.amerikano.kut.session.ClientSession
import com.amerikano.kut.session.Clock
import com.amerikano.kut.session.CoachMessage
import com.amerikano.kut.session.GameSession
import com.amerikano.kut.session.HostSession
import com.amerikano.kut.session.TableProblem
import com.amerikano.kut.session.Tone
import com.amerikano.kut.text.L
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.cancel
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.resetMain
import kotlinx.coroutines.test.runTest
import kotlinx.coroutines.test.setMain
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

/** Whole online games between phones that only talk through the (pretended) network. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [36])
class OnlineTest {
    private lateinit var net: FakeNet
    private val open = ArrayList<CoroutineScope>()
    private val lobbies = HashMap<Lobby, CoroutineScope>()
    /** Seconds in which all phones slept: the time goes on, but nothing runs and nothing arrives. */
    private var slept = 0.0

    private fun online(test: suspend TestScope.() -> Unit) = runTest {
        Clock.now = { 800_000_000 + slept + currentTime / 1000.0 }
        net = FakeNet(scope())
        Blocked.clear()                                  // all pretended phones share one list; nobody can block themselves
        try { test() } finally { open.forEach { it.coroutineContext[Job]?.cancel() }; Blocked.clear() }
    }

    private fun TestScope.scope() = CoroutineScope(StandardTestDispatcher(testScheduler) + Job()).also { open += it }
    private fun TestScope.lobby(phone: FakeNet.Phone, room: Room) = scope().let { mine -> Lobby(room, phone.user, phone, scope = mine, gameScope = { scope() }).also { lobbies[it] = mine } }
    private suspend fun waitFor(seconds: Int, what: String, done: () -> Boolean) {
        repeat(seconds * 4) { if (done()) return; delay(250) }
        assertTrue("$what did not happen within $seconds s", done())
    }

    /** Changes with every move. */
    private fun GameState.position() = listOf(handIndex, phase.ordinal, current, moves?.lastOrNull()?.seq)

    /** Somebody who holds the phone and plays sensibly, seeing only what their own phone shows. */
    private fun TestScope.person(session: GameSession, thinking: Long = 1_500, claims: Boolean = true) = scope().launch {
        var seen: List<Int?>? = null
        while (isActive) {
            delay(thinking)
            session.claimOffer?.let { session.answerClaim(claims && it.id % 2 == 0) }
            val s = session.state ?: continue
            if (s.phase == Phase.gameOver || s.position() == seen) continue
            if (s.phase == Phase.handOver) { session.submit(Action.NextHand); seen = s.position(); continue }
            if (s.current == session.mySeat && s.players[session.mySeat].hand.isNotEmpty()) { session.submit(Bot.nextAction(s, session.mySeat)); seen = s.position() }
        }
    }

    private suspend fun TestScope.friendsTable(seats: Int = 3, people: List<String> = listOf("Ayla", "Beren")): List<GameSession> {
        val phones = people.map { net.phone(it) }
        val room = phones[0].createRoom(phones[0].user, RuleConfig(handsToPlay = 4), 4, isPublic = false, quick = false)
        val lobbies = phones.map { lobby(it, if (it === phones[0]) room else it.joinRoom(room.code.lowercase(), it.user)) }
        delay(1_000)
        lobbies[0].setComputers(seats - people.size)
        delay(1_000)
        assertEquals(seats - people.size, lobbies.last().emptySeats)
        lobbies[0].start()
        waitFor(5, "the start") { lobbies.all { it.started?.state != null } }
        return lobbies.map { it.started!! }
    }

    @Test fun `two strangers meet at a random table that starts by itself and play to the end`() = online {
        val a = net.phone("Ayla"); val b = net.phone("Beren")
        val first = lobby(a, a.quickMatch(a.user))
        delay(5_000)
        val second = lobby(b, b.quickMatch(b.user))
        assertEquals("the same table", first.room.code, second.room.code)
        waitFor(LobbyPolicy.quickWait.toInt() + 15, "the start") { first.started != null && second.started?.state != null }
        val host = first.started as HostSession; val guest = second.started as ClientSession
        assertEquals("computers fill the table", LobbyPolicy.quickTableSize, host.state!!.players.size)
        assertEquals(2, host.state!!.players.count { it.isBot })
        assertEquals("Beren", guest.state!!.players[guest.mySeat].name)
        person(host); person(guest)
        waitFor(4 * 3_600, "the end of the game") { host.state!!.phase == Phase.gameOver && guest.state!!.phase == Phase.gameOver }
        assertEquals(host.state!!.players.map { it.totalScore }, guest.state!!.players.map { it.totalScore })
        assertTrue("two people who play are not played for", host.state!!.players.none { it.isAway })
        waitFor(5, "the table is closed") { net.rooms.values.single().status == "finished" }
        assertNull("the end of a game is no problem", guest.tableProblem)
    }

    @Test fun `friends play with one computer and nobody can see other cards`() = online {
        val (host, guest) = friendsTable(seats = 3)
        assertEquals(3, host.state!!.players.size)
        person(host); person(guest)
        waitFor(4 * 3_600, "the end of the game") { guest.state!!.phase == Phase.gameOver }
        var looked = 0
        for ((uid, text) in net.sent) {
            val s = com.amerikano.core.GameJson.decodeFromString(GameState.serializer(), text)
            if (s.phase != Phase.draw && s.phase != Phase.play) continue
            looked += 1
            for (p in s.players) if (p.uid != uid) assertTrue("cards of ${p.name} were sent to $uid", p.hand.all { it.id < 0 })
            assertTrue("the deck was sent to $uid", s.deck.all { it.id < 0 })
            assertNull("the seed was sent to $uid", s.seed)
        }
        assertTrue("enough positions looked at: $looked", looked > 100)
    }

    @Test fun `when a person leaves a computer takes the seat and the others finish`() = online {
        val (host, guest) = friendsTable(seats = 3)
        person(host); person(guest)
        delay(40_000)
        guest.close()
        waitFor(10, "a computer sits down") { host.state!!.players.single { it.name == "Beren" }.isBot }
        waitFor(4 * 3_600, "the end of the game") { host.state!!.phase == Phase.gameOver }
    }

    @Test fun `the others are told when somebody leaves but not in the middle of their turn`() = online {
        val (host, leaving, third) = friendsTable(seats = 4, people = listOf("Ayla", "Beren", "Ceren"))
        val people = listOf(host, leaving, third).map { person(it) }
        delay(20_000)
        people[1].cancel()
        leaving.close()
        for (session in listOf(host, third)) waitFor(20, "the message") { session.whoLeft == "Beren" }
        delay(5_000)
        for (session in listOf(host, third)) {
            waitFor(120, "her turn") { session.state!!.let { it.current == session.mySeat && it.phase == Phase.draw } && session.whoLeft == null }
        }
        waitFor(4 * 3_600, "the end of the game") { host.state!!.phase == Phase.gameOver && third.state!!.phase == Phase.gameOver }
        assertTrue("it is said once", host.whoLeft == null && third.whoLeft == null)
    }

    @Test fun `the others are told when the host leaves`() = online {
        val (host, guest) = friendsTable()
        delay(5_000)
        host.close()
        waitFor(10, "the message") { guest.tableProblem == TableProblem.HOST_LEFT }
    }

    @Test fun `a silent host is reported and forgiven`() = online {
        val a = net.phone("Ayla"); val b = net.phone("Beren")
        val room = a.createRoom(a.user, RuleConfig(), 3, isPublic = false, quick = false)
        val first = lobby(a, room); val second = lobby(b, b.joinRoom(room.code, b.user))
        delay(500); first.start()
        waitFor(5, "the start") { second.started?.state != null }
        a.online = false
        delay(30_000)
        assertNull("half a minute is nothing", second.started!!.tableProblem)
        delay(30_000)
        assertEquals(TableProblem.HOST_SILENT, second.started!!.tableProblem)
        a.online = true
        waitFor(15, "all is well again") { second.started!!.tableProblem == null }
    }

    @Test fun `while the phones sleep nobody loses a turn`() = online {
        val (host, guest) = friendsTable(seats = 3)
        val seat = guest.mySeat
        person(host)
        waitFor(60, "a turn of the guest") { host.state!!.let { it.current == seat && it.phase == Phase.draw && it.turnDeadline != null } }
        val left = host.state!!.turnDeadline!! - Clock.now()
        slept += 600                                                    // the host has answered a call
        guest.submit(Action.PassClaim)                                  // something arrives, so the referee looks at the clock
        repeat(40) { delay(250); assertNull("the host is not silent", guest.tableProblem) }
        assertEquals("it is still the guest's turn", seat to Phase.draw, host.state!!.let { it.current to it.phase })
        assertEquals("with as much time as before", left - 10, guest.state!!.turnDeadline!! - Clock.now(), 1.0)
        guest.submit(Action.DrawDeck)
        waitFor(3, "the card") { guest.state!!.players[seat].hand.size == 14 }
        waitFor(LobbyPolicy.turnLimit(quick = false, missedTurns = 0).toInt() + 5, "the end of the time that was left") { host.state!!.current != seat }
        assertEquals(1, host.state!!.players[seat].turnsTaken)
    }

    @Test fun `somebody who looks at the phone again still sits at the random table`() = online {
        val a = net.phone("Ayla"); val b = net.phone("Beren")
        val first = lobby(a, a.quickMatch(a.user))
        val second = lobby(b, b.quickMatch(b.user))
        delay(2_000)
        val table = second.room.code
        slept += 60
        waitFor(5, "the start") { first.started != null && second.started?.state != null }
        assertEquals(table, second.room.code)
        assertTrue("both play the same game", first.started is HostSession && second.started is ClientSession)
    }

    @Test fun `somebody who does nothing is played for and gets the seat back`() = online {
        val (host, guest) = friendsTable(seats = 3)
        val seat = guest.mySeat
        person(host)
        waitFor(60, "a turn of the guest") { guest.state!!.current == seat && guest.state!!.phase == Phase.draw }
        assertNotNull("everybody sees the clock", guest.state!!.turnDeadline)
        waitFor(15 * 60, "the first missed turn") { host.state!!.players[seat].turnsTaken == 1 && host.state!!.current != seat }
        assertFalse("once is not away", host.state!!.players[seat].isAway)
        waitFor(20 * 60, "the second missed turn") { host.state!!.players[seat].isAway }
        waitFor(5, "the guest is told") { guest.state!!.players[seat].isAway }
        guest.submit(Action.ImBack)
        waitFor(5, "the seat is given back") { !host.state!!.players[seat].isAway && !guest.state!!.players[seat].isAway }
    }

    private val GameSession.secondsLeft get() = state!!.turnDeadline!! - Clock.now()
    private suspend fun turnOf(guest: GameSession, phase: Phase = Phase.draw) =
        waitFor(60, "a turn of the guest") { guest.state!!.let { it.current == guest.mySeat && it.phase == phase && it.turnDeadline != null } }

    @Test fun `whoever does nothing is reminded, and any touch gives more time`() = online {
        val (host, guest) = friendsTable(seats = 3)
        person(host)
        turnOf(guest)
        val end = guest.state!!.turnDeadline!!
        delay(((guest.secondsLeft - 21) * 1000).toLong())
        assertNull("nobody is hurried early", guest.banner)
        delay(1_500)
        for (seconds in listOf(20, 10)) {
            assertEquals("the number is true", CoachMessage(GameSession.TIME_LEFT, listOf(seconds), Tone.WARNING), guest.banner)
            assertEquals(seconds.toDouble(), guest.secondsLeft, 1.0)
            if (seconds > 10) delay(10_000)
        }
        guest.touched()
        delay(10)
        assertNull("the answer is seen at once", guest.banner)
        waitFor(3, "the longer time") { guest.state!!.turnDeadline!! == end + LobbyPolicy.extraTime }
        assertTrue(host.state!!.current == guest.mySeat)
    }

    @Test fun `whoever is busy gets more time without asking, twice`() = online {
        val (host, guest) = friendsTable(seats = 3)
        person(host)
        turnOf(guest)
        guest.submit(Action.DrawDeck)
        turnOf(guest, Phase.play)
        val end = guest.state!!.turnDeadline!!
        val busy = scope().launch { while (isActive) { guest.touched(); delay(7_000) } }
        while (guest.state!!.turnDeadline!! < end + 2 * LobbyPolicy.extraTime) {
            delay(500)
            assertNull("nothing disturbs somebody who plays", guest.banner)
            assertTrue("the time has not run out", guest.secondsLeft > 25)
        }
        delay(((guest.secondsLeft - 29) * 1000).toLong())
        assertEquals("then the others have waited long enough", CoachMessage(GameSession.TIME_ENDS, listOf(30), Tone.WARNING), guest.banner)
        busy.cancel()
        waitFor(32, "the end of the turn") { host.state!!.current != guest.mySeat }
        assertNull(guest.banner)
    }

    @Test fun `a slow turn makes the next one short only until the person does something`() = online {
        val (host, guest) = friendsTable(seats = 3)
        val seat = guest.mySeat
        person(host)
        turnOf(guest)
        waitFor(200, "the first missed turn") { guest.state!!.current != seat }
        turnOf(guest)
        assertEquals("the others do not wait long for somebody who may be gone", LobbyPolicy.turnLimitAfterMiss, guest.secondsLeft, 1.0)
        assertNull("first she reads that it is her turn", guest.banner)
        delay(5_000)
        guest.submit(Action.DrawDeck)
        turnOf(guest, Phase.play)
        assertEquals("with the first move the turn is a normal one", LobbyPolicy.turnLimit(quick = false) - 5, guest.secondsLeft, 1.0)
        guest.submit(Action.Discard(guest.state!!.players[seat].hand.first { !it.isJoker }.id))
        waitFor(60, "the next player") { guest.state!!.current != seat }
        turnOf(guest)
        assertEquals("nothing is remembered", LobbyPolicy.turnLimit(quick = false), guest.secondsLeft, 1.0)
        assertFalse(host.state!!.players[seat].isAway)
    }

    @Test fun `whoever thinks through a short turn gets the whole time as well`() = online {
        val (host, guest) = friendsTable(seats = 3)
        val seat = guest.mySeat
        person(host)
        turnOf(guest)
        waitFor(200, "the first missed turn") { guest.state!!.current != seat }
        turnOf(guest)
        delay(15_000)
        guest.touched()                                                 // she only looks at a card
        waitFor(20, "the whole time") { guest.secondsLeft > LobbyPolicy.turnLimit(quick = false) }
        waitFor(300, "the end of the time") { host.state!!.current != seat }
        assertFalse("somebody who was there is not away", host.state!!.players[seat].isAway)
    }

    @Test fun `a phone whose clock is wrong reminds at the right moment`() = online {
        for (wrong in listOf(-3_600.0, 7_200.0)) {
            val a = net.phone("Ayla$wrong"); val b = net.phone("Beren$wrong")
            val room = a.createRoom(a.user, RuleConfig(), 3, isPublic = false, quick = false)
            b.joinRoom(room.code, b.user)
            a.beginPlaying(room.code, a.user.uid)
            val players = listOf(PlayerState(0, "Ayla", uid = a.user.uid, isBot = false), PlayerState(1, "Beren", uid = b.user.uid, isBot = false), PlayerState(2, "Zeynep", isBot = true))
            val guest = ClientSession(b, room.code, b.user.uid, scope())
            // The host's clock is wrong: what counts is the difference between the two.
            val view = deal(players, contract = 0, deck = "2h", thrown = "13d", hands = mapOf(0 to "7s 1s", 1 to "7h 7c", 2 to "1h 1h")).copy(current = 1)
            a.publish(room.code, view.copy(turnDeadline = Clock.now() + 180 + wrong))
            waitFor(3, "the view") { guest.state != null }
            delay(155_000)
            assertNull("too early", guest.banner)
            delay(6_000)
            assertEquals(CoachMessage(GameSession.TIME_LEFT, listOf(20), Tone.WARNING), guest.banner)
        }
    }

    @Test fun `the table says when the computer has thrown a card for her`() = online {
        val (host, guest) = friendsTable(seats = 3)
        val table = TableState(guest, scope()).apply { attach() }
        person(host)
        turnOf(guest)
        table.draw(Action.DrawDeck)
        turnOf(guest, Phase.play)
        table.discard(guest.state!!.players[guest.mySeat].hand.first { !it.isJoker })
        waitFor(60, "the next player") { guest.state!!.current != guest.mySeat }
        assertFalse("she has thrown it herself", table.coach(guest.state!!).text.contains("Süreniz"))
        turnOf(guest)
        waitFor(200, "the missed turn") { guest.state!!.current != guest.mySeat }
        val card = guest.state!!.lastMove(guest.mySeat)!!.card!!
        assertEquals(L("online.timeUp", card.label), table.coach(guest.state!!).text)
        turnOf(guest)
        assertEquals("in her turn it says what to do", L("coach.yourTurnDraw"), table.coach(guest.state!!).text)
    }

    /** Ayla (host) has drawn and holds a seven that Beren needs; a computer that has no use for it sits between them. */
    private suspend fun TestScope.sevenToThrow(): Pair<GameSession, GameSession> {
        val a = net.phone("Ayla"); val b = net.phone("Beren")
        val room = a.createRoom(a.user, RuleConfig(), 3, isPublic = false, quick = false)
        b.joinRoom(room.code, b.user)
        a.beginPlaying(room.code, "Ayla")
        val players = listOf(
            PlayerState(0, "Ayla", uid = "Ayla", isBot = false, turnsTaken = 1), PlayerState(1, "Zeynep", isBot = true, turnsTaken = 1), PlayerState(2, "Beren", uid = "Beren", isBot = false, turnsTaken = 1),
        )
        val state = deal(
            players, contract = 0, deck = "2h", thrown = "13d",
            hands = mapOf(0 to "7s 1s 3h 5h 9d 11h 12d 2c 4c 6d 8c 10c 13h", 1 to "1h 1h 2d 2d 11c 11c 12h 12h 13c 13c 9c 9c 4h", 2 to "7h 7c 1d 3s 5d 9h 11s 12c 2s 4d 8h 10d 13s"),
        ).applying(Action.DrawDeck, 0)
        val host = HostSession(state, 0, a, room.code, "Ayla", scope = scope())
        val guest = ClientSession(b, room.code, "Beren", scope())
        waitFor(3, "the first position") { guest.state != null }
        host.submit(Action.Discard(state.players[0].hand.first { it.rank == 7 }.id))
        waitFor(3, "the question") { guest.claimOffer != null }
        return host to guest
    }

    @Test fun `a thrown card is offered to the person who can use it`() = online {
        val (host, guest) = sevenToThrow()
        val offer = guest.claimOffer!!
        assertEquals(7, offer.card.rank)
        assertEquals("there is a clock, because others are waiting", LobbyPolicy.claimWindow, offer.seconds)
        assertNull("the one who threw it is not asked", host.claimOffer)
        guest.answerClaim(true)
        assertNull(guest.claimOffer)
        waitFor(5, "the card arrives, and one from the deck with it") { guest.state!!.players[2].hand.size == 15 }
        assertEquals(3, guest.state!!.players[2].hand.count { it.rank == 7 })
        assertEquals("the computer in between has not lost its turn", 1, host.state!!.current)
    }

    @Test fun `an offer that nobody answers goes away and the game goes on`() = online {
        val (host, guest) = sevenToThrow()
        waitFor(LobbyPolicy.claimWindow.toInt() + 2, "the question goes away") { guest.claimOffer == null }
        waitFor(20, "the computer has played") { host.state!!.current == 2 }
        assertEquals(13, guest.state!!.players[2].hand.size)
    }

    // MARK: The phone closes the app

    /** The phone closes the app while this lobby is on the screen. */
    private fun FakeNet.Phone.closeApp(lobby: Lobby) = closeApp(lobbies.getValue(lobby))

    /** The app is opened again on this phone: what the home screen offers (null: no table). */
    private suspend fun TestScope.reopened(phone: FakeNet.Phone): Room? {
        phone.memory.look(phone.user.uid, phone)
        delay(1_000)
        return phone.memory.open
    }

    @Test fun `a guest whose phone closed the app goes back to the same game`() = online {
        val (host, guest) = friendsTable(seats = 3)
        val phone = net.phones.getValue("Beren")
        person(host)
        val absent = person(guest)
        delay(40_000)
        absent.cancel()
        phone.closeApp(guest.scope)
        waitFor(30 * 60, "the computer plays for the guest") { host.state!!.players[guest.mySeat].isAway }
        val table = reopened(phone)
        assertNotNull("the home screen offers the way back", table)
        val again = phone.memory.goBack(table!!, "Beren", phone, scope())!!
        waitFor(5, "the seat is given back") { again.state?.players?.get(again.mySeat)?.isAway == false }
        assertEquals(guest.mySeat, again.mySeat)
        assertEquals("nobody was told that the guest had left", null, host.whoLeft)
        person(again)
        waitFor(4 * 3_600, "the end of the game") { host.state!!.phase == Phase.gameOver && again.state!!.phase == Phase.gameOver }
        assertEquals(host.state!!.players.map { it.totalScore }, again.state!!.players.map { it.totalScore })
        assertNull("the game is over, so there is no way back", reopened(phone))
    }

    @Test fun `a host whose phone closed the app goes on as the referee`() = online {
        val (host, guest) = friendsTable(seats = 3)
        val phone = net.phones.getValue("Ayla")
        val absent = person(host)
        waitFor(300, "a turn of the guest") { guest.state!!.let { it.current == guest.mySeat && it.phase == Phase.draw && it.players[0].turnsTaken > 0 } }
        absent.cancel()
        val before = host.state!!
        phone.closeApp(host.scope)
        guest.submit(Action.DrawDeck)                                    // it waits until the referee is there again
        waitFor(60, "the guest is told") { guest.tableProblem == TableProblem.HOST_SILENT }
        delay(5 * 60_000)
        val again = phone.memory.goBack(reopened(phone)!!, "Ayla", phone, scope())!!
        waitFor(15, "all is well again") { guest.tableProblem == null && guest.state!!.phase == Phase.play }
        assertTrue("the referee sits in the same seat of the same game", again.mySeat == host.mySeat && again.state!!.handIndex == before.handIndex)
        assertEquals("the move that waited has arrived", before.players[guest.mySeat].hand.size + 1, again.state!!.players[guest.mySeat].hand.size)
        assertEquals("with the full time for the turn", LobbyPolicy.turnLimit(quick = false, missedTurns = 0), guest.state!!.turnDeadline!! - Clock.now(), 20.0)
        person(again); person(guest)
        waitFor(4 * 3_600, "the end of the game") { again.state!!.phase == Phase.gameOver && guest.state!!.phase == Phase.gameOver }
        assertEquals(again.state!!.players.map { it.totalScore }, guest.state!!.players.map { it.totalScore })
        assertNull("the game is over, so there is no way back", reopened(phone))
    }

    @Test fun `somebody who sent the code with another app finds the lobby again`() = online {
        val a = net.phone("Ayla"); val b = net.phone("Beren")
        val first = lobby(a, a.createRoom(a.user, RuleConfig(), 3, isPublic = false, quick = false))
        val code = first.room.code
        delay(1_000)
        a.closeApp(first)
        val second = lobby(b, b.joinRoom(code, b.user))
        delay(5 * 60_000)
        val again = lobby(a, reopened(a)!!)
        assertEquals(code to 2, again.room.let { it.code to it.people.size })
        assertTrue(again.isHost)
        again.start()
        waitFor(5, "the start") { again.started != null && second.started?.state != null }
        // The home screen has looked for this table. It must not go on doing so and find a game that nobody referees.
        delay(5_000)
        assertEquals("playing", net.rooms.getValue(code).status)
        assertNull("nobody is told that the host has left", second.started!!.tableProblem)
        assertNotNull("the referee's game is kept", a.memory.kept?.state)
    }

    @Test fun `there is no way back to a table that was left or closed`() = online {
        // The guest leaves on purpose.
        val (host, guest) = friendsTable(seats = 3)
        val ayla = net.phones.getValue("Ayla"); val beren = net.phones.getValue("Beren")
        delay(2_000)
        guest.close()
        delay(1_000)
        assertNull("left", reopened(beren))
        // The host closes the table while the app of the other phone is closed.
        host.close()
        val (host2, guest2) = friendsTable(seats = 3)
        delay(2_000)
        net.phones.getValue("Beren").closeApp(guest2.scope)
        assertEquals("only for the person who sat there", null, net.phones.getValue("Beren").memory.run { look("Ceren", net.phones.getValue("Beren")); delay(1_000); open })
        host2.close()
        delay(1_000)
        assertNull("closed", reopened(net.phones.getValue("Beren")))
        assertNull("and forgotten", net.phones.getValue("Beren").memory.kept)
        assertNull("the host has left", reopened(ayla))
        // A lobby is left with "Back".
        val lobby = lobby(ayla, ayla.createRoom(ayla.user, RuleConfig(), 3, isPublic = false, quick = false))
        delay(1_000)
        lobby.leave()
        delay(1_000)
        assertNull("left before the start", reopened(ayla))
    }

    /** The app was opened again, and she did not wait for the way back to appear. */
    @Test fun `whoever sits down at another table gives up the old seat`() = online {
        val (host, guest) = friendsTable(seats = 3)
        val beren = net.phones.getValue("Beren")
        delay(2_000)
        beren.closeApp(guest.scope)
        val other = lobby(beren, beren.quickMatch(beren.user))
        waitFor(5, "a computer sits down") { host.state!!.players[guest.mySeat].isBot }
        assertEquals("Beren", host.whoLeft)
        delay(1_000)
        assertEquals("at the new table", other.room.code, beren.memory.kept?.code)
        // The host: nobody can go on without the referee.
        val ayla = net.phones.getValue("Ayla")
        ayla.closeApp(host.scope)
        val hers = lobby(ayla, ayla.createRoom(ayla.user, RuleConfig(), 3, isPublic = false, quick = false))
        waitFor(5, "the old table is closed") { net.rooms.getValue(host.roomCode!!).status == "abandoned" }
        assertEquals("the new one is not", "lobby", net.rooms.getValue(hers.room.code).status)
        assertEquals(hers.room.code, ayla.memory.kept?.code)
    }

    @Test fun `after half an hour the table is closed for everybody`() = online {
        val (host, guest) = friendsTable(seats = 3)
        val phone = net.phones.getValue("Ayla")
        delay(2_000)
        phone.closeApp(host.scope)
        delay(31 * 60_000)
        assertNull(reopened(phone))
        waitFor(5, "the guest is told") { guest.tableProblem == TableProblem.HOST_LEFT }
    }

    @Test fun `a referee without the game ends it for the others`() = online {
        val a = net.phone("Ayla"); val b = net.phone("Beren")
        val first = lobby(a, a.createRoom(a.user, RuleConfig(), 3, isPublic = false, quick = false))
        val second = lobby(b, b.joinRoom(first.room.code, b.user))
        delay(1_000)
        a.closeApp(first)
        a.beginPlaying(first.room.code, "Ayla")                          // the phone was gone right after this
        waitFor(5, "the start") { second.started != null }
        assertNull(reopened(a))
        waitFor(5, "the guest is told") { second.started!!.tableProblem == TableProblem.HOST_LEFT }
    }

    @Test fun `whoever leaves in the moment of the start leaves nobody waiting`() = online {
        // The guest: the start was already on its way when "Back" was pressed.
        val a = net.phone("Ayla"); val b = net.phone("Beren")
        val first = lobby(a, a.createRoom(a.user, RuleConfig(), 3, isPublic = false, quick = false))
        val second = lobby(b, b.joinRoom(first.room.code, b.user))
        delay(1_000)
        first.start()
        waitFor(1, "the start") { net.rooms.getValue(first.room.code).status == "playing" }
        assertNull(second.started)
        second.leave()
        waitFor(5, "a computer sits down") { first.started?.state?.players?.single { it.name == "Beren" }?.isBot == true }
        // The host: the game would have no referee.
        val third = lobby(a, a.createRoom(a.user, RuleConfig(), 3, isPublic = false, quick = false))
        val fourth = lobby(b, b.joinRoom(third.room.code, b.user))
        delay(1_000)
        third.start()
        delay(50)
        third.leave()
        waitFor(5, "the guest is told") { fourth.closed || fourth.started?.tableProblem == TableProblem.HOST_LEFT }
    }

    @Test fun `a seat that is found too late is given back`() = online {
        val a = net.phone("Ayla"); val b = net.phone("Beren")
        val first = lobby(a, a.quickMatch(a.user))
        val page = scope()
        page.launch { Lobby.sitDown(page, b, b.user) { quickMatch(b.user) } }
        delay(300)
        page.cancel()                                                    // "Back", because it took too long
        delay(2_000)
        assertEquals(listOf("Ayla"), first.room.people.map { it.name })
        assertEquals("no other table was opened", 1, net.rooms.size)
    }

    @Test fun `the table is still known after the app was opened again`() = online {
        Dispatchers.setMain(StandardTestDispatcher(testScheduler))
        val (host, guest) = friendsTable(seats = 3)
        val file = java.io.File.createTempFile("table", ".json").apply { delete() }
        val phone = net.phones.getValue("Ayla")
        phone.memory.load(file)
        host.updateHandOrder(host.state!!.players[0].hand.map { it.id }.reversed())
        phone.memory.flush()
        val memory = TableMemory().apply { load(file) }
        assertEquals(phone.memory.kept, memory.kept)
        assertEquals(host.handOrder, memory.kept!!.order)
        guest.close(); host.close()
        assertFalse("nothing is left when the table is closed", file.exists())
        Dispatchers.resetMain()
    }

    @Test fun `a random table whose host vanished is left for another one`() = online {
        val a = net.phone("Ayla"); val b = net.phone("Beren")
        val first = lobby(a, a.quickMatch(a.user))
        val second = lobby(b, b.quickMatch(b.user))
        val lost = second.room.code
        assertEquals(first.room.code, lost)
        a.online = false
        waitFor(80, "another table") { second.room.code != lost }
        waitFor(LobbyPolicy.quickWait.toInt() + 10, "the start there") { second.started != null }
        assertTrue("the new table is their own", second.started is HostSession)
    }

    @Test fun `when the host leaves the lobby the next person takes over`() = online {
        val a = net.phone("Ayla"); val b = net.phone("Beren")
        val first = lobby(a, a.quickMatch(a.user))
        val second = lobby(b, b.quickMatch(b.user))
        delay(2_000)
        first.leave()
        waitFor(5, "the change") { second.isHost && second.room.people.size == 1 }
        waitFor(LobbyPolicy.quickWait.toInt() + 10, "the start") { second.started != null }
    }

    @Test fun `an unknown code a full table and a started table are explained`() = online {
        val host = net.phone("Ayla")
        val room = host.createRoom(host.user, RuleConfig(), 3, isPublic = false, quick = false)
        suspend fun reason(name: String, code: String = room.code) = runCatching { net.phone(name).run { joinRoom(code, user) } }.exceptionOrNull()?.let { com.amerikano.kut.online.Backend.explain(it) }
        assertEquals(com.amerikano.kut.text.L("error.roomNotFound"), reason("X", "ZZZZZ"))
        assertNull(reason("Beren")); assertNull(reason("Ceren"))
        assertEquals(com.amerikano.kut.text.L("error.roomFull"), reason("Deniz"))
        host.beginPlaying(room.code, "Ayla")
        assertEquals(com.amerikano.kut.text.L("error.gameStarted"), reason("Deniz"))
        val lonely = net.phone("Ela").apply { online = false }
        assertEquals("no technical words", com.amerikano.kut.text.L("error.network"), com.amerikano.kut.online.Backend.explain(runCatching { lonely.joinRoom(room.code, lonely.user) }.exceptionOrNull()!!))
    }

    @Test fun `people can be reported`() = online {
        val (host, guest) = friendsTable(seats = 3)
        host.report(guest.mySeat); guest.report(host.mySeat); guest.report(guest.mySeat)
        delay(1_000)
        assertEquals(listOf("Ayla: Beren (Beren)", "Beren: Ayla (Ayla)"), net.reports.toList())
    }

    // MARK: Blocked people and rude names

    @Test fun `a random table with a blocked person is left out`() = online {
        val a = net.phone("Ayla"); val b = net.phone("Beren")
        val first = lobby(a, a.quickMatch(a.user))
        Blocked.add("Ayla", "Ayla")
        val second = lobby(b, b.quickMatch(b.user))
        assertNotEquals("a table of their own", first.room.code, second.room.code)
        assertTrue(second.isHost)
    }

    @Test fun `when a blocked person sits down at her random table she moves to another one`() = online {
        val a = net.phone("Ayla"); val b = net.phone("Beren")
        val first = lobby(a, a.quickMatch(a.user))
        delay(2_000)
        val old = first.room.code
        Blocked.add("Beren", "Beren")
        val second = lobby(b, b.quickMatch(b.user))
        assertEquals("Beren knows nothing about it", old, second.room.code)
        waitFor(5, "another table") { first.room.code != old }
        assertEquals(listOf("Ayla"), first.room.people.map { it.name })
        waitFor(5, "Beren keeps the old table") { second.isHost && second.room.people.size == 1 }
        waitFor(LobbyPolicy.quickWait.toInt() + 15, "both games") { first.started != null && second.started != null }
    }

    @Test fun `reporting somebody at a random table leads to another table`() = online {
        val a = net.phone("Ayla"); val b = net.phone("Beren")
        val first = lobby(a, a.quickMatch(a.user))
        val second = lobby(b, b.quickMatch(b.user))
        delay(1_000)
        val old = second.room.code
        second.report(second.room.seats.single { it.uid == "Ayla" })
        waitFor(5, "another table") { second.room.code != old }
        assertEquals(listOf("Beren: Ayla (Ayla)"), net.reports.toList())
        assertEquals(mapOf("Ayla" to "Ayla"), Blocked.people)
        assertTrue("Ayla waits on", first.room.code == old && first.room.people.size == 1)
    }

    @Test fun `a rude name is hidden on the other phones and reported as it is`() = online {
        val (host, guest) = friendsTable(seats = 3, people = listOf("Ayla", "S1ktir"))
        val seat = guest.mySeat
        val shown = Blocked.standIn(seat)
        assertEquals(shown, host.state!!.players[seat].name)
        assertEquals("everybody sees their own name", "S1ktir", guest.state!!.players[seat].name)
        host.report(seat)
        delay(500)
        assertEquals(listOf("Ayla: S1ktir (S1ktir)"), net.reports.toList())
        assertEquals("the list in the settings does not show it either", mapOf("S1ktir" to shown), Blocked.people)
        guest.close()
        waitFor(10, "a computer sits down") { host.state!!.players[seat].isBot }
        assertEquals("the computer that takes over does not bring the name back", shown, host.state!!.players[seat].name)
    }

    @Test fun `a blocked name disappears at once and only on this phone`() = online {
        val (host, guest) = friendsTable(seats = 3)
        guest.report(host.mySeat)
        assertEquals(Blocked.standIn(host.mySeat), guest.state!!.players[host.mySeat].name)
        person(host); person(guest)
        delay(60_000)
        assertTrue("the game goes on", host.state!!.handIndex > 0 || host.state!!.moves!!.size > 8)        // a lucky first hand is over by now
        assertEquals("it stays hidden", Blocked.standIn(host.mySeat), guest.state!!.players[host.mySeat].name)
        assertEquals("Ayla", host.state!!.players[host.mySeat].name)
        assertTrue("the name is still sent to everybody", net.sent.all { "\"Ayla\"" in it.second })
    }
}
