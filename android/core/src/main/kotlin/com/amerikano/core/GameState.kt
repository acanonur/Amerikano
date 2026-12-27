package com.amerikano.core

import kotlinx.serialization.Serializable

@Suppress("EnumEntryName")
@Serializable
enum class BotLevel { easy, normal, hard }

@Serializable
data class PlayerState(
    val id: Int,                         // seat
    val name: String,
    val uid: String? = null,             // account (online)
    val isBot: Boolean,
    val botLevel: BotLevel = BotLevel.normal,
    val hand: List<Card> = emptyList(),
    val opened: Boolean = false,
    val openedTurn: Int = 0,
    val turnsTaken: Int = 0,
    val claimsUsed: Int = 0,
    val frozenJokers: List<Int> = emptyList(),
    val totalScore: Int = 0,
    val handsWon: Int = 0,
    val handScores: List<Int> = emptyList(),
    /** Online: ran out of time twice in a row, so the computer plays the seat until this person is back. */
    val away: Boolean? = null,
) {
    val isAway: Boolean get() = away == true
}

@Suppress("EnumEntryName")
@Serializable
enum class Phase { draw, play, handOver, gameOver }

@Serializable
data class HandResult(
    val winnerSeat: Int? = null,
    val points: List<Int>,
    val multiplier: Int,
    val reason: String,
    val remainingHands: List<List<Card>>,
)

/** Why a move is not allowed. The message is the engine's own (Turkish) one; the app shows its own texts. */
sealed class GameError(message: String) : Exception(message) {
    class NotYourTurn : GameError("Sıra sende değil.")
    class WrongPhase : GameError("Şu an bu hamle yapılamaz.")
    class InvalidCard : GameError("Geçersiz kart.")
    class CannotOpenYet : GameError("İlk turda açılamaz.")
    class InvalidOpening(message: String) : GameError(message)
    class CannotLayOff(message: String) : GameError(message)
    class ClaimNotAllowed(message: String) : GameError(message)
    class DeckEmpty : GameError("Çekilecek kart kalmadı.")
    class FrozenJoker : GameError("Alınan joker bir tur beklemeli.")
}

@Serializable(with = ActionSerializer::class)
sealed interface Action {
    data object DrawDeck : Action
    data object DrawDiscard : Action
    /** Takes the thrown card out of turn. */
    data object Claim : Action
    /** `discard` only when going out from the hand. */
    data class Open(val groups: List<List<Int>>, val discard: Int?) : Action
    data class LayOff(val card: Int, val meld: Int, val option: LayOffOption) : Action
    /** After opening: one more set or run on the table. */
    data class NewGroup(val cards: List<Int>) : Action
    data class Discard(val card: Int) : Action
    data object NextHand : Action
    // Online only, handled by the host's session and never by the engine:
    data object MoreTime : Action
    data object LeaveTable : Action
    data object ImBack : Action
    data object PassClaim : Action
}

/** One public move ("what did the others just do?"). A card from the deck is noted without saying which one it was. */
@Serializable
data class Move(val seq: Int, val seat: Int, val kind: Kind, val card: Card? = null, val count: Int? = null) {
    @Suppress("EnumEntryName")
    @Serializable
    enum class Kind { drawDeck, drawDiscard, claim, open, newGroup, layOff, swapJoker, discard }
}

/**
 * A whole game. Treat it as a value: `applying` returns the next position and leaves this one alone.
 * Piles have their top card LAST.
 */
@Serializable
data class GameState(
    var config: RuleConfig,
    var contracts: List<Contract>,
    var handIndex: Int = 0,
    var dealer: Int = 0,
    var current: Int = 0,
    var phase: Phase = Phase.draw,
    var players: List<PlayerState>,
    var deck: List<Card> = emptyList(),
    var discard: List<Card> = emptyList(),
    var melds: List<Meld> = emptyList(),
    var nextMeldID: Int = 1,
    var lastDiscardBy: Int? = null,
    var discardFresh: Boolean = false,
    var lastResult: HandResult? = null,
    var lastCardWasJoker: Boolean = false,
    var lastWinnerSeat: Int? = null,
    var reshuffles: Int = 0,
    var log: List<String> = emptyList(),
    var eventSeq: Int = 0,
    /** With a seed every deal can be repeated exactly. */
    var seed: ULong? = null,
    /** Online: when the turn's time runs out, in seconds since 2001-01-01 (the way an iPhone writes a date). */
    var turnDeadline: Double? = null,
    /** Online: the seats that are being asked whether they want the thrown card. */
    var asking: List<Int>? = null,
    /** The latest public moves of this hand, oldest first. */
    var moves: List<Move>? = null,
) {
    val contract: Contract get() = contracts[minOf(handIndex, contracts.size - 1)]
    val handCount: Int get() = contracts.size

    /** The last public move of one seat in this hand. */
    fun lastMove(seat: Int): Move? = moves?.lastOrNull { it.seat == seat }

    /** Who threw the card that lies on top of the pile now, if anybody did. (`lastDiscardBy` still names the last one to throw after their card has been taken.) */
    val topThrownBy: Int?
        get() {
            val top = discard.lastOrNull() ?: return null
            return (moves ?: return lastDiscardBy).lastOrNull { it.kind == Move.Kind.discard && it.card?.id == top.id }?.seat
        }

    fun canOpenNow(seat: Int): Boolean {
        val p = players[seat]
        return !p.opened && (!config.noOpenOnFirstRound || p.turnsTaken >= 2)
    }

    fun canLayOff(seat: Int): Boolean {
        val p = players[seat]
        return p.opened && p.turnsTaken >= p.openedTurn + config.layOffDelayTurns
    }

    fun canLayNewGroup(seat: Int): Boolean = config.newGroupsAfterOpening && canLayOff(seat)

    /** Fewest points first, then most hands won, then whoever won the last hand. */
    val standings: List<PlayerState>
        get() = players.sortedWith(compareBy({ it.totalScore }, { -it.handsWon }, { if (it.id == lastWinnerSeat) 0 else 1 }))

    fun claimEligibleSeats(): List<Int> {
        if (phase != Phase.draw || !discardFresh || discard.isEmpty()) return emptyList()
        return players.indices.filter { it != current && it != lastDiscardBy && players[it].claimsUsed < config.outOfTurnPickLimit }
    }

    /** What one seat may see: the others' cards and the deck are hidden. */
    fun redacted(seat: Int): GameState = copy(
        players = players.mapIndexed { i, p -> if (i == seat) p else p.copy(hand = List(p.hand.size) { Card.hidden }) },
        deck = List(deck.size) { Card.hidden },
        asking = if (asking?.contains(seat) == true) listOf(seat) else null,
        seed = null,
    )

    // MARK: Changing it (only ever on a copy)

    internal inline fun update(seat: Int, change: (PlayerState) -> PlayerState) {
        players = players.mapIndexed { i, p -> if (i == seat) change(p) else p }
    }

    internal fun addLog(text: String) {
        log = (log + text).takeLast(40)
        eventSeq += 1
    }

    internal fun note(seat: Int, kind: Move.Kind, card: Card? = null, count: Int? = null) {
        val list = moves ?: emptyList()
        moves = (list + Move((list.lastOrNull()?.seq ?: 0) + 1, seat, kind, card, count)).takeLast(movesKept)
    }

    internal fun startHand() {
        val rng = seed?.let { SeededBits(it + handIndex.toULong() * 0x9E37_79B9_7F4A_7C15uL) } ?: SystemBits
        val cards = Card.makeDeck(config.decks, config.jokers).toMutableList()
        cards.shuffleLikeSwift(rng)
        melds = emptyList()
        nextMeldID = 1
        lastResult = null
        lastCardWasJoker = false
        reshuffles = 0
        dealer = handIndex % players.size
        val hands = List(players.size) { ArrayList<Card>() }
        repeat(config.cardsPerPlayer) { for (h in hands) h.add(cards.removeAt(cards.size - 1)) }
        players = players.mapIndexed { i, p ->
            p.copy(hand = hands[i], opened = false, openedTurn = 0, turnsTaken = 0, claimsUsed = 0, frozenJokers = emptyList())
        }
        discard = listOf(cards.removeAt(cards.size - 1))
        deck = cards
        lastDiscardBy = null
        discardFresh = false
        current = (dealer + 1) % players.size
        phase = Phase.draw
        turnDeadline = null
        asking = null
        moves = emptyList()
        addLog("El ${handIndex + 1}: ${contract.name}")
    }

    /** "One more hand": the same players go on after the last hand, or null while the game is still running. */
    fun withExtraHand(): GameState? {
        if (phase != Phase.gameOver) return null
        val list = RuleSets.find(config.ruleSetId).hands
        val played = contracts.mapTo(HashSet()) { it.id }
        val next = list.firstOrNull { it.id !in played } ?: list[contracts.size % list.size]
        return copy(contracts = contracts + next).also { it.handIndex = it.contracts.size - 1; it.startHand() }
    }

    companion object {
        const val movesKept = 24

        fun new(players: List<PlayerState>, config: RuleConfig, seed: ULong? = null): GameState {
            var hands = RuleSets.schedule(config)
            if (config.handOrder == HandOrder.random) {
                val last = hands.lastOrNull { it.goOutFromHand }
                val rest = hands.filter { it.id != last?.id }.toMutableList()
                rest.shuffleLikeSwift(seed?.let { SeededBits(it xor 0xA5A5_A5A5uL) } ?: SystemBits)
                hands = rest + listOfNotNull(last)
            }
            return GameState(config = config, contracts = hands, players = players, seed = seed).also { it.startHand() }
        }

        /** A deal with every card given, for the tutorial and for tests. */
        fun scripted(players: List<PlayerState>, config: RuleConfig, hands: List<List<Card>>, deck: List<Card>,
                     discard: List<Card>, contractIndex: Int): GameState {
            val contracts = RuleSets.find(config.ruleSetId).hands
            return GameState(
                config = config, contracts = contracts, handIndex = contractIndex.coerceIn(0, contracts.size - 1),
                dealer = players.size - 1, players = players.mapIndexed { i, p -> p.copy(hand = hands.getOrElse(i) { emptyList() }) },
                deck = deck, discard = discard,
            ).also { it.addLog("El ${it.handIndex + 1}: ${it.contract.name}") }
        }
    }
}
