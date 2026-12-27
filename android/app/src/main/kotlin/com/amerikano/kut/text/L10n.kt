package com.amerikano.kut.text

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import com.amerikano.core.Card
import com.amerikano.core.Contract
import com.amerikano.core.GroupKind
import com.amerikano.core.RuleConfig
import com.amerikano.core.RuleSets
import com.amerikano.core.Suit
import java.util.Locale

/** Looks up a text in the active language and fills in its values. */
@Suppress("FunctionName")
fun L(key: String, vararg args: Any?): String {
    if (args.size == 1 && args[0] == 1) L10n.forOne(key)?.let { return it }
    val text = L10n.string(key)
    return if (args.isEmpty()) text else String.format(L10n.locale, text, *args)
}

/** All texts come from App/Localization/L10n.swift (see Tools/make_android_strings.py). */
object L10n {
    /** True: Turkish, false: English. Compose state, so every text follows when the language changes. */
    var turkish by mutableStateOf(Locale.getDefault().language == "tr")

    /** For upper case ("i" becomes "İ" in Turkish). */
    val locale: Locale get() = if (turkish) Locale.forLanguageTag("tr-TR") else Locale.US

    fun string(key: String): String = (if (turkish) L10nTable.tr else L10nTable.en)[key] ?: key

    /** "1 card" instead of "1 cards". Turkish nouns keep their form after a number. */
    fun forOne(key: String): String? = if (turkish) null else L10nTable.enOne[key]

    /** What a table plays: "Kolay Set · 4 el". */
    fun rulesLine(config: RuleConfig): String =
        ruleSetName(config.ruleSetId).substringBefore("(").trim() + " · " + L("common.hands", RuleSets.schedule(config).size)

    fun ruleSetName(id: String): String = L("ruleset." + RuleSets.find(id).id)

    private val trAdjectives = mapOf(3 to "üçlü", 4 to "dörtlü", 5 to "beşli", 6 to "altılı", 7 to "yedili", 8 to "sekizli")
    private val trNumbers = listOf("", "", "iki", "üç", "dört", "beş", "altı", "yedi", "sekiz", "dokuz", "on")
    private val enNumbers = listOf("", "", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten")

    /** "üçlü küt", "dörtlü seri", "çift" / "set of 3", "run of 4", "pair". */
    fun groupName(kind: GroupKind, size: Int, count: Int = 1): String {
        val many = count > 1
        if (kind == GroupKind.pair) return if (many) L("group.pairs") else L("group.pair")
        if (!turkish) {
            if (kind == GroupKind.set) return if (many) L("group.sets", size) else L("group.set", size)
            return if (many) L("group.runs", size) else L("group.run", size)
        }
        return (trAdjectives[size] ?: "$size’li") + if (kind == GroupKind.set) " küt" else " seri"
    }

    /** "1 üçlü küt + 1 üçlü seri", always made from the requirements. */
    fun contractPhrase(contract: Contract): String {
        if (contract.requirements.isEmpty()) return if (contract.goOutFromHand) L("contract.goOut") else contract.name
        // The words of one group stay in one line: "1 üçlü küt + | 1 üçlü seri", not "1 üçlü küt + 1 | üçlü seri".
        return contract.requirements.joinToString(" + ") { ("${it.count} " + groupName(it.kind, if (it.kind == GroupKind.pair) 2 else it.size, it.count)).replace(' ', '\u00A0') }
    }

    /** What is special about this hand, when something is. */
    fun contractRule(contract: Contract): String? = if (contract.goOutFromHand) L("tray.goOutRule") else if (contract.firstToOpenWins) L("game.firstWins") else null

    /** The name of a card in words: "Maça yedi", "Joker", "Kapalı kart". */
    fun cardName(card: Card): String {
        if (card.isHidden) return L("a11y.faceDown")
        val suit = when (card.suit) {
            Suit.SPADES -> "suit.spades"
            Suit.HEARTS -> "suit.hearts"
            Suit.DIAMONDS -> "suit.diamonds"
            Suit.CLUBS -> "suit.clubs"
            null -> return L("a11y.joker")
        }
        val rank = when (card.rank) {
            1 -> L("rank.ace")
            11 -> L("rank.jack")
            12 -> L("rank.queen")
            13 -> L("rank.king")
            else -> (if (turkish) trNumbers else enNumbers).getOrElse(card.rank) { "${card.rank}" }
        }
        return L("a11y.card", L(suit), rank).replaceFirstChar { it.uppercase(locale) }
    }

    /** Turkish genitive with vowel harmony: Ayşe’nin, Mehmet’in, Ayla’nın. In English the text itself has the ’s. */
    fun possessive(name: String): String {
        if (!turkish) return name
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return name
        val lower = trimmed.lowercase(Locale.forLanguageTag("tr-TR"))
        val vowels = "aeıioöuü"
        val lastVowel = lower.lastOrNull { it in vowels } ?: return "$trimmed’in"
        val softL = lower in setOf("kemal", "cemal", "nihal", "bilal", "hilal", "kamal", "cemil")
        val front = softL || lastVowel in "eiöü"
        val rounded = lastVowel in "oöuü" && !softL
        val suffix = if (front) (if (rounded) "ü" else "i") else (if (rounded) "u" else "ı")
        return trimmed + "’" + (if (lower.last() in vowels) "n" else "") + suffix + "n"
    }
}
