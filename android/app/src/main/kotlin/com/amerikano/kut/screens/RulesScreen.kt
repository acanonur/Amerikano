package com.amerikano.kut.screens

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.amerikano.core.Card
import com.amerikano.core.RuleConfig
import com.amerikano.core.RuleSets
import com.amerikano.core.Suit
import com.amerikano.kut.text.L
import com.amerikano.kut.text.L10n
import com.amerikano.kut.ui.CardView
import com.amerikano.kut.ui.ChoiceRow
import com.amerikano.kut.ui.FitText
import com.amerikano.kut.ui.Glyph
import com.amerikano.kut.ui.M
import com.amerikano.kut.ui.ShellScreen
import com.amerikano.kut.ui.ShellSection
import com.amerikano.kut.ui.Theme
import com.amerikano.kut.ui.Txt

/** The rules with pictures: one panel per idea. */
@Composable
fun RulesScreen(onBack: () -> Unit) = ShellScreen(L("rules.title"), onBack) {
    ShellSection(L("rules.goalTitle")) {
        Txt(L("rules.goalBody"), Theme.body, Theme.ink)
        Txt(L("result.lowestWins"), Theme.bodyStrong, Theme.primary)
    }
    Topic("set", Card(2001, Suit.SPADES, 7), Card(2002, Suit.HEARTS, 7), Card(2003, Suit.CLUBS, 7))
    Topic("run", Card(2004, Suit.DIAMONDS, 4), Card(2005, Suit.DIAMONDS, 5), Card(2006, Suit.DIAMONDS, 6))
    Topic("pair", Card(2007, Suit.SPADES, 9), Card(2008, Suit.DIAMONDS, 9))
    ShellSection(L("rules.turnTitle")) {
        Txt(L("rules.turnBody"), Theme.body, Theme.ink)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(M.s)) {
            listOf("game.step.draw", "game.step.meld", "game.step.discard").forEachIndexed { i, key ->
                if (i > 0) Glyph(Glyph.RIGHT, 20.dp, Theme.inkSoft)
                Column(
                    Modifier.weight(1f).heightIn(min = 72.dp).background(Theme.primary, RoundedCornerShape(M.radiusChip)).semantics(mergeDescendants = true) { }.padding(6.dp),
                    horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center,
                ) {
                    Txt("${i + 1}", Theme.headline, Theme.onPrimary)
                    FitText(L(key), Theme.label, Theme.onPrimary, least = 0.8f)
                }
            }
        }
    }
    Topic("open")
    Topic("layOff")
    Topic("claim")
    Topic("joker", Card(2009, null, 0))
    ShellSection(L("rules.scoreTitle")) {
        Txt(L("rules.scoreBody"), Theme.body, Theme.ink)
        Row(horizontalArrangement = Arrangement.spacedBy(M.m)) {
            for ((card, points) in listOf(Card(2010, Suit.SPADES, 1) to 11, Card(2011, Suit.HEARTS, 13) to 10, Card(2012, null, 0) to 25))
                Column(Modifier.semantics(mergeDescendants = true) { }, horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(M.xs)) {
                    CardView(card, 64.dp)
                    Txt("$points", Theme.number, Theme.ink)
                }
        }
    }
    ShellSection(L("rules.handsTitle")) {
        var list by remember { mutableStateOf(RuleConfig().ruleSetId) }
        ChoiceRow(RuleSets.all.map { it.id to L10n.ruleSetName(it.id) }, list, vertical = true) { list = it }
        val hands = RuleSets.find(list).hands
        Column {
            hands.forEachIndexed { i, contract ->
                Row(Modifier.fillMaxWidth().semantics(mergeDescendants = true) { }.padding(vertical = M.s), horizontalArrangement = Arrangement.spacedBy(M.s)) {
                    Txt("${i + 1}.", Theme.bodyStrong, Theme.primary, Modifier.widthIn(min = 40.dp), TextAlign.End, maxLines = 1)
                    Txt(L10n.contractPhrase(contract), Theme.body, Theme.ink, Modifier.weight(1f))
                }
                if (i < hands.lastIndex) Box(Modifier.fillMaxWidth().height(1.dp).background(Theme.line))
            }
        }
    }
}

@Composable
private fun Topic(name: String, vararg cards: Card) = ShellSection(L("rules.${name}Title")) {
    if (cards.isNotEmpty()) Row(horizontalArrangement = Arrangement.spacedBy(M.s)) { for (c in cards) CardView(c, 72.dp) }
    Txt(L("rules.${name}Body"), Theme.body, Theme.ink)
}
