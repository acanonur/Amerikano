import SwiftUI
import AmerikanoCore

/// New game against the computer: three short questions, all already answered (the way she answered them last time).
/// Everything else is folded away.
struct NewGameView: View {
    @EnvironmentObject var auth: AuthService
    @EnvironmentObject var settings: AppSettings
    let onBack: () -> Void
    let onStart: (GameSession) -> Void

    @State private var playerCount = 4
    @State private var level: BotLevel = .normal
    @State private var config = RuleConfig()
    @State private var seeded = false
    @State private var showTutorial = false

    var body: some View {
        ShellScreen(title: L("newgame.title"), onBack: onBack) {
            ShellSection(title: L("newgame.players")) {
                ChoiceRow(options: [3, 4, 5].map { (value: $0, title: L("newgame.playerCount", $0)) },
                          selection: $playerCount)
            }
            ShellSection(title: L("newgame.level")) {
                ChoiceRow(options: [(value: BotLevel.easy, title: L("newgame.levelEasy")),
                                    (value: BotLevel.normal, title: L("newgame.levelNormal")),
                                    (value: BotLevel.hard, title: L("newgame.levelHard"))],
                          selection: $level)
                Text(levelHint).font(Theme.label).foregroundStyle(Theme.inkSoft)
            }
            ShellSection(title: L("newgame.length")) { GameLengthRow(config: $config) }
            RuleOptionsSection(config: $config)
        } footer: {
            Button { begin() } label: { Text(L("newgame.start")) }
                .buttonStyle(PrimaryButtonStyle())
        }
        .onAppear {
            guard !seeded else { return }
            seeded = true
            level = settings.lastBotLevel ?? (settings.hasSeenTutorial ? .normal : .easy)
            playerCount = (3...5).contains(settings.lastPlayerCount) ? settings.lastPlayerCount : 4
            config.handsToPlay = settings.gameLength > 0 ? settings.gameLength : nil
        }
        .fullScreenCover(isPresented: $showTutorial) {
            TutorialView { outcome in
                showTutorial = false
                // She asked for a game: skipping the practice hand, or finishing it and saying so, starts it.
                if outcome != .closed { launch() }
            }
            .environmentObject(settings)
        }
    }

    private var levelHint: String {
        switch level {
        case .easy: return L("newgame.levelEasyHint")
        case .normal: return L("newgame.levelNormalHint")
        case .hard: return L("newgame.levelHardHint")
        }
    }

    private func begin() {
        if settings.hasSeenTutorial { launch() } else { showTutorial = true }
    }

    private func launch() {
        settings.lastPlayerCount = playerCount
        settings.lastBotLevel = level
        settings.gameLength = config.handsToPlay ?? 0
        let names = ["Ayşe", "Mehmet", "Zeynep", "Kemal", "Elif"].shuffled()
        var players = [PlayerState(id: 0, name: auth.user?.name ?? L("common.you"), uid: auth.user?.uid, isBot: false)]
        for i in 1..<playerCount {
            players.append(PlayerState(id: i, name: names[i - 1], isBot: true, botLevel: level))
        }
        GameStore.shared.clear()
        onStart(HostSession(state: GameState(players: players, config: config), mySeat: 0))
    }
}

/// "Kaç el oynansın?": a short game by default. One more hand can always be added at the end.
struct GameLengthRow: View {
    @Binding var config: RuleConfig

    var body: some View {
        let all = RuleSets.find(config.ruleSetId).hands.count
        ChoiceRow(options: [(value: 4, title: L("newgame.lengthShort", 4)),
                            (value: 8, title: L("newgame.lengthMedium", 8)),
                            (value: 0, title: L("newgame.lengthLong", all))],
                  selection: Binding(get: { config.handsToPlay ?? 0 }, set: { config.handsToPlay = $0 == 0 ? nil : $0 }))
    }
}

/// "Gelişmiş ayarlar": folded away. Also used by the table for friends. What she unfolds rolls into sight, otherwise
/// nothing seems to happen.
struct RuleOptionsSection: View {
    @Environment(\.rollToTop) private var rollToTop
    @Binding var config: RuleConfig
    @State private var expanded = false

    var body: some View {
        VStack(spacing: Theme.M.m) {
            Button {
                withAnimation(Theme.anim(0.2)) { expanded.toggle() }
                if expanded { DispatchQueue.main.async { rollToTop("ruleOptions") } }
            } label: {
                HStack(spacing: Theme.M.s) {
                    Text(L("newgame.advanced"))
                    Image(systemName: expanded ? "chevron.up" : "chevron.down").font(.system(size: pt(18), weight: .bold))
                }
            }
            .buttonStyle(QuietButtonStyle())
            .accessibilityAddTraits(.isButton)

            if expanded {
                VStack(alignment: .leading, spacing: Theme.M.l) {
                    VStack(alignment: .leading, spacing: Theme.M.s) {
                        Text(L("newgame.handList")).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
                        ChoiceRow(options: RuleSets.all.map { (value: $0.id, title: L10n.ruleSetName($0.id)) },
                                  selection: $config.ruleSetId, vertical: true)
                    }
                    VStack(alignment: .leading, spacing: Theme.M.s) {
                        Text(L("newgame.handOrder")).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
                        ChoiceRow(options: [(value: HandOrder.sequential, title: L("newgame.orderSequential")),
                                            (value: HandOrder.random, title: L("newgame.orderRandom"))],
                                  selection: $config.handOrder)
                    }
                    BigStepper(title: L("newgame.claimLimit"),
                               valueText: "\(config.outOfTurnPickLimit)",
                               canDecrease: config.outOfTurnPickLimit > 0,
                               canIncrease: config.outOfTurnPickLimit < 5,
                               decrease: { config.outOfTurnPickLimit -= 1 },
                               increase: { config.outOfTurnPickLimit += 1 })
                    YesNoRow(title: L("newgame.claimExtra"), isOn: $config.outOfTurnPickExtraCard)
                    YesNoRow(title: L("newgame.newGroups"), isOn: $config.newGroupsAfterOpening)
                    BigStepper(title: L("newgame.notOpenedPenalty"),
                               valueText: L("common.points", config.notOpenedPenalty),
                               canDecrease: config.notOpenedPenalty > 0,
                               canIncrease: config.notOpenedPenalty < 200,
                               decrease: { config.notOpenedPenalty -= 50 },
                               increase: { config.notOpenedPenalty += 50 })
                }
                .padding(Theme.M.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .panelBackground()
            }
        }
        .id("ruleOptions")
    }
}
