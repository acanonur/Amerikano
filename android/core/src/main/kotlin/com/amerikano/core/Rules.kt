package com.amerikano.core

import kotlinx.serialization.Serializable

@Serializable
data class Requirement(val kind: GroupKind, val size: Int, val count: Int = 1)

/** One group a hand asks for. */
data class Need(val kind: GroupKind, val size: Int)

/** What has to be laid down in one hand to open. */
@Serializable
data class Contract(
    val id: Int,
    val name: String,
    val requirements: List<Requirement>,
    /** "Arabitiş": the whole hand goes down in one move and that ends the hand. */
    val goOutFromHand: Boolean = false,
) {
    /** One entry per group. */
    val expanded: List<Need>
        get() = requirements.flatMap { r -> List(r.count) { Need(r.kind, if (r.kind == GroupKind.pair) 2 else r.size) } }

    /** Three sets of four: nothing can be added to full sets, and the one card that is left makes no group. Nobody could ever finish this hand, so whoever opens first wins it. */
    val firstToOpenWins: Boolean
        get() = !goOutFromHand && requirements.all { it.kind == GroupKind.set && it.size == 4 } && requirements.sumOf { it.count } == 3

    companion object {
        /** The Turkish name written to the game's own log. The app makes its own texts from `requirements`. */
        internal fun autoName(reqs: List<Requirement>): String {
            val nums = listOf("", "Bir", "İki", "Üç", "Dört", "Beş", "Altı", "Yedi", "Sekiz")
            val sizes = listOf("", "", "", "üçlü", "dörtlü", "beşli", "altılı", "yedili", "sekizli")
            return reqs.joinToString(" + ") { r ->
                val n = nums[minOf(r.count, 8)]
                when (r.kind) {
                    GroupKind.pair -> "$n çift"
                    GroupKind.set -> "$n ${sizes[r.size]} küt"
                    GroupKind.run -> "$n ${sizes[r.size]} seri"
                }
            }
        }
    }
}

data class RuleSet(val id: String, val name: String, val hands: List<Contract>)

@Suppress("EnumEntryName")
@Serializable
enum class HandOrder { sequential, random }

/** Every option of the game. A key that is missing in a saved game or a room gets its default. */
@Serializable
data class RuleConfig(
    val ruleSetId: String = "kolay-set-16",
    val handOrder: HandOrder = HandOrder.sequential,
    val decks: Int = 2,
    val jokers: Int = 2,
    val cardsPerPlayer: Int = 13,
    val noOpenOnFirstRound: Boolean = true,
    val jokerInFirstMeld: Boolean = false,
    /** Without a joker it is nearly impossible to go out from the hand. */
    val jokerInGoOut: Boolean = true,
    val jokerInPairs: Boolean = false,
    val jokerSwap: Boolean = true,
    val jokerSwapWaitTurns: Int = 1,
    val layOffDelayTurns: Int = 1,
    val setAllowDuplicateSuit: Boolean = false,
    val outOfTurnPickLimit: Int = 4,
    val outOfTurnPickExtraCard: Boolean = true,
    val notOpenedPenalty: Int = 100,
    val doubleIfNobodyOpened: Boolean = true,
    val doubleIfJokerFinish: Boolean = true,
    val doubleIfGoOutFromHand: Boolean = true,
    /** After opening, further sets and runs may be laid down on later turns, jokers included. */
    val newGroupsAfterOpening: Boolean = true,
    /** How many hands a game has; null = the whole list (see `RuleSets.schedule`). */
    val handsToPlay: Int? = null,
)

object RuleSets {
    private fun set(size: Int, count: Int = 1) = Requirement(GroupKind.set, size, count)
    private fun run(size: Int, count: Int = 1) = Requirement(GroupKind.run, size, count)
    private fun pairs(count: Int) = Requirement(GroupKind.pair, 2, count)
    private fun c(id: Int, vararg reqs: Requirement, name: String? = null, goOut: Boolean = false) =
        Contract(id, name ?: Contract.autoName(reqs.toList()), reqs.toList(), goOut)

    val klasik13 = RuleSet("klasik-13", "Klasik (13 el)", listOf(
        c(1, set(3)), c(2, run(3)), c(3, run(3), set(3)), c(4, set(3, 2)), c(5, run(3, 2)), c(6, set(3), run(3)),
        c(7, set(4)), c(8, run(4)), c(9, set(4), run(4)), c(10, set(4, 2)), c(11, run(4, 2)), c(12, set(4), run(4)),
        c(13, run(5), name = "Beşli seri + elden bitiş", goOut = true),
    ))

    val kolay16 = RuleSet("kolay-set-16", "Kolay Set (16 el)", listOf(
        c(1, set(3), run(3)), c(2, set(4), run(3)), c(3, run(4), set(3)), c(4, set(3, 2)), c(5, run(3, 2)),
        c(6, set(4)), c(7, run(4)), c(8, set(4), run(4)), c(9, set(4, 2)), c(10, run(4, 2)), c(11, run(3, 3)),
        c(12, set(3, 3)), c(13, run(6), name = "Altılama"), c(14, run(3, 2), set(3, 2), name = "Cazip"),
        c(15, pairs(4)), c(16, name = "Arabitiş", goOut = true),
    ))

    val zor1 = RuleSet("zor-set-1", "Zor Set 1 (14 el)", listOf(
        c(1, pairs(5)), c(2, pairs(6)), c(3, pairs(7)), c(4, set(4, 3)), c(5, run(4, 3)), c(6, run(5, 2)),
        c(7, run(7)), c(8, run(8)), c(9, set(4), run(4)), c(10, run(6), set(4)), c(11, set(3, 4)), c(12, run(3, 4)),
        c(13, run(3, 2), set(3, 2), name = "Cazip"), c(14, name = "Arabitiş", goOut = true),
    ))

    val zor2 = RuleSet("zor-set-2", "Zor Set 2 (17 el)", listOf(
        c(1, pairs(6)), c(2, pairs(4), run(3)), c(3, set(4, 2), run(4)), c(4, run(4, 2), set(4)),
        c(5, run(3, 2), set(3, 2), name = "Cazip"), c(6, run(6), set(4)), c(7, run(5, 2)), c(8, set(4, 2)),
        c(9, run(4, 2)), c(10, set(4, 3)), c(11, run(4, 3)), c(12, run(7)), c(13, run(8), set(3)), c(14, set(4), run(4)),
        c(15, run(3, 3), set(3)), c(16, set(3, 3), run(3)), c(17, name = "Arabitiş", goOut = true),
    ))

    val all = listOf(kolay16, klasik13, zor1, zor2)
    fun find(id: String): RuleSet = all.firstOrNull { it.id == id } ?: kolay16

    /** The hands of one game. A short game takes hands spread evenly over the list, always with the first and the last. */
    fun schedule(config: RuleConfig): List<Contract> {
        val hands = find(config.ruleSetId).hands
        val wanted = config.handsToPlay ?: return hands
        if (wanted < 1 || wanted >= hands.size) return hands
        if (wanted == 1) return listOf(hands[0])
        val last = hands.size - 1
        val gaps = wanted - 1
        return (0 until wanted).map { hands[(2 * it * last + gaps) / (2 * gaps)] }
    }
}
