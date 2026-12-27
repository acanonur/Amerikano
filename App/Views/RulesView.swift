import SwiftUI
import AmerikanoCore

/// Illustrated rules: one card per idea, real card pictures, body 20 throughout.
struct RulesView: View {
    @EnvironmentObject var settings: AppSettings
    let onBack: () -> Void

    @State private var ruleSetId = RuleConfig().ruleSetId

    private func card(_ id: Int, _ suit: Suit?, _ rank: Int) -> Card { Card(id: 2000 + id, suit: suit, rank: rank) }

    var body: some View {
        ShellScreen(title: L("rules.title"), onBack: onBack) {
            RuleTopic(title: L("rules.goalTitle"), text: L("rules.goalBody")) {
                Text(L("result.lowestWins"))
                    .font(Theme.bodyStrong)
                    .foregroundStyle(Theme.primary)
            }

            RuleTopic(title: L("rules.setTitle"), text: L("rules.setBody"),
                      cards: [card(1, .spades, 7), card(2, .hearts, 7), card(3, .clubs, 7)])

            RuleTopic(title: L("rules.runTitle"), text: L("rules.runBody"),
                      cards: [card(4, .diamonds, 4), card(5, .diamonds, 5), card(6, .diamonds, 6)])

            RuleTopic(title: L("rules.pairTitle"), text: L("rules.pairBody"),
                      cards: [card(7, .spades, 9), card(8, .diamonds, 9)])

            RuleTopic(title: L("rules.turnTitle"), text: L("rules.turnBody")) {
                HStack(spacing: Theme.M.s) {
                    stepChip("1", L("game.step.draw"))
                    arrow
                    stepChip("2", L("game.step.meld"))
                    arrow
                    stepChip("3", L("game.step.discard"))
                }
            }

            Group {
                RuleTopic(title: L("rules.openTitle"), text: L("rules.openBody"))
                RuleTopic(title: L("rules.layOffTitle"), text: L("rules.layOffBody"))
                RuleTopic(title: L("rules.claimTitle"), text: L("rules.claimBody"))
            }

            RuleTopic(title: L("rules.jokerTitle"), text: L("rules.jokerBody"),
                      cards: [card(9, nil, 0)])

            RuleTopic(title: L("rules.scoreTitle"), text: L("rules.scoreBody")) {
                HStack(alignment: .top, spacing: Theme.M.m) {
                    scoreSample(card(10, .spades, 1), "11")
                    scoreSample(card(11, .hearts, 13), "10")
                    scoreSample(card(12, nil, 0), "25")
                    Spacer(minLength: 0)
                }
            }

            RuleTopic(title: L("rules.handsTitle"), text: nil) {
                ChoiceRow(options: RuleSets.all.map { (value: $0.id, title: L10n.ruleSetName($0.id)) },
                          selection: $ruleSetId, vertical: true)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(RuleSets.find(ruleSetId).hands.enumerated()), id: \.offset) { i, contract in
                        HStack(alignment: .firstTextBaseline, spacing: Theme.M.s) {
                            Text("\(i + 1).").font(Theme.bodyStrong).foregroundStyle(Theme.primary)
                                .fixedSize().frame(minWidth: pt(44), alignment: .trailing)
                            Text(L10n.contractPhrase(contract)).font(Theme.body).foregroundStyle(Theme.ink)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, Theme.M.s)
                        .accessibilityElement(children: .combine)
                        if i < RuleSets.find(ruleSetId).hands.count - 1 {
                            Rectangle().fill(Theme.line).frame(height: 1)
                        }
                    }
                }
            }
        }
    }

    private var arrow: some View {
        Image(systemName: "arrow.right").font(.system(size: pt(20), weight: .bold)).foregroundStyle(Theme.inkSoft)
            .accessibilityHidden(true)
    }

    private func stepChip(_ number: String, _ title: String) -> some View {
        VStack(spacing: 2) {
            Text(number).font(Theme.headline).foregroundStyle(Theme.onPrimary)
            Text(title).font(Theme.label).foregroundStyle(Theme.onPrimary)
                .multilineTextAlignment(.center).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: pt(72))
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.primary))
        .accessibilityElement(children: .combine)
    }

    private func scoreSample(_ c: Card, _ points: String) -> some View {
        VStack(spacing: Theme.M.xs) {
            CardView(c, width: pt(64))
            Text(points).font(Theme.number).foregroundStyle(Theme.ink)
        }
    }
}

/// One rule as a white card: title, optional card picture, plain sentence(s), optional extra content.
private struct RuleTopic<Extra: View>: View {
    let title: String
    let text: String?
    let cards: [Card]
    let extra: Extra

    init(title: String, text: String?, cards: [Card] = [], @ViewBuilder extra: () -> Extra) {
        self.title = title; self.text = text; self.cards = cards; self.extra = extra()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.M.m) {
            Text(title).font(Theme.headline).foregroundStyle(Theme.ink)
                .accessibilityAddTraits(.isHeader)
            if !cards.isEmpty {
                HStack(spacing: Theme.M.s) {
                    ForEach(cards) { CardView($0, width: pt(72)) }
                    Spacer(minLength: 0)
                }
            }
            if let text {
                Text(text).font(Theme.body).foregroundStyle(Theme.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
            extra
        }
        .padding(Theme.M.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelBackground()
    }
}

extension RuleTopic where Extra == EmptyView {
    init(title: String, text: String?, cards: [Card] = []) {
        self.init(title: title, text: text, cards: cards, extra: { EmptyView() })
    }
}
