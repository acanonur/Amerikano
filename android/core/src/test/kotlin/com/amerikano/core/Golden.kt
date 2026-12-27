package com.amerikano.core

import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.doubleOrNull

/** Everything about a position as one line of text, written the same way in Swift (`Golden` in GoldenTests.swift). */
object Golden {
    fun ids(c: List<Card>) = c.joinToString(",") { it.id.toString() }
    private fun nums(c: List<Int>) = c.joinToString(",")
    private fun groups(g: List<List<Int>>) = g.joinToString(";") { nums(it) }

    fun text(s: GameState): String = buildString {
        append("${s.handIndex} ${s.dealer} ${s.current} ${s.phase} ${s.nextMeldID} ${s.lastDiscardBy ?: -1} ${s.discardFresh} ${s.reshuffles} ${s.eventSeq} ${s.lastCardWasJoker} ${s.lastWinnerSeat ?: -1}")
        append("|" + s.contracts.joinToString(",") { it.id.toString() })
        for (p in s.players) append("|${p.id} ${p.isBot} ${p.botLevel} ${ids(p.hand)} ${p.opened} ${p.openedTurn} ${p.turnsTaken} ${p.claimsUsed} [${nums(p.frozenJokers)}] ${p.totalScore} ${p.handsWon} [${nums(p.handScores)}]")
        append("|deck ${ids(s.deck)}|pile ${ids(s.discard)}")
        for (m in s.melds) append("|${m.id} ${m.owner} ${m.kind} ${ids(m.cards)} ${m.suit?.ordinal ?: -1} ${m.low} ${m.rank}")
        s.lastResult?.let { r -> append("|result ${r.winnerSeat ?: -1} ${nums(r.points)} ${r.multiplier} ${r.reason} ${r.remainingHands.joinToString(";") { ids(it) }}") }
        append("|moves")
        for (m in s.moves ?: emptyList()) append(" ${m.seq}:${m.seat}:${m.kind}:${m.card?.id ?: -1}:${m.count ?: -1}")
        append("|${s.log.lastOrNull() ?: ""}")
    }

    fun text(o: LayOffOption): String = when (o) {
        LayOffOption.RunLow -> "low"
        LayOffOption.RunHigh -> "high"
        LayOffOption.SetAdd -> "set"
        is LayOffOption.Swap -> "swap${o.joker}"
    }

    fun text(a: Action): String = when (a) {
        Action.DrawDeck -> "deck"
        Action.DrawDiscard -> "pile"
        Action.Claim -> "claim"
        is Action.Open -> "open(${groups(a.groups)})${a.discard ?: ""}"
        is Action.LayOff -> "add(${a.card},${a.meld},${text(a.option)})"
        is Action.NewGroup -> "new(${nums(a.cards)})"
        is Action.Discard -> "throw(${a.card})"
        Action.NextHand -> "next"
        else -> "table"
    }

    fun text(s: ClaimDesk.Step): String = when (s) {
        ClaimDesk.Step.Nothing -> "0"
        is ClaimDesk.Step.Ask -> "?" + nums(s.seats)
        is ClaimDesk.Step.Give -> "!${s.seat}"
    }

    fun text(t: Tray, c: TrayRules.Check): String {
        val plates = c.plates.joinToString(",") { p ->
            when (p) {
                TrayRules.Status.Empty -> "empty"
                is TrayRules.Status.Complete -> "${p.kind}${p.size}"
                TrayRules.Status.Unfinished -> "unfinished"
                is TrayRules.Status.Impossible -> if (p.setLike) "noSet" else "noRun"
            }
        }
        return "${t.active} ${groups(t.plates)} $plates ${c.needs.joinToString("+") { "${it.kind}${it.size}:${nums(it.cards)}" }} ${c.ready}"
    }

    fun advice(s: GameState, seat: Int): String = buildString {
        val h = Advisor.hint(s, seat)
        val p = s.players[seat]
        append("${h.kind} ${nums(h.cardIDs)} ${groups(h.groups)} ${h.meldID ?: -1} ${h.option?.let { text(it) } ?: "-"} ${h.discardID ?: -1} ${h.action?.let { text(it) } ?: "-"}")
        append(" " + h.missing.joinToString("+") { "${it.kind}${it.size}:${it.have}" })
        append("|" + Advisor.contractProgress(s, seat).joinToString("+") { "${it.kind}${it.size}:${it.satisfied}:${it.have}:${nums(it.cardIDs)}" })
        append("|" + groups(Advisor.newGroupsNow(s, seat)) + "|" + groups(Advisor.canOpenNow(s, seat) ?: emptyList()))
        append("|${Advisor.claimWouldHelp(s, seat)} ${Bot.wantsClaim(s, seat)} ${Planner.missing(p.hand, s.contract, s.config)}")
        val a = Solver.arrangeHand(p.hand, s.contract, s.config)
        append("|" + a.groups.joinToString("+") { "${it.id}:${it.kind ?: "-"}:${nums(it.cardIDs)}:${it.complete}:${it.missing}:${it.contractRelevant}" })
        append("|" + nums(Solver.sortedByRank(p.hand)) + "|" + nums(Solver.sortedBySuit(p.hand)))
        p.hand.firstOrNull()?.let { first ->
            append("|" + Advisor.legalTargets(s, seat, first.id).joinToString("+") { t -> "${t.meld}:" + t.options.joinToString(",") { text(it) } })
        }
    }

    /** FNV-1a over the UTF-8 bytes, as 16 hexadecimal digits. */
    fun digest(s: String): String {
        var h = 0xCBF2_9CE4_8422_2325uL
        for (b in s.toByteArray()) h = (h xor b.toUByte().toULong()) * 0x0000_0100_0000_01B3uL
        return h.toString(16).padStart(16, '0')
    }
}

/** The same JSON whatever the order of the keys and whether a number is written as 1 or 1.0. */
fun JsonElement.sorted(): String = when (this) {
    is JsonObject -> entries.sortedBy { it.key }.joinToString(",", "{", "}") { "${it.key}:${it.value.sorted()}" }
    is JsonArray -> joinToString(",", "[", "]") { it.sorted() }
    is JsonNull -> "null"
    is JsonPrimitive -> if (isString) toString() else doubleOrNull?.takeIf { content.length < 16 }?.toString() ?: content
}
