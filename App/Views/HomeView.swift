import SwiftUI
import AmerikanoCore

struct HomeView: View {
    @EnvironmentObject var auth: AuthService
    @EnvironmentObject var settings: AppSettings
    @ObservedObject private var store = GameStore.shared
    @ObservedObject private var table = TableMemory.phone
    @State private var game: GameSession?
    @State private var sheet: Sheet?
    @State private var renaming = false
    @State private var newName = ""
    @State private var confirmNewGame = false

    enum Sheet: Identifiable {
        case newGame, online, howTo, settings, deleteAccount
        /// Back to a table that is still waiting for players.
        case lobby(LobbyModel)
        var id: String { String(describing: self) }
    }

    var body: some View {
        ZStack {
            Theme.canvas.ignoresSafeArea()
            GeometryReader { geo in
                RollingPage {
                    VStack(spacing: Theme.M.l) {
                        profile
                        // Smaller on a small phone: then every button is in sight, also with "Continue".
                        header(cardW: pt(geo.size.height < pt(690) ? 50 : 70))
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
                    .frame(maxWidth: pt(560))
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .sheet(item: $sheet) { s in
            Group {
                switch s {
                case .newGame:
                    NewGameView(onBack: { sheet = nil }) { g in start(g) }
                case .online:
                    OnlineMenuView(onBack: { sheet = nil }) { g in start(g) }
                case .howTo:
                    HowToView(onBack: { sheet = nil }, onStartReal: closeAndPlay)
                case .settings:
                    SettingsView(onBack: { sheet = nil }, onNewGame: closeAndPlay)
                case .deleteAccount:
                    AccountDeletionView(onClose: { sheet = nil })
                case .lobby(let model):
                    LobbyView(model: model) { g in start(g) }
                }
            }
            .environmentObject(auth).environmentObject(settings)
            .asLargePage()
        }
        .fullScreenCover(item: $game) { g in GameView(session: g) { game = nil } }
        .onAppear { lookForTable() }
        .onNewValue(of: auth.user?.uid) { _ in table.stopLooking(); lookForTable() }
        .onNewValue(of: game?.id) { playing in if playing == nil { lookForTable() } else { table.stopLooking() } }
        .question(L("home.rename"), isPresented: $renaming) {
            NameField(name: $newName, asksAtOnce: true)
                .onSubmit { auth.rename(newName); renaming = false }
            Button(L("common.ok")) { auth.rename(newName); renaming = false }.buttonStyle(PrimaryButtonStyle())
            Button(L("common.cancel")) { renaming = false }.buttonStyle(QuietButtonStyle())
        }
        .question(L("home.discardSaveTitle"), L("home.discardSaveBody"), isPresented: $confirmNewGame) {
            Button(L("home.newGame")) { confirmNewGame = false; sheet = .newGame }.buttonStyle(PrimaryButtonStyle(tint: Theme.danger))
            Button(L("common.cancel")) { confirmNewGame = false }.buttonStyle(QuietButtonStyle())
        }
    }

    // MARK: Pieces

    private var profile: some View {
        HStack(spacing: Theme.M.m) {
            Text(auth.user?.initial ?? "?")
                .font(Theme.headline)
                .foregroundStyle(Theme.onAccent)
                .frame(width: pt(56), height: pt(56))
                .background(Circle().fill(Theme.accent))
                .accessibilityHidden(true)
            Text(auth.user?.name ?? "")
                .font(Theme.bodyStrong)
                .foregroundStyle(Theme.ink)
                .lineLimit(1).minimumScaleFactor(0.6)
            Spacer(minLength: Theme.M.s)
            // A guest has only a name, so there is nothing to choose from (and nothing to sign out of).
            if auth.user?.isGuest ?? true {
                Button(action: rename) { profileIcon("pencil") }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L("home.rename"))
            } else {
                Menu {
                    Button(L("home.rename"), action: rename)
                    Button(L("home.signOut"), role: .destructive) { auth.signOut() }
                    Button(L("account.delete"), role: .destructive) { sheet = .deleteAccount }
                } label: { profileIcon("ellipsis") }
                .accessibilityLabel(L("settings.account"))
            }
        }
        .padding(Theme.M.m)
        .frame(minHeight: pt(72))
        .panelBackground()
    }

    private func rename() { newName = auth.user?.name ?? ""; renaming = true }

    private func profileIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: pt(24), weight: .bold))
            .foregroundStyle(Theme.ink)
            .frame(width: Theme.M.minTap, height: Theme.M.minTap)
            .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.canvasDeep))
            .contentShape(Rectangle())
    }

    /// A piece of the card table: a fan of cards on green cloth, and the name of the game.
    private func header(cardW: CGFloat) -> some View {
        VStack(spacing: Theme.M.xs) {
            CardFan(cardW: cardW).padding(.top, Theme.M.m)
            Text(L("app.name")).font(Theme.display(38)).foregroundStyle(Theme.onFelt)
            Text(L("app.tagline")).font(Theme.body).foregroundStyle(Theme.onFelt)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, Theme.M.l)
        .padding(.bottom, Theme.M.l)
        .frame(maxWidth: .infinity)
        .background(FeltBackground().clipShape(RoundedRectangle(cornerRadius: Theme.M.radiusTray, style: .continuous)))
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusTray, style: .continuous).fill(Theme.felt)
            .shadow(color: .black.opacity(0.18), radius: pt(8), y: pt(3)))
        .accessibilityElement(children: .combine)
    }

    private var saved: SavedSummary? { store.savedSummary }

    @ViewBuilder private var buttons: some View {
        VStack(spacing: Theme.M.m) {
            if let s = saved {
                let button = Button(action: resume) { twoLines(L("home.continue"), L("common.handDetail", s.handIndex + 1, L10n.contractPhrase(s.contract))) }
                if table.open == nil { button.buttonStyle(ReadyButtonStyle()) } else { button.buttonStyle(SecondaryButtonStyle()) }
            }

            VStack(spacing: Theme.M.xs) {
                if saved != nil || table.open != nil {
                    Button { newGame() } label: { Text(L("home.newGame")) }
                        .buttonStyle(SecondaryButtonStyle())
                } else {
                    Button { newGame() } label: { Text(L("home.newGame")) }
                        .buttonStyle(PrimaryButtonStyle())
                }
                Text(L("home.newGameDetail")).font(Theme.label).foregroundStyle(Theme.inkSoft)
            }

            // Still sitting at a table that the phone had closed the app at: the same button is the way back, so nothing moves.
            if let room = table.open {
                Button { goBack(to: room) } label: { twoLines(L("home.backToTable"), L("home.backToTableDetail")) }
                    .buttonStyle(ReadyButtonStyle())
            // Without the owner's online service (docs/RELEASE.md) the app simply does not offer it.
            } else if Backend.isConfigured {
                Button { sheet = .online } label: { Text(L("home.online")) }
                    .buttonStyle(SecondaryButtonStyle())
            }
            HStack(spacing: Theme.M.m) {
                Button { sheet = .howTo } label: { Text(L("home.howTo")) }
                    .buttonStyle(QuietButtonStyle(fills: true))
                Button { sheet = .settings } label: { Text(L("home.settings")) }
                    .buttonStyle(QuietButtonStyle(fills: true))
            }
            .fixedSize(horizontal: false, vertical: true)          // both as high as the higher one
        }
    }

    private func twoLines(_ title: String, _ detail: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
            Text(detail).font(Theme.label)
        }
        .padding(.vertical, Theme.M.xs)
    }

    // MARK: Actions

    /// Is this person still sitting at an online table? (Then the phone had closed the app.)
    private func lookForTable() {
        guard Backend.isConfigured, game == nil, let user = auth.user, !user.isGuest else { return }
        table.look(for: user.uid)
    }

    private func goBack(to room: Room) {
        guard let user = auth.user else { return }
        if room.status == "lobby" { sheet = .lobby(LobbyModel(room: room, user: user)) }
        else if let session = table.goBack(to: room, uid: user.uid) { game = session }
    }

    /// It replaces the saved game, so she is asked first.
    private func newGame() { if saved != nil { confirmNewGame = true } else { sheet = .newGame } }

    /// "Gerçek oyuna başla" at the end of a lesson that was opened from here.
    private func closeAndPlay() {
        sheet = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { newGame() }
    }

    private func resume() {
        if let g = GameStore.shared.resume() { game = g }
    }

    private func start(_ g: GameSession) {
        sheet = nil
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { game = g }
    }
}

/// Five cards held like a hand. Decoration only.
struct CardFan: View {
    let cardW: CGFloat
    private let cards = [Card(id: 80_001, suit: .spades, rank: 1), Card(id: 80_002, suit: .hearts, rank: 13), Card(id: 80_003, suit: nil, rank: 0),
                         Card(id: 80_004, suit: .diamonds, rank: 12), Card(id: 80_005, suit: .clubs, rank: 11)]

    var body: some View {
        ZStack(alignment: .top) {
            ForEach(Array(cards.enumerated()), id: \.offset) { i, c in
                let k = CGFloat(i) - 2
                CardView(c, width: cardW)
                    .rotationEffect(.degrees(Double(k) * 11), anchor: .bottom)
                    .offset(x: k * cardW * 0.42, y: abs(k) * cardW * 0.07)
            }
        }
        // The lower corners of the turned outer cards reach a third of a card below the one in the middle.
        .frame(height: CardView.height(forWidth: cardW) + cardW * 0.36, alignment: .top)
        .accessibilityHidden(true)
    }
}
