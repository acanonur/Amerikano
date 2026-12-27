package com.amerikano.core

import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.decodeFromJsonElement
import kotlinx.serialization.json.encodeToJsonElement
import kotlinx.serialization.serializer
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.io.File
import kotlin.math.roundToInt

/**
 * Replays the games recorded by the Swift engine (Packages/AmerikanoCore/Golden, written by GoldenTests.swift). A failure
 * here means that an iPhone and an Android phone at one table would not agree. After an intended change of the rules:
 * change Swift, record again there, then change this module until these tests pass.
 */
class GoldenTest {
    private fun lines(file: String) = File(System.getProperty("golden"), file).readLines().filter { it.isNotEmpty() }

    private class Setup(val name: String, val seed: ULong, val levels: List<BotLevel>, val people: Set<Int>, val config: RuleConfig)

    private val setups: List<Setup> = run {
        val e = BotLevel.easy; val n = BotLevel.normal; val h = BotLevel.hard
        val odd = RuleConfig(
            handOrder = HandOrder.random, noOpenOnFirstRound = false, jokerInFirstMeld = true, jokerInGoOut = false, jokerInPairs = true,
            jokerSwap = false, jokerSwapWaitTurns = 0, layOffDelayTurns = 0, setAllowDuplicateSuit = true, outOfTurnPickLimit = 2,
            outOfTurnPickExtraCard = false, notOpenedPenalty = 50, doubleIfNobodyOpened = false, doubleIfJokerFinish = false,
            doubleIfGoOutFromHand = false, handsToPlay = 5)
        RuleSets.all.mapIndexed { i, set ->
            Setup(set.id, 100uL + i.toULong(), listOf(n, h, e, n), setOf(0), RuleConfig(ruleSetId = set.id, handsToPlay = 4))
        } + listOf(
            Setup("three", 7uL, listOf(h, h, h), setOf(0, 1), RuleConfig(handsToPlay = 3)),
            Setup("five-random", 8uL, listOf(h, e, n, h, n), setOf(0, 2, 3), RuleConfig(handsToPlay = 3, handOrder = HandOrder.random)),
            Setup("all-options", 9uL, listOf(h, n, h, n), setOf(1), odd),
            Setup("one-deck", 10uL, listOf(h, h, n, e), emptySet(), RuleConfig(newGroupsAfterOpening = false, decks = 1, jokers = 4, handsToPlay = 2)),
            Setup("hard-list", 11uL, listOf(h, n, h, h), setOf(2), RuleConfig(ruleSetId = "zor-set-1", handsToPlay = null)),
        )
    }

    private fun newGame(g: Setup) = GameState.new(g.levels.mapIndexed { i, l ->
        PlayerState(i, "P$i", uid = if (i in g.people) "u$i" else null, isBot = i !in g.people, botLevel = l)
    }, g.config, g.seed)

    @Test fun gamesArePlayedLikeInSwift() {
        val recorded = lines("games.txt").iterator()
        var number = 0
        fun check(line: String, details: () -> String) {
            number += 1
            val want = recorded.next()
            if (line != want) throw AssertionError("games.txt:$number\nKotlin $line\nSwift  $want\n${details()}")
        }
        for (g in setups) {
            var s = newGame(g)
            check("game ${g.name} ${s.contracts.joinToString(",") { it.id.toString() }}") { "" }
            check("deal ${Golden.digest(Golden.text(s))} ${Golden.ids(s.players[0].hand)}") { Golden.text(s) }
            val desk = ClaimDesk()
            var steps = 0
            while (s.phase != Phase.gameOver && steps < 3000) {
                steps += 1
                desk.sync(s)
                var note = "-"
                var seat = s.current
                var action = Bot.nextAction(s, seat)
                if (ClaimDesk.throwID(s) != null) {
                    fun settle(passed: Boolean): Int? {
                        while (true) {
                            val step = desk.step(s, inTurnPassed = passed)
                            note += Golden.text(step)
                            when (step) {
                                ClaimDesk.Step.Nothing -> return null
                                is ClaimDesk.Step.Give -> return step.seat
                                is ClaimDesk.Step.Ask -> for (w in step.seats) if ((s.eventSeq + w) % 3 == 0) desk.want(w) else desk.decline(w)
                            }
                        }
                    }
                    val taker = settle(false) ?: if (action == Action.DrawDeck && !s.players[seat].isBot) settle(true) else null
                    if (taker != null) { seat = taker; action = Action.Claim }
                }
                val advice = s.players.indices.joinToString("/") { Golden.advice(s, it) }
                val before = s
                s = s.applying(action, seat)
                check("$seat ${Golden.text(action)} $note ${Golden.digest(advice)} ${Golden.digest(Golden.text(s))}") {
                    "before ${Golden.text(before)}\nafter  ${Golden.text(s)}\nadvice $advice"
                }
            }
            check("end ${s.players.joinToString(",") { it.totalScore.toString() }} ${s.standings.joinToString(",") { it.id.toString() }}") { "" }
        }
        assertTrue("Swift recorded more", !recorded.hasNext())
    }

    @Test fun jsonIsTheSameInBothApps() {
        var count = 0
        for (line in lines("json.txt")) {
            val kind = line.substringBefore(' ')
            val json = GameJson.parseToJsonElement(line.substringAfter(' '))
            val back = when (kind) {
                "config" -> again<RuleConfig>(json)
                "action" -> again<Action>(json)
                else -> again<GameState>(json)
            }
            assertEquals("$kind line ${count + 1}", json.sorted(), back.sorted())
            count += 1
        }
        assertTrue(count > 40)
    }

    private inline fun <reified T> again(json: JsonElement): JsonElement = GameJson.encodeToJsonElement(serializer<T>(), GameJson.decodeFromJsonElement<T>(json))

    @Test fun missingAndUnknownKeysAreForgiven() {
        assertEquals(RuleConfig(), GameJson.decodeFromString<RuleConfig>("{\"somethingNew\":3}"))
        assertEquals(RuleConfig(decks = 1), GameJson.decodeFromString<RuleConfig>("{\"decks\":1}"))
    }

    @Test fun lobbyScheduleAndTutorialMatch() {
        val out = ArrayList<String>()
        for (h in 0..6) out.add("bots $h ${LobbyPolicy.botOptions(h)} ${(0..5).map { LobbyPolicy.tableSize(h, it) }} ${(3..5).map { LobbyPolicy.botsNeeded(h, it) }}")
        out.add("names ${LobbyPolicy.botNames(9, listOf("Ayşe", "Can"), LobbyPolicy.botNamePool).joinToString(",")}")
        out.add("limits ${LobbyPolicy.turnLimit(true, 0)} ${LobbyPolicy.turnLimit(false, 0)} ${LobbyPolicy.turnLimit(true, 1)}")
        out.add("lobby ${LobbyPolicy.minPlayers} ${LobbyPolicy.maxPlayers} ${LobbyPolicy.quickTableSize} ${LobbyPolicy.quickWait} ${LobbyPolicy.quickWaitAfterJoin} ${LobbyPolicy.claimWindow} ${LobbyPolicy.quickHands} ${AwayTracker.autopilotAfter}")
        for (set in RuleSets.all) {
            out.add("rules ${set.id} " + set.hands.joinToString(" ") { h -> "${h.id}:" + h.expanded.joinToString("+") { "${it.kind}${it.size}" } + if (h.goOutFromHand) "!" else "" })
            for (n in listOf(1, 2, 4, 8, 30)) {
                out.add("schedule ${set.id} $n " + RuleSets.schedule(RuleConfig(ruleSetId = set.id, handsToPlay = n)).joinToString(",") { it.id.toString() })
            }
        }
        out.add("tutorial ${Golden.text(Tutorial.scriptedState("Siz", emptyList()))}")
        out.add("lesson ${Golden.text(Tutorial.lessonState("Siz", emptyList()))}")
        val tracker = AwayTracker()
        var s = newGame(setups[0])
        repeat(2) {
            while (s.current != 0) s = s.applying(Bot.nextAction(s, s.current), s.current)
            s = s.afterTimeout(0, tracker)!!
            out.add("timeout ${tracker.missedTurns(0)} ${s.players[0].isAway} ${Golden.digest(Golden.text(s))}")
        }
        s = s.withBotAt(0)
        out.add("left ${s.players[0].isBot} ${s.players[0].uid ?: "-"} ${s.log.last()}")
        for (name in listOf("Ayşe", "Göktuğ", "Nigâr", "Nazife", "Amina", "Musiker", "Pınar Işık", "Dick Got", "GÖT", "S1KTİR git", "Orospuçocuğu",
            "ｆｕｃｋ you", "a.q", "A Q", "Pic\u200D", "çok \$hit")) out.add("name $name ${NameRules.isPolite(name)}")
        for (name in listOf("Hatice Yılmaz", "Dr. Ayşe Yılmaz", "Fatma\u00A0Nur Kaya", "  Ali  ", "Ömer", "", "53 Ömer Kaya", "...", "J. R. Smith")) out.add("first $name > ${NameRules.firstName(name)}")
        // The clock of a turn: 400 steps with touches, questions and turns at random moments. Written in thousandths of a second.
        val watch = TurnWatch(); val random = SeededBits(7u)
        var now = 1000.0; var deadline = 1090.0; var turn = 0
        fun random(below: Int) = (random.next() % below.toULong()).toInt()
        fun whole(x: Double) = (x * 1000).roundToInt()
        repeat(400) {
            now += random(120) / 8.0
            when (random(20)) {
                0 -> { turn += 1; deadline = now + listOf(30, 90, 180, 5000, -40)[random(5)] }
                in 1..5 -> watch.touched(now, reading = random(3) == 0)
            }
            when (val step = watch.step("$turn", deadline, if (turn % 2 == 0) 90.0 else 180.0, drawing = random(2) == 0, now = now)) {
                is TurnWatch.Step.Wait -> out.add("watch ${whole(now)} $turn wait ${whole(step.seconds)}")
                TurnWatch.Step.Ask -> { if (random(4) > 0) deadline += 60; out.add("watch ${whole(now)} $turn ask ${watch.canAsk}") }
                is TurnWatch.Step.Remind -> out.add("watch ${whole(now)} $turn remind ${step.seconds} ${whole(step.wait)}")
            }
        }
        assertEquals(lines("lobby.txt").joinToString("\n"), out.joinToString("\n"))
    }

    @Test fun cardsLandOnTheSamePlates() {
        val out = ArrayList<String>()
        for (g in setups) {
            var s = newGame(g)
            val random = SeededBits(g.seed)
            var n = 0
            while (s.phase != Phase.gameOver && n < 600) {
                n += 1
                val me = s.players[s.current]
                if (s.phase == Phase.play && n % 7 == 0) {
                    val rules = TrayRules(s, me.opened)
                    var tray = rules.emptyTray
                    val taps = List(12) {
                        val card = me.hand.getOrNull((random.next() % (me.hand.size + 1).toULong()).toInt())
                        tray = if (card != null) tray.tap(card.id, me.hand, rules) else tray.addPlate()
                        card?.id ?: -1
                    }
                    out.add("$n ${rules.mode} ${taps.joinToString(",")} ${Golden.text(tray, rules.check(tray, me.hand))}")
                }
                s = s.applying(Bot.nextAction(s, s.current), s.current)
            }
        }
        assertEquals(lines("tray.txt").joinToString("\n"), out.joinToString("\n"))
    }
}
