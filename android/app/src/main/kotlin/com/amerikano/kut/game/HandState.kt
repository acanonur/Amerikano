package com.amerikano.kut.game

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.amerikano.core.Card
import com.amerikano.core.Contract
import com.amerikano.core.HandGroup
import com.amerikano.core.RuleConfig
import com.amerikano.core.Solver
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/** Her own order of the cards, and the way back. Cards are only sorted when she asks for it; new ones go to the end. */
class HandState(private val scope: CoroutineScope, private val onOrder: (List<Int>) -> Unit = {}) {
    private class Snap(val order: List<Int>, val groups: List<HandGroup>?)

    var order by mutableStateOf<List<Int>>(emptyList())
        private set
    /** Set while the hand is laid out in groups ("Otomatik Diz"). */
    var groups by mutableStateOf<List<HandGroup>?>(null)
        private set
    /** Cards that have just arrived: they carry a "new" badge for three seconds. */
    var fresh by mutableStateOf<Set<Int>>(emptySet())
        private set
    /** The cards move one after the other, so the eye can follow. */
    var staggering by mutableStateOf(false)
        private set
    private val back = ArrayDeque<Snap>()

    private fun put(newOrder: List<Int>, newGroups: List<HandGroup>?) { order = newOrder; groups = newGroups; onOrder(newOrder) }

    fun ordered(hand: List<Card>): List<Card> {
        val place = order.withIndex().associate { (i, id) -> id to i }
        return hand.sortedBy { place[it.id] ?: Int.MAX_VALUE }
    }

    /** The groups without cards that have left the hand; cards that came later are one more group at the end. */
    fun shownGroups(hand: List<Card>): List<HandGroup>? {
        val groups = groups ?: return null
        val inHand = hand.mapTo(HashSet()) { it.id }
        val out = groups.map { g -> g.copy(cardIDs = g.cardIDs.filter { inHand.remove(it) }) }.filterTo(ArrayList()) { it.cardIDs.isNotEmpty() }
        val rest = ordered(hand).map { it.id }.filter { it in inHand }
        if (rest.isNotEmpty()) out.add(HandGroup(LATER, null, rest, complete = false, missing = 0, contractRelevant = false))
        return out
    }

    /** A new deal: sorted once by suit, as everybody expects it. */
    fun reset(hand: List<Card>) { back.clear(); fresh = emptySet(); put(Solver.sortedBySuit(hand), null) }

    fun sync(hand: List<Card>) {
        if (order.isEmpty() && hand.isNotEmpty()) return reset(hand)
        val known = order.toSet()
        val added = hand.map { it.id }.filter { it !in known }
        if (added.isEmpty()) return
        put(order + added, groups)
        fresh = fresh + added
        scope.launch { delay(3_000); fresh = fresh - added.toSet() }
    }

    /** A saved game comes back the way it was left. */
    fun restore(saved: List<Int>) { if (saved.isNotEmpty()) { back.clear(); put(saved, null) } }

    private fun remember() { back.addLast(Snap(order, groups)); if (back.size > 20) back.removeFirst() }

    /** Cards that came after this step stay in the hand, cards that left it do not come back. */
    fun undo(hand: List<Card>): Boolean {
        val snap = back.removeLastOrNull() ?: return false
        put((snap.order + hand.map { it.id }).distinct(), snap.groups)
        stagger()
        return true
    }

    private fun gone(visible: List<Int>) = order - visible.toSet()

    fun move(id: Int, to: Int, hand: List<Card>) {
        val now = ordered(hand).map { it.id }
        if (id !in now) return
        val next = (now - id).toMutableList().apply { add(to.coerceIn(0, size), id) }
        if (next == now) return
        remember()
        put(next + gone(now), null)
    }

    fun nudge(id: Int, by: Int, hand: List<Card>) {
        val now = ordered(hand).map { it.id }
        val to = now.indexOf(id) + by
        if (id in now && to in now.indices) move(id, to, hand)
    }

    fun sortByRank(hand: List<Card>) = arrange(Solver.sortedByRank(hand), null, hand)
    fun sortBySuit(hand: List<Card>) = arrange(Solver.sortedBySuit(hand), null, hand)

    fun autoArrange(hand: List<Card>, contract: Contract, config: RuleConfig) {
        val done = Solver.arrangeHand(ordered(hand), contract, config)
        arrange(done.order + ordered(hand).map { it.id }.filter { it !in done.order }, done.groups, hand)
    }

    private fun arrange(ids: List<Int>, groups: List<HandGroup>?, hand: List<Card>) {
        remember()
        put(ids + gone(hand.map { it.id }), groups)
        stagger()
    }

    private fun stagger() {
        staggering = true
        scope.launch { delay(900); staggering = false }
    }

    companion object { const val LATER = 9_000 }
}
