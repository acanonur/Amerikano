import SwiftUI
import AmerikanoCore

struct SettingsView: View {
    @EnvironmentObject var settings: AppSettings
    @EnvironmentObject var auth: AuthService
    @Environment(\.openURL) private var openURL
    let onBack: () -> Void
    /// Called after the tutorial's last screen when she chose "Gerçek oyuna başla".
    let onNewGame: () -> Void

    @State private var showTutorial = false
    @State private var showRules = false
    @State private var showDeleteAccount = false
    @State private var blocked = Blocked.people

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
                    ForEach(sampleCards) { c in CardView(c, width: pt(64), fourColor: settings.fourColorDeck) }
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

            ShellSection(title: L("settings.askCards")) {
                ChoiceRow(options: [(value: false, title: L("settings.askUseful")), (value: true, title: L("settings.askAlways"))],
                          selection: $settings.askEveryCard)
                Text(L("settings.askDetail")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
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

            // People she has reported. Only there when there is somebody to unblock.
            if !blocked.isEmpty {
                ShellSection(title: L("settings.blocked")) {
                    Text(L("settings.blockedDetail")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    ForEach(blocked.sorted { ($0.value, $0.key) < ($1.value, $1.key) }, id: \.key) { uid, name in
                        HStack(spacing: Theme.M.m) {
                            Text(name).font(Theme.bodyStrong).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.6)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button(L("settings.unblock")) { Blocked.remove(uid); blocked = Blocked.people }
                                .buttonStyle(QuietButtonStyle())
                                .frame(width: Theme.buttonWidth(L("settings.unblock"), least: pt(176)))
                                .accessibilityLabel(L("settings.unblock") + ", " + name)
                        }
                    }
                }
            }

            // Only people with an online account have anything to delete (guests keep a name on this phone only).
            if let u = auth.user, !u.isGuest {
                ShellSection(title: L("settings.account")) {
                    Text(L("settings.signedInAs", u.name)).font(Theme.body).foregroundStyle(Theme.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    Button { showDeleteAccount = true } label: { Text(L("account.delete")) }
                        .buttonStyle(DestructiveTextButtonStyle())
                }
            }

            VStack(spacing: Theme.M.m) {
                Button { showTutorial = true } label: { Text(L("settings.tutorialAgain")) }
                    .buttonStyle(SecondaryButtonStyle())
                Button { showRules = true } label: { Text(L("settings.rules")) }
                    .buttonStyle(SecondaryButtonStyle())
                Button { openURL(AppLinks.terms) } label: { Text(L("settings.terms")) }
                    .buttonStyle(SecondaryButtonStyle())
                Button { openURL(AppLinks.privacyPolicy) } label: { Text(L("settings.privacy")) }
                    .buttonStyle(SecondaryButtonStyle())
                Button { openURL(AppLinks.support) } label: { Text(L("settings.support")) }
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
        .fullScreenCover(isPresented: $showDeleteAccount) {
            AccountDeletionView(onClose: { showDeleteAccount = false })
                .environmentObject(auth)
                .environmentObject(settings)
        }
    }

    private var version: String {
        (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
    }
}
