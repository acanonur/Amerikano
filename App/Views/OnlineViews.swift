import SwiftUI
import AmerikanoCore

struct OnlineMenuView: View {
    @EnvironmentObject var auth: AuthService
    @EnvironmentObject var settings: AppSettings
    let onBack: () -> Void
    let onStart: (GameSession) -> Void

    enum Mode { case create, join }

    @State private var lobby: LobbyModel?
    @State private var mode: Mode?
    @State private var code = ""
    @State private var maxPlayers = 4
    @State private var isPublic = false
    @State private var config = RuleConfig()
    @State private var busy = false
    @State private var error: String?

    private let service = RoomService()

    var body: some View {
        NavigationStack {
            Group {
                if auth.user?.isGuest ?? true { guestNotice } else { form }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: Binding(get: { lobby != nil }, set: { if !$0 { lobby = nil } })) {
                if let lobby { LobbyView(model: lobby, onStart: onStart) }
            }
            .alert(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button(L("common.ok"), role: .cancel) {}
            }
        }
    }

    private var guestNotice: some View {
        ShellScreen(title: L("online.title"), onBack: onBack) {
            VStack(spacing: Theme.M.l) {
                Text(L("online.needLogin"))
                    .font(Theme.body).foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button { auth.signOut(); onBack() } label: { Text(L("home.signOut")) }
                    .buttonStyle(PrimaryButtonStyle())
            }
            .padding(Theme.M.l)
            .frame(maxWidth: .infinity)
            .panelBackground()
        }
    }

    private var form: some View {
        ShellScreen(title: L("online.title"), onBack: onBack) {
            VStack(spacing: Theme.M.m) {
                Button { run { try await quick() } } label: { Text(L("online.quick")) }
                    .buttonStyle(PrimaryButtonStyle())
                Button { withAnimation(Theme.anim(0.2)) { mode = (mode == .create ? nil : .create) } } label: {
                    Text(L("online.createRoom"))
                }
                .buttonStyle(SecondaryButtonStyle())
                Button { withAnimation(Theme.anim(0.2)) { mode = (mode == .join ? nil : .join) } } label: {
                    Text(L("online.joinRoom"))
                }
                .buttonStyle(SecondaryButtonStyle())
            }

            if mode == .join {
                ShellSection(title: L("online.code")) {
                    TextField(L("online.code"), text: $code)
                        .font(Theme.display(30))
                        .foregroundStyle(Theme.ink)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                        .padding(.horizontal, Theme.M.l)
                        .frame(minHeight: Theme.M.buttonPrimary)
                        .background(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous).fill(Theme.surface))
                        .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous)
                            .strokeBorder(Theme.ink, lineWidth: 2))
                    // Never a faded, dead button: it appears once the code is long enough to try.
                    if code.count >= 5 {
                        Button { run { try await join() } } label: { Text(L("online.joinRoom")) }
                            .buttonStyle(PrimaryButtonStyle())
                    }
                }
            }

            if mode == .create {
                ShellSection(title: L("newgame.players")) {
                    ChoiceRow(options: [3, 4, 5].map { (value: $0, title: L("newgame.playerCount", $0)) },
                              selection: $maxPlayers)
                    YesNoRow(title: L("online.publicRoom"), isOn: $isPublic)
                }
                RuleOptionsSection(config: $config)
                Button { run { try await create() } } label: { Text(L("online.createRoom")) }
                    .buttonStyle(PrimaryButtonStyle())
            }

            if busy {
                HStack(spacing: Theme.M.s) {
                    ProgressView()
                    Text(L("common.loading")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                }
                .frame(maxWidth: .infinity)
            }
        }
    }

    private func run(_ work: @escaping () async throws -> Void) {
        busy = true
        Task {
            defer { busy = false }
            do { try await work() } catch { self.error = error.localizedDescription }
        }
    }

    private func quick() async throws {
        guard let u = auth.user else { return }
        let room = try await service.quickMatch(user: u, config: config)
        lobby = LobbyModel(room: room, user: u)
    }
    private func join() async throws {
        guard let u = auth.user else { return }
        let room = try await service.joinRoom(code: code, user: u)
        lobby = LobbyModel(room: room, user: u)
    }
    private func create() async throws {
        guard let u = auth.user else { return }
        let room = try await service.createRoom(host: u, config: config, maxPlayers: maxPlayers, isPublic: isPublic)
        lobby = LobbyModel(room: room, user: u)
    }
}

@MainActor
final class LobbyModel: ObservableObject, Identifiable, Hashable {
    nonisolated let id = UUID()
    nonisolated static func == (l: LobbyModel, r: LobbyModel) -> Bool { l.id == r.id }
    nonisolated func hash(into h: inout Hasher) { h.combine(id) }

    @Published var room: Room
    @Published var started: GameSession?
    @Published var closed = false
    let service = RoomService()
    let user: AppUser
    var isHost: Bool { room.hostUid == user.uid }

    init(room: Room, user: AppUser) {
        self.room = room
        self.user = user
        service.listenRoom(code: room.code) { [weak self] r in
            Task { @MainActor in self?.handle(r) }
        }
    }

    private func handle(_ r: Room?) {
        guard let r else { if started == nil { closed = true }; return }
        room = r
        if r.status == "playing", !isHost, started == nil {
            started = ClientSession(service: service, code: r.code, uid: user.uid)
        }
    }

    func addBot() {
        guard isHost, room.seats.count < room.maxPlayers else { return }
        let used = Set(room.seats.map { $0.name })
        let name = ["Ayşe", "Mehmet", "Zeynep", "Kemal", "Elif", "Burak"].first { !used.contains($0) } ?? L("common.computer")
        room.seats.append(Seat(uid: nil, name: name, isBot: true, botLevel: .normal))
        push()
    }

    func fillWithBots() { while room.seats.count < room.maxPlayers { addBot() } }

    func remove(_ seat: Seat) {
        guard isHost, seat.uid != user.uid else { return }
        room.seats.removeAll { $0.id == seat.id }
        push()
    }

    func setMax(_ n: Int) {
        guard isHost else { return }
        room.maxPlayers = n
        while room.seats.count > n, let i = room.seats.lastIndex(where: { $0.isBot }) { room.seats.remove(at: i) }
        push()
    }

    private func push() { let r = room; Task { await service.updateSeats(r) } }

    /// "Bu oyuncuyu bildir": only another human can be reported.
    func report(_ seat: Seat) {
        guard let reported = seat.uid, reported != user.uid else { return }
        let code = room.code, me = user.uid, name = seat.name
        let svc = service
        Task { await svc.report(code: code, reporterUid: me, reportedUid: reported, reportedName: name) }
    }

    func start() {
        guard isHost, room.seats.count >= 3 else { return }
        let players = room.seats.enumerated().map { i, s in
            PlayerState(id: i, name: s.name, uid: s.uid, isBot: s.isBot, botLevel: s.botLevel)
        }
        let mySeat = room.seats.firstIndex { $0.uid == user.uid } ?? 0
        let state = GameState(players: players, config: room.config)
        let code = room.code
        Task {
            await service.setStatus(code: code, "playing")
        }
        started = HostSession(state: state, mySeat: mySeat, service: service, code: code, hostUid: user.uid)
    }

    func leave() {
        let code = room.code, uid = user.uid, host = isHost
        let svc = service
        if started == nil { svc.stopListening(); Task { await svc.leaveRoom(code: code, uid: uid, isHost: host) } }
    }
}

struct LobbyView: View {
    @ObservedObject var model: LobbyModel
    @EnvironmentObject var settings: AppSettings
    let onStart: (GameSession) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var reportTarget: Seat?
    @State private var showReportDialog = false
    @State private var reportSent = false

    var body: some View {
        ShellScreen(title: L("online.lobby"), onBack: { dismiss() }) {
            ShellSection(title: L("online.code")) {
                Text(model.room.code)
                    .font(Theme.display(40).monospaced())
                    .foregroundStyle(Theme.ink)
                    .frame(maxWidth: .infinity)
                    .accessibilityLabel(L("online.code") + " " + model.room.code.map { String($0) }.joined(separator: " "))
                ShareLink(item: L("online.shareText", model.room.code)) { Text(L("online.share")) }
                    .buttonStyle(SecondaryButtonStyle())
                Text(L10n.ruleSetName(model.room.config.ruleSetId))
                    .font(Theme.body).foregroundStyle(Theme.inkSoft)
            }

            ShellSection(title: L("online.players", model.room.seats.count, model.room.maxPlayers)) {
                VStack(spacing: Theme.M.s) {
                    ForEach(model.room.seats) { seat in
                        HStack(spacing: Theme.M.s) {
                            HStack(spacing: Theme.M.s) {
                                Text(seat.name).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
                                if seat.isBot {
                                    Text(L("common.computer")).font(Theme.label).foregroundStyle(Theme.inkSoft)
                                }
                                if seat.uid == model.room.hostUid {
                                    Text(L("online.host")).font(Theme.label).foregroundStyle(Theme.primary)
                                }
                                Spacer(minLength: 0)
                            }
                            .accessibilityElement(children: .combine)

                            // Other people's names are visible to strangers, so every other human can be reported
                            // (App Store guideline 1.2). The report goes to the app owner, see RoomService.report.
                            if !seat.isBot, let uid = seat.uid, uid != model.user.uid {
                                Menu {
                                    Button(L("report.action"), role: .destructive) {
                                        reportTarget = seat
                                        showReportDialog = true
                                    }
                                } label: {
                                    Image(systemName: "ellipsis")
                                        .font(.system(size: 22, weight: .bold))
                                        .foregroundStyle(Theme.ink)
                                        .frame(width: Theme.M.minTap, height: Theme.M.minTap)
                                }
                                .accessibilityLabel(L("report.menuLabel", seat.name))
                            }
                        }
                        .padding(.horizontal, Theme.M.m)
                        .frame(maxWidth: .infinity, minHeight: Theme.M.buttonSecondary, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.canvas))
                    }
                }
            }

            if model.isHost {
                ShellSection(title: L("newgame.players")) {
                    ChoiceRow(options: [3, 4, 5].map { (value: $0, title: L("newgame.playerCount", $0)) },
                              selection: Binding(get: { model.room.maxPlayers }, set: model.setMax))
                }
                let full = model.room.seats.count >= model.room.maxPlayers
                let enough = model.room.seats.count >= 3
                // Buttons that cannot be used are not shown faded; they are replaced by the line that
                // explains why (DESIGN.md §3.4).
                VStack(spacing: Theme.M.m) {
                    if !full {
                        Button { model.addBot() } label: { Text(L("online.addBot")) }
                            .buttonStyle(SecondaryButtonStyle())
                        Button { model.fillWithBots() } label: { Text(L("online.fillBots")) }
                            .buttonStyle(SecondaryButtonStyle())
                    }
                    if enough {
                        Button { model.start() } label: { Text(L("online.start")) }
                            .buttonStyle(PrimaryButtonStyle())
                    } else {
                        Text(L("online.minPlayers")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                    }
                }
            } else {
                HStack(spacing: Theme.M.m) {
                    ProgressView()
                    Text(L("online.waitHost")).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
                }
                .padding(Theme.M.l)
                .frame(maxWidth: .infinity, alignment: .leading)
                .panelBackground()
            }

            Button { dismiss() } label: { Text(L("online.leave")) }
                .buttonStyle(DestructiveTextButtonStyle())
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: model.started?.id) { _ in if let g = model.started { onStart(g) } }
        .onChange(of: model.closed) { c in if c { dismiss() } }
        .onDisappear { model.leave() }
        .confirmationDialog(L("report.title"), isPresented: $showReportDialog, titleVisibility: .visible,
                            presenting: reportTarget) { seat in
            Button(L("report.confirm"), role: .destructive) {
                model.report(seat)
                reportSent = true
            }
            Button(L("common.cancel"), role: .cancel) {}
        } message: { seat in
            Text(L("report.body", seat.name))
        }
        .alert(L("report.thanksTitle"), isPresented: $reportSent) {
            Button(L("common.ok"), role: .cancel) {}
        } message: {
            Text(L("report.thanksBody"))
        }
    }
}

/// "Biraz daha zaman ver": shown by the online game table when a human turn is running out of time.
/// The table decides when to show it and what `onMore` does (adds 60 s, at most twice).
struct MoreTimeButton: View {
    let secondsLeft: Int
    let onMore: () -> Void

    var body: some View {
        VStack(spacing: Theme.M.s) {
            Text(L("online.timeLeft", secondsLeft))
                .font(Theme.number)
                .foregroundStyle(Theme.ink)
            Button(action: onMore) { Text(L("online.moreTime")) }
                .buttonStyle(ReadyButtonStyle())
        }
    }
}
