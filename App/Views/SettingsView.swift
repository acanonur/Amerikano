import SwiftUI
import AmerikanoCore

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    let onBack: () -> Void
    /// Called after the tutorial's last screen when she chose "Gerçek oyuna başla".
    let onNewGame: () -> Void

    @State private var showTutorial = false
    @State private var showRules = false

    private let sampleCards: [Card] = [
        Card(id: 1001, suit: .spades, rank: 1),
        Card(id: 1002, suit: .hearts, rank: 13),
        Card(id: 1003, suit: .clubs, rank: 7),
        Card(id: 1004, suit: .diamonds, rank: 10),
    ]

    var body: some View {
        ShellScreen(title: L("settings.title"), onBack: onBack) {
            ShellSection(title: L("settings.cardSize")) {
                ChoiceRow(options: CardScale.allCases.map { (value: $0, title: L($0.titleKey)) },
                          selection: $settings.cardScale)
                HStack(spacing: Theme.M.m) {
                    CardView(sampleCards[1], width: settings.cardScale.handWidth)
                    CardView(Card(id: 1005, suit: .spades, rank: 12), width: settings.cardScale.handWidth)
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityHidden(true)
            }

            ShellSection(title: L("settings.fourColor")) {
                ChoiceRow(options: [(value: true, title: L("common.yes")), (value: false, title: L("common.no"))],
                          selection: $settings.fourColorDeck)
                HStack(spacing: Theme.M.s) {
                    ForEach(sampleCards) { c in CardView(c, width: 64, fourColor: settings.fourColorDeck) }
                    Spacer(minLength: 0)
                }
                .accessibilityHidden(true)
                Text(L("settings.fourColorDetail")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }

            ShellSection(title: L("settings.speed")) {
                ChoiceRow(options: [(value: GameSpeed.slow, title: L("settings.speedSlow")),
                                    (value: GameSpeed.normal, title: L("settings.speedNormal")),
                                    (value: GameSpeed.fast, title: L("settings.speedFast"))],
                          selection: $settings.gameSpeed)
                if settings.gameSpeed == .slow {
                    Text(L("settings.speedSlowDetail")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                }
            }

            ShellSection(title: L("settings.language")) {
                ChoiceRow(options: [(value: AppLanguage.system, title: L("settings.languageSystem")),
                                    (value: AppLanguage.tr, title: "Türkçe"),
                                    (value: AppLanguage.en, title: "English")],
                          selection: $settings.language)
            }

            ShellSection(title: L("settings.sound")) {
                ChoiceRow(options: [(value: true, title: L("common.yes")), (value: false, title: L("common.no"))],
                          selection: $settings.soundOn)
            }

            ShellSection(title: L("settings.haptics")) {
                ChoiceRow(options: [(value: true, title: L("common.yes")), (value: false, title: L("common.no"))],
                          selection: $settings.hapticsOn)
            }

            VStack(spacing: Theme.M.m) {
                Button { showTutorial = true } label: { Text(L("settings.tutorialAgain")) }
                    .buttonStyle(SecondaryButtonStyle())
                Button { showRules = true } label: { Text(L("settings.rules")) }
                    .buttonStyle(SecondaryButtonStyle())
            }

            VStack(spacing: Theme.M.xs) {
                Text(L("home.fairness")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                Text(L("settings.version", version)).font(Theme.body).foregroundStyle(Theme.inkSoft)
            }
            .frame(maxWidth: .infinity)
        }
        .fullScreenCover(isPresented: $showTutorial) {
            TutorialView { outcome in
                showTutorial = false
                if outcome == .startReal { onNewGame() }
            }
            .environmentObject(settings)
        }
        .fullScreenCover(isPresented: $showRules) {
            RulesView(onBack: { showRules = false })
                .environmentObject(settings)
        }
    }

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
    }
}
