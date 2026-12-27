@file:OptIn(kotlinx.coroutines.ExperimentalCoroutinesApi::class)

package com.amerikano.kut

import com.amerikano.core.Action
import com.amerikano.core.Bot
import com.amerikano.core.GameState
import com.amerikano.core.LobbyPolicy
import com.amerikano.core.Phase
import com.amerikano.core.RuleConfig
import com.amerikano.kut.online.Lobby
import com.amerikano.kut.online.Room
import com.amerikano.kut.session.ClientSession
import com.amerikano.kut.session.Clock
import com.amerikano.kut.session.GameSession
import com.amerikano.kut.session.HostSession
import com.amerikano.kut.session.TableProblem
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.test.StandardTestDispatcher
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.currentTime
import kotlinx.coroutines.test.runTest
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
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

    private fun online(test: suspend TestScope.() -> Unit) = runTest {
        Clock.now = { 800_000_000 + currentTime / 1000.0 }
        net = FakeNet(scope())
        try { test() } finally { open.forEach { it.coroutineContext[Job]?.cancel() } }
    }

    private fun TestScope.scope() = CoroutineScope(StandardTestDispatcher(testScheduler) + Job()).also { open += it }
    private fun TestScope.lobby(phone: FakeNet.Phone, room: Room) = Lobby(room, phone.user, phone, scope = scope(), gameScope = { scope() })
    private suspend fun waitFor(seconds: Int, what: String, done: () -> Boolean) {
        repeat(seconds * 4) { if (done()) return; delay(250) }
        assertTrue("$what did not happen within $seconds s", done())
    }

    /** Somebody who holds the phone and plays sensibly, seeing only what their own phone shows. */
    private fun TestScope.person(session: GameSession, thinking: Long = 1_500, claims: Boolean = true) = scope().launch {
        var seen = -1
        while (isActive) {
            delay(thinking)
            session.claimOffer?.let { session.answerClaim(claims && it.id % 2 == 0) }
            val s = session.state ?: continue
            if (s.phase == Phase.gameOver || s.eventSeq == seen) continue
            if (s.phase == Phase.handOver) { session.submit(Action.NextHand); seen = s.eventSeq; continue }
            if (s.current == session.mySeat && s.players[session.mySeat].hand.isNotEmpty()) { session.submit(Bot.nextAction(s, session.mySeat)); seen = s.eventSeq }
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
            assertTrue("the seed was sent to $uid", s.seed == 0uL)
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

    @Test fun `more time can be asked for`() = online {
        val (host, guest) = friendsTable(seats = 3)
        person(host)
        waitFor(60, "a turn of the guest") { guest.state!!.current == guest.mySeat && guest.state!!.turnDeadline != null }
        val end = guest.state!!.turnDeadline!!
        delay(((end - Clock.now() - 20) * 1000).toLong())
        assertEquals("a warning in time", GameSession.TIME_LEFT, guest.banner?.key)
        guest.requestMoreTime()
        waitFor(3, "the longer time") { guest.state!!.turnDeadline!! > end + 30 }
        assertNull(guest.banner)
        assertTrue(host.state!!.current == guest.mySeat)
    }

    @Test fun `a thrown card is offered to the person who can use it`() = online {
        val (host, guest) = friendsTable(seats = 3)
        person(host, claims = false)
        val helper = person(guest, thinking = 700)
        var offers = 0
        repeat(6_000) {
            val offer = guest.claimOffer
            if (offer != null) {
                offers += 1
                assertEquals("there is a clock, because others are waiting", LobbyPolicy.claimWindow, offer.seconds)
                waitFor(LobbyPolicy.claimWindow.toInt() + 2, "the question goes away") { guest.claimOffer?.id != offer.id }
            }
            if (offers >= 5) { helper.cancel(); return@online }
            delay(250)
        }
        throw AssertionError("only $offers offers")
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
        assertEquals(listOf("Ayla" to "Beren", "Beren" to "Ayla"), net.reports.toList())
    }
}
