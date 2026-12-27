package com.amerikano.kut.demo

import com.amerikano.core.Action
import com.amerikano.core.Advisor
import com.amerikano.core.Bot
import com.amerikano.core.BotLevel
import com.amerikano.core.ClaimDesk
import com.amerikano.core.GameState
import com.amerikano.core.Phase
import com.amerikano.core.PlayerState
import com.amerikano.core.RuleConfig
import com.amerikano.core.RuleSets
import com.amerikano.core.applying

/** Repeatable positions for pictures and tests: the same deals as App/Debug/DemoScenes.swift. Not part of the released app. */
class DemoScenes(private val playerName: String, private val others: List<String> = listOf("Ayşe", "Mehmet", "Zeynep")) {
    private fun start(seed: ULong): GameState {
        val computers = others.mapIndexed { i, name -> PlayerState(i + 1, name, isBot = true, botLevel = BotLevel.normal) }
        return GameState.new(listOf(PlayerState(0, playerName, isBot = false)) + computers, RuleConfig(handsToPlay = 4), seed)
    }

    private fun GameState.herLevel(level: BotLevel) = copy(players = players.map { if (it.id == 0) it.copy(botLevel = level) else it })

    /** Plays every seat with the computer (hers at the best level) until `stop` says so. */
    private fun play(seed: ULong, stop: (GameState) -> Boolean): GameState {
        var s = start(seed)
        repeat(6_000) {
            if (stop(s)) return s.herLevel(BotLevel.normal)
            s = if (s.phase == Phase.handOver) s.applying(Action.NextHand, 0) else s.herLevel(BotLevel.hard).let { it.applying(Bot.nextAction(it, it.current), it.current) }
        }
        error("scene not found")
    }

    /** Her very first turn: a fresh deal, the deck and the first thrown card on the table. */
    fun firstTurn(): GameState = start(20_261_129uL).copy(current = 0, phase = Phase.draw)
    /** She has drawn: the "meld / discard" part of her turn. */
    fun firstPlay(): GameState = firstTurn().applying(Action.DrawDeck, 0)
    /** The same in "three sets of four", the one hand that is won by opening it. */
    fun firstWins(): GameState = firstPlay().copy(contracts = listOf(RuleSets.zor1.hands[3]))
    /** The table in full swing: three players have groups down, it is her turn and she has a new group in her hand. */
    fun table(seed: ULong = 11uL): GameState = play(seed) { s -> s.current == 0 && s.phase == Phase.play && s.players[0].opened && s.melds.size >= 5 && Advisor.newGroupsNow(s, 0).isNotEmpty() }
    /** She can open for the first time. */
    fun opening(): GameState = play(10uL) { s -> s.current == 0 && s.phase == Phase.play && s.melds.size >= 2 && Advisor.canOpenNow(s, 0) != null }
    /** A computer has thrown a card she could use, and another computer is in turn. */
    fun question(): GameState = play(6uL) { s ->
        s.phase == Phase.draw && s.current != 0 && s.lastDiscardBy != 0 && s.melds.size >= 2 && ClaimDesk().run { sync(s); step(s) } == ClaimDesk.Step.Ask(listOf(0))
    }
    /** Late in the first hand: everybody has opened and she is to draw. There is no room for so many whole cards. */
    fun late(): GameState = play(24uL) { s -> s.current == 0 && s.phase == Phase.draw && s.handIndex == 0 && s.players.all { it.opened } && s.melds.size >= 9 }
    /** The same, and she has drawn. */
    fun latePlay(): GameState = late().applying(Action.DrawDeck, 0)
    /** Her turn in the third hand: the points of two hands are written down. */
    fun thirdHand(seed: ULong = 3uL): GameState = play(seed) { s -> s.current == 0 && s.phase == Phase.draw && s.handIndex == 2 }
    /** A hand that has just ended. With this deal every line of the result is needed: for checking the layout. */
    fun finishedHand(seed: ULong = 3uL): GameState = play(seed) { s -> s.phase == Phase.handOver && s.handIndex == 1 }
    /** The same, but she has won it and leads by two points: for the pictures in the stores. */
    fun wonHand(): GameState = finishedHand(323uL)
    /** The end of a short game. */
    fun finishedGame(seed: ULong = 2uL): GameState = play(seed) { s -> s.phase == Phase.handOver && s.handIndex == s.handCount - 1 }.applying(Action.NextHand, 0)
}
