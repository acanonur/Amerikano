package com.amerikano.core

object Tutorial {
    /**
     * The fixed deal of the tutorial (contract: one set of 3 and one run of 3). Seat 0 holds 7♠ 7♥ 7♣ + 5♦ 6♦ and cards
     * that do not fit. She draws from the deck and throws K♥; seat 3 throws 4♦; she takes 4♦ and opens.
     */
    fun scriptedState(playerName: String, botNames: List<String>): GameState {
        val names = botNames + listOf("Ayşe", "Mehmet", "Zeynep").drop(botNames.size)
        val pool = Card.makeDeck(2, 2).toMutableList()
        fun cards(spec: String): List<Card> = spec.split(" ").map { token ->
            val suit = when (token.last()) { 's' -> Suit.SPADES; 'h' -> Suit.HEARTS; 'd' -> Suit.DIAMONDS; else -> Suit.CLUBS }
            val rank = token.dropLast(1).toInt()
            pool.removeAt(pool.indexOfFirst { it.suit == suit && it.rank == rank })
        }
        val hands = listOf(
            cards("7s 7h 7c 5d 6d 2s 9c 13h 3c 11d 1s 10h 12c"),
            cards("3h 3c 5s 5c 8d 8h 10s 10c 9h 9s 6d 6s 12s"),
            cards("3d 3s 4s 4c 6h 6c 7h 7d 11h 11c 8c 9d 13d"),
            cards("9d 9c 10h 10s 6c 6s 8h 8c 2s 2c 3h 3s 4d"),
        )
        val discard = cards("4c")
        val draws = cards("11s 5h 4h 9h").reversed()        // the top of the deck is last
        val players = listOf(PlayerState(0, playerName, isBot = false)) +
            (0 until 3).map { PlayerState(it + 1, names[it], isBot = true, botLevel = BotLevel.hard) }
        return GameState.scripted(players, RuleConfig(), hands, pool + draws, discard, contractIndex = 0)
    }

    /**
     * The same deal, ready for the lesson: it is her turn to draw, she may open right away, and whichever pile she draws
     * from, the card completes her opening. On the open pile it is the card she sees there.
     */
    fun lessonState(playerName: String, botNames: List<String>): GameState {
        val s = scriptedState(playerName, botNames)
        val me = s.players[0]
        val deck = s.deck.toMutableList()
        val pile = s.discard.toMutableList()
        val fits = deck.indices.filter { Solver.findOpening(me.hand + deck[it], s.contract, s.config) != null }
        if (fits.size > 1) {
            pile[pile.lastIndex] = deck[fits.first()].also { deck[fits.first()] = pile[pile.lastIndex] }
            deck[deck.lastIndex] = deck[fits.last()].also { deck[fits.last()] = deck[deck.lastIndex] }
        }
        return s.copy(deck = deck, discard = pile, current = 0, phase = Phase.draw, players = listOf(me.copy(turnsTaken = maxOf(1, me.turnsTaken))) + s.players.drop(1))
    }
}
