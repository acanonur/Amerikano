package com.amerikano.core

/**
 * The thrown card and who may have it: first the player in turn, then anybody else in turn order (who draws one more card
 * for it). Lives on the phone that referees the game; it knows nothing about clocks or screens.
 *
 * - A computer never takes the card while the person in turn is still thinking.
 * - People are asked only when the card would bring them closer to opening, or when they asked for it themselves.
 */
class ClaimDesk {
    sealed interface Step {
        /** Nobody out of turn takes it (now): the player in turn goes on. */
        data object Nothing : Step
        /** These people may want it and have not answered yet. */
        data class Ask(val seats: List<Int>) : Step
        /** This seat takes it out of turn. */
        data class Give(val seat: Int) : Step
    }

    private var card: Int? = null
    private val declined = HashSet<Int>()
    private val wanting = HashSet<Int>()
    private val curious = HashSet<Int>()            // asked to see the offer although the card does not obviously help

    /** Call with the current state before anything else: another card means new questions. True for a new card. */
    fun sync(s: GameState): Boolean {
        val now = throwID(s)
        if (now == card) return false
        declined.clear(); wanting.clear(); curious.clear()
        card = now
        return now != null
    }

    /** Somebody has said yes and is waiting for the card. */
    val somebodyWants: Boolean get() = wanting.isNotEmpty()

    fun decline(seat: Int) { declined.add(seat); wanting.remove(seat); curious.remove(seat) }
    fun want(seat: Int) { wanting.add(seat); declined.remove(seat) }
    fun ask(seat: Int) { curious.add(seat); declined.remove(seat) }

    /**
     * `timeIsUp`: the people who were asked had their time (online). `inTurnPassed`: the player in turn wants to draw
     * from the deck, so the card is free for the others.
     */
    fun step(s: GameState, timeIsUp: Boolean = false, inTurnPassed: Boolean = false): Step {
        val from = s.lastDiscardBy
        if (throwID(s) == null || from == null) return Step.Nothing
        val inTurn = s.players[s.current]
        val computerInTurn = inTurn.isBot || inTurn.isAway
        if (computerInTurn && Bot.nextAction(s, s.current) == Action.DrawDiscard) return Step.Nothing

        val eligible = s.claimEligibleSeats()
        val order = (1 until s.players.size).map { (from + it) % s.players.size }.filter { it in eligible }
        val undecided = if (timeIsUp) emptyList() else order.filter {
            val p = s.players[it]
            !p.isBot && !p.isAway && it !in declined && it !in wanting && (it in curious || Advisor.claimWouldHelp(s, it))
        }
        // Somebody said yes: they get it, unless a person who comes before them has not answered yet.
        if (computerInTurn || inTurnPassed || timeIsUp) order.firstOrNull { it in wanting }?.let { taker ->
            if (undecided.none { order.indexOf(it) < order.indexOf(taker) }) return Step.Give(taker)
        }
        if (undecided.isNotEmpty()) return Step.Ask(undecided)
        if (computerInTurn || inTurnPassed) {
            order.firstOrNull { s.players[it].isBot && Bot.wantsClaim(s, it) }?.let { return Step.Give(it) }
        }
        return Step.Nothing
    }

    companion object {
        /** A number for the card that was thrown last, or null when there is none that could be taken. */
        fun throwID(s: GameState): Int? {
            if (s.phase != Phase.draw || !s.discardFresh || s.discard.isEmpty()) return null
            return s.handIndex * 10_000 + (s.moves?.lastOrNull { it.kind == Move.Kind.discard }?.seq ?: (s.eventSeq % 10_000))
        }
    }
}
