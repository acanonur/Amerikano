import SwiftUI
import AmerikanoCore

struct HomeView: View {
    @EnvironmentObject var auth: AuthService
    @EnvironmentObject var settings: AppSettings
    @ObservedObject private var store = GameStore.shared
    @State private var game: GameSession?
    @State private var sheet: Sheet?
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmNewGame = false

    enum Sheet: String, Identifiable {
        case newGame, online, howTo, settings, deleteAccount
        var id: String { rawValue }
    }

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            ScrollView {
                VStack(spacing: Theme.M.l) {
                    profile
                    header
                    buttons
                    Text(L("home.fairness"))
                        .font(Theme.body)
                        .foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, Theme.M.s)
                }
                .padding(.horizontal, Theme.M.gutter)
                .padding(.vertical, Theme.M.l)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .newGame:
                NewGameView(onBack: { sheet = nil }) { g in start(g) }
                    .environmentObject(auth).environmentObject(settings)
            case .online:
                OnlineMenuView(onBack: { sheet = nil }) { g in start(g) }
                    .environmentObject(auth).environmentObject(settings)
            case .howTo:
                HowToView(onBack: { sheet = nil }, onStartReal: {
                    sheet = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { openNewGame() }
                })
                .environmentObject(auth).environmentObject(settings)
            case .settings:
                SettingsView(onBack: { sheet = nil }, onNewGame: {
                    sheet = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { openNewGame() }
                })
                    .environmentObject(auth).environmentObject(settings)
            case .deleteAccount:
                AccountDeletionView(onClose: { sheet = nil })
                    .environmentObject(auth).environmentObject(settings)
            }
        }
        .fullScreenCover(item: $game) { g in GameView(session: g) { game = nil } }
        .alert(L("home.rename"), isPresented: $renaming) {
            TextField(L("login.namePlaceholder"), text: $newName)
            Button(L("common.ok")) { auth.rename(newName) }
            Button(L("common.cancel"), role: .cancel) {}
        }
        .alert(L("home.discardSaveTitle"), isPresented: $confirmNewGame) {
            Button(L("home.newGame"), role: .destructive) { sheet = .newGame }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { Text(L("home.discardSaveBody")) }
    }

    // MARK: Pieces

    private var profile: some View {
        HStack(spacing: Theme.M.m) {
            Text(auth.user?.initial ?? "?")
                .font(Theme.headline)
                .foregroundStyle(Theme.onAccent)
                .frame(width: 56, height: 56)
                .background(Circle().fill(Theme.accent))
                .accessibilityHidden(true)
            Text(auth.user?.name ?? "")
                .font(Theme.bodyStrong)
                .foregroundStyle(Theme.ink)
                .lineLimit(1)
            Spacer(minLength: Theme.M.s)
            Menu {
                Button(L("home.rename")) { newName = auth.user?.name ?? ""; renaming = true }
                Button(L("home.signOut"), role: .destructive) { auth.signOut() }
                if auth.user?.isGuest == false {
                    Button(L("account.delete"), role: .destructive) { sheet = .deleteAccount }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Theme.ink)
                    .frame(width: Theme.M.minTap, height: Theme.M.minTap)
                    .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.canvasDeep))
            }
            .accessibilityLabel(L("home.rename"))
        }
        .padding(Theme.M.m)
        .frame(minHeight: 72)
        .panelBackground()
    }

    private var header: some View {
        VStack(spacing: Theme.M.xs) {
            LogoView(size: 72)
            Text(L("app.name")).font(Theme.display(40)).foregroundStyle(Theme.primary)
            Text(L("app.tagline")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                .multilineTextAlignment(.center)
        }
        .accessibilityElement(children: .combine)
    }

    private var saved: SavedSummary? { store.savedSummary }

    @ViewBuilder private var buttons: some View {
        VStack(spacing: Theme.M.m) {
            if let s = saved {
                Button { resume() } label: {
                    VStack(spacing: 2) {
                        Text(L("home.continue"))
                        Text(L("home.continueDetail", s.handIndex + 1, L10n.contractPhrase(s.contract)))
                            .font(Theme.label)
                    }
                    .padding(.vertical, Theme.M.xs)
                }
                .buttonStyle(ReadyButtonStyle())
            }

            VStack(spacing: Theme.M.xs) {
                if saved != nil {
                    Button { confirmNewGame = true } label: { Text(L("home.newGame")) }
                        .buttonStyle(SecondaryButtonStyle())
                } else {
                    Button { openNewGame() } label: { Text(L("home.newGame")) }
                        .buttonStyle(PrimaryButtonStyle())
                }
                Text(L("home.newGameDetail")).font(Theme.label).foregroundStyle(Theme.inkSoft)
            }

            // Playing with friends needs the online backend; builds without it simply do not offer it.
            if Backend.isConfigured {
                Button { sheet = .online } label: { Text(L("home.online")) }
                    .buttonStyle(SecondaryButtonStyle())
            }
            Button { sheet = .howTo } label: { Text(L("home.howTo")) }
                .buttonStyle(SecondaryButtonStyle())
            Button { sheet = .settings } label: { Text(L("home.settings")) }
                .buttonStyle(QuietButtonStyle())
        }
    }

    // MARK: Actions

    private func openNewGame() { sheet = .newGame }

    private func resume() {
        if let g = GameStore.shared.resume() { game = g }
    }

    private func start(_ g: GameSession) {
        sheet = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { game = g }
    }
}
