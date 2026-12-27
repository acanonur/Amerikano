package com.amerikano.kut

import com.amerikano.core.Card
import com.amerikano.core.GameState
import com.amerikano.core.PlayerState
import com.amerikano.core.RuleConfig
import com.amerikano.core.Suit

/**
 * A deal with chosen cards. "7s 10h" is the seven of spades and the ten of hearts; `deck` starts with the card that is drawn
 * first. Players without chosen cards get 13 of those that are left.
 */
fun deal(players: List<PlayerState>, contract: Int, hands: Map<Int, String>, deck: String = "", thrown: String? = null, config: RuleConfig = RuleConfig()): GameState {
    val pool = Card.makeDeck(2, 2).toMutableList()
    fun cards(spec: String) = spec.split(" ").filter { it.isNotEmpty() }.map { word ->
        val suit = when (word.last()) { 's' -> Suit.SPADES; 'h' -> Suit.HEARTS; 'd' -> Suit.DIAMONDS; else -> Suit.CLUBS }
        pool.removeAt(pool.indexOfFirst { it.suit == suit && it.rank == word.dropLast(1).toInt() })
    }
    val chosen = hands.mapValues { cards(it.value) }
    val next = cards(deck)
    val top = thrown?.let(::cards) ?: listOf(pool.removeAt(3))
    val dealt = players.indices.map { seat -> chosen[seat] ?: List(13) { pool.removeAt(it * 7 % pool.size) } }
    return GameState.scripted(players, config, dealt, pool + next.reversed(), top, contract)
}
