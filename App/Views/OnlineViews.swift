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
    @State private var config = LobbyPolicy.quickConfig
    @State private var busy = false
    @State private var error: String?
    @State private var page = Page()

    /// Is this page still there? (A view that has been closed cannot be asked.)
    private final class Page { var isOpen = true }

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
            .message(error ?? "", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } }))
        }
        .onAppear { page.isOpen = true }
        .onDisappear { page.isOpen = false }
    }

    /// A guest signs in right here. As soon as that has worked, the tables appear in the same place.
    private var guestNotice: some View {
        ShellScreen(title: L("online.title"), onBack: onBack) {
            VStack(spacing: Theme.M.m) {
                Text(L("online.needLogin"))
                    .font(Theme.body).foregroundStyle(Theme.ink)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, Theme.M.s)
                SignInButtons()
                TermsNote().padding(.top, Theme.M.s)
            }
            .padding(Theme.M.l)
            .frame(maxWidth: .infinity)
            .panelBackground()
        }
        .signInErrors(auth)
    }

    private var form: some View {
        ShellScreen(title: L("online.title"), onBack: onBack) {
            VStack(spacing: Theme.M.l) {
                // The main way in: sit down at a table with people you do not know. Nothing to set up.
                VStack(spacing: Theme.M.xs) {
                    Button { sitDown { try await service.quickMatch(user: $0) } } label: { Text(L("online.quick")) }
                        .buttonStyle(PrimaryButtonStyle())
                    Text(L("online.quickDetail")).font(Theme.label).foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                VStack(spacing: Theme.M.xs) {
                    Button { withAnimation(Theme.anim(0.2)) { mode = (mode == .create ? nil : .create) } } label: {
                        Text(L("online.createRoom"))
                    }
                    .buttonStyle(SecondaryButtonStyle())
                    Text(L("online.createDetail")).font(Theme.label).foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Button { withAnimation(Theme.anim(0.2)) { mode = (mode == .join ? nil : .join) } } label: {
                    Text(L("online.joinRoom"))
                }
                .buttonStyle(SecondaryButtonStyle())
            }

            if mode == .join {
                ShellSection(title: L("online.code")) {
                    AboveKeyboard(more: codeIsComplete) {
                        TextField(L("online.code"), text: $code, prompt: Text(L("online.code")).foregroundColor(Theme.inkSoft))
                            .font(Theme.display(30))
                            .foregroundStyle(Theme.ink)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .submitLabel(.join)
                            .onSubmit { joinWithCode() }
                            .onNewValue(of: code) { _ in tidyCode() }
                            .accessibilityLabel(L("online.code"))
                            .padding(.horizontal, Theme.M.l)
                            .frame(minHeight: Theme.M.buttonPrimary)
                            .background(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous).fill(Theme.surface))
                            .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusButton, style: .continuous)
                                .strokeBorder(Theme.ink, lineWidth: 2))
                        // Never a faded, dead button: it appears once the code is long enough to try.
                        if codeIsComplete {
                            Button(action: joinWithCode) { Text(L("online.joinRoom")) }.buttonStyle(PrimaryButtonStyle())
                        }
                    }
                }
            }

            if mode == .create {
                ShellSection(title: L("newgame.length")) { GameLengthRow(config: $config) }
                RuleOptionsSection(config: $config)
                // Four seats to begin with. The host decides in the lobby how many computers sit with the friends.
                Button {
                    sitDown { try await service.createRoom(host: $0, config: config, maxPlayers: LobbyPolicy.quickTableSize, isPublic: false) }
                } label: { Text(L("online.openTable")) }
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

    private var codeIsComplete: Bool { code.count >= 5 }

    /// Takes out what does not belong there (a space, the rest of a pasted invitation), and shows the finished code in capitals. In
    /// between the line is left alone: whoever types fast would lose a letter if it were written anew after each of them.
    private func tidyCode() {
        let clean = LobbyPolicy.tableCode(from: code)
        if clean.count != code.count || codeIsComplete { code = clean }
    }

    private func joinWithCode() {
        if codeIsComplete { sitDown { try await service.joinRoom(code: code, user: $0) } }
    }

    private func sitDown(_ find: @escaping (AppUser) async throws -> Room) {
        guard !busy, let user = auth.user else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let room = try await find(user)
                if page.isOpen { lobby = LobbyModel(room: room, user: user) }
                // Whoever closed the page in the meantime does not know about this seat, and the others would wait for nobody.
                else { await service.leaveRoom(code: room.code, uid: user.uid) }
            } catch { self.error = Backend.explain(error) }
        }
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
    /// The game is being set up (the host pressed start, or the waiting time of a random table ran out).
    @Published var starting = false
    /// Random tables: whole seconds until the computers fill the empty seats and the game starts.
    @Published var secondsLeft: Int?
    @Published var errorText: String?

    let service: RoomService
    let user: AppUser
    /// False only for the debug screenshots: no listeners, no timers, nothing talks to Firebase.
    private let live: Bool
    private var ticker: Task<Void, Never>?
    private var tickCount = 0
    /// The screen is closed. What still arrives is not for this person any more.
    private var left = false
    private var requeuing = false
    /// Random tables that were given up on (see `moveOn`): not worth trying again right away.
    private var givenUp = Set<String>()
    private var retryStartAfter = Date.distantPast
    private var startFailures = 0
    /// The host's last heartbeat and when it arrived here (by this phone's own clock).
    private var lastBeat: Date?
    private var lastBeatArrived = Date()
    private var lastTick = Date()

    var isHost: Bool { room.hostUid == user.uid }

    init(room: Room, user: AppUser, service: RoomService = RoomService(), live: Bool = true) {
        self.room = room
        self.user = user
        self.service = service
        self.live = live
        self.lastBeat = room.hostSeenAt
        guard live else { return }
        listen()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                self.tick()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
    }

    private func listen() {
        // She may switch to another app to send the code to somebody, and the phone may close this one meanwhile.
        TableMemory.phone.sitDown(at: room.code, uid: user.uid)
        service.listenRoom(code: room.code) { [weak self] r in
            Task { @MainActor in self?.handle(r) }
        }
    }

    private func handle(_ r: Room?) {
        guard started == nil, !left, r?.isFromBefore(user.uid) != true else { return }
        // A table that is closed, or that started without me in it (my seat was lost): there is nothing to wait for.
        guard let r, r.isOpen(with: user.uid) else { roomGone(); return }
        let somebodyJoined = r.humans.count > room.humans.count
        room = r
        if r.hostSeenAt != lastBeat {
            lastBeat = r.hostSeenAt
            lastBeatArrived = Date()
        }
        if r.status == "playing", !isHost {
            started = ClientSession(service: service, code: r.code, uid: user.uid)
            return
        }
        // Somebody she has blocked sat down at this random table: she waits at another one.
        if r.quick, r.status == "lobby", r.humans.contains(where: { $0.uid != user.uid && Blocked.has($0.uid) }) { return moveOn() }
        // Host of a random table: somebody sat down, so give them a moment before the computers fill the rest.
        if somebodyJoined, isHost, r.quick, let current = r.startsAt {
            let next = LobbyPolicy.startDate(afterJoinAt: Date(), current: current)
            if next > current {
                room.startsAt = next
                service.setStartsAt(code: r.code, next)
            }
        }
    }

    /// The table vanished from under us. At a random table that just means: look for another one.
    private func roomGone() {
        if room.quick { requeue() } else { giveUp() }
    }

    private func giveUp() {
        TableMemory.phone.forget()
        closed = true
    }

    /// Not a good random table to wait at: leaves it and looks for another one.
    private func moveOn() {
        guard !requeuing, started == nil, !starting else { return }
        let code = room.code, uid = user.uid, svc = service
        givenUp.insert(code)
        Task { await svc.leaveRoom(code: code, uid: uid) }
        requeue()
    }

    private func requeue() {
        guard !requeuing, started == nil else { return }
        requeuing = true
        service.stopListening()
        TableMemory.phone.forget()
        Task {
            defer { requeuing = false }
            do {
                let next = try await service.quickMatch(user: user, excluding: givenUp)
                guard !left else { return await service.leaveRoom(code: next.code, uid: user.uid) }
                room = next
                lastBeat = next.hostSeenAt
                lastBeatArrived = Date()
                listen()
            } catch {
                giveUp()
            }
        }
    }

    // MARK: Once a second

    private func tick() {
        // This phone was asleep itself: the host was not silent, nobody was listening.
        if Date().timeIntervalSince(lastTick) > 5 { lastBeatArrived = Date() }
        lastTick = Date()
        guard started == nil, !closed else { return }
        tickCount += 1
        if room.quick, let at = room.startsAt {
            secondsLeft = min(60, max(0, Int(at.timeIntervalSinceNow.rounded(.up))))
        } else {
            secondsLeft = nil
        }
        guard !requeuing else { return }
        if isHost {
            if tickCount % 10 == 0 { service.heartbeat(code: room.code) }
            guard room.quick else { return }
            if room.startsAt == nil {
                let at = LobbyPolicy.quickStartDate(opened: Date())
                room.startsAt = at
                service.setStartsAt(code: room.code, at)
            }
            if !starting, Date() >= retryStartAfter, let at = room.startsAt,
               LobbyPolicy.shouldStart(now: Date(), startsAt: at, humans: room.humans.count, tableSize: room.maxPlayers) {
                start(manual: false)
            }
        } else if room.quick, room.status == "lobby", Date().timeIntervalSince(lastBeatArrived) > ClientSession.hostSilenceLimit {
            // The person who opened this random table has gone quiet (app closed, no network): sit down somewhere else.
            moveOn()
        }
    }

    // MARK: Host controls

    /// Friends' table: how many computers sit with the people (the table ends up with 3 to 5 players).
    func setBots(_ n: Int) {
        guard isHost, !room.quick else { return }
        let seats = LobbyPolicy.tableSize(humans: room.humans.count, bots: n)
        room.maxPlayers = seats
        let code = room.code, svc = service
        Task { await svc.setMaxPlayers(code: code, seats) }
    }

    /// The name as this phone shows it (see `Blocked`).
    func name(_ seat: Seat) -> String {
        guard seat.uid != user.uid, Blocked.hides(seat.name, of: seat.uid) else { return seat.name }
        return Blocked.standIn(seat: room.seats.firstIndex(of: seat) ?? 0)
    }

    /// "Bildir ve engelle": only another human can be reported. At a random table she moves to another one at once.
    func report(_ seat: Seat) {
        guard let reported = seat.uid, reported != user.uid else { return }
        let code = room.code, me = user.uid, svc = service
        Blocked.add(reported, name: name(seat))
        Task { await svc.report(code: code, reporterUid: me, reportedUid: reported, reportedName: seat.name) }
        objectWillChange.send()          // the name disappears
        if room.quick { moveOn() }
    }

    /// Starts the game: the empty seats are filled with computers in one step (see `RoomService.beginPlaying`).
    /// `manual` = the host pressed the button; the automatic start of a random table retries quietly.
    func start(manual: Bool = true) {
        guard isHost, started == nil, !starting, !requeuing else { return }
        starting = true
        let svc = service, code = room.code, me = user
        Task {
            do {
                let table = try await svc.beginPlaying(code: code, hostUid: me.uid)
                guard !left else { return }
                let players = table.seats.enumerated().map { i, seat in
                    PlayerState(id: i, name: seat.name, uid: seat.uid, isBot: seat.isBot, botLevel: seat.botLevel)
                }
                let mySeat = table.seats.firstIndex { $0.uid == me.uid } ?? 0
                let state = GameState(players: players, config: table.config)
                ticker?.cancel()
                started = HostSession(state: state, mySeat: mySeat, service: svc, code: code, hostUid: me.uid, quick: table.quick)
            } catch {
                starting = false
                startFailures += 1
                retryStartAfter = Date().addingTimeInterval(5)
                // The automatic start of a random table retries quietly, but not for ever: after a few failures the
                // host is told (otherwise everybody would stare at "starting…" without knowing why).
                if manual || startFailures >= 3 { errorText = Backend.explain(error) }
            }
        }
    }

    func leave() {
        ticker?.cancel()
        guard live, started == nil, !left else { return }
        left = true
        TableMemory.phone.forget()
        let code = room.code, uid = user.uid, svc = service, begun = starting
        svc.stopListening()
        Task {
            // In the very moment in which the game starts: it would have no referee, so the others are told.
            if begun { await svc.setStatus(code: code, "abandoned") } else { await svc.leaveRoom(code: code, uid: uid) }
        }
    }
}

struct LobbyView: View {
    @ObservedObject var model: LobbyModel
    @EnvironmentObject var settings: AppSettings
    let onStart: (GameSession) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var reportTarget: Seat?
    @State private var confirmClose = false
    /// What this screen has to say.
    @State private var notice: Notice?

    private enum Notice: Equatable { case reported, failed(String) }

    private var room: Room { model.room }
    private var people: [Seat] { room.humans }
    private var emptySeats: Int { max(0, room.maxPlayers - people.count) }
    private var computers: Int { emptySeats }

    var body: some View {
        Group {
            if model.isHost {
                // The one big action stays pinned at the bottom: on a phone everything below the first screenful is hidden.
                ShellScreen(title: screenTitle, onBack: goBack) { lobbyContent } footer: { hostFooter }
            } else {
                ShellScreen(title: screenTitle, onBack: goBack) { lobbyContent }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        // Pulled down by accident while scrolling, the page would give up her seat. There are two buttons for that.
        .interactiveDismissDisabled()
        .onNewValue(of: model.started?.id) { _ in if let g = model.started { onStart(g) } }
        .onNewValue(of: model.closed) { c in if c { dismiss() } }
        .onAppear { KeepAwake.hold("lobby") }
        .onDisappear { KeepAwake.release("lobby"); model.leave() }
        .onNewValue(of: model.errorText) { text in
            if let text { notice = .failed(text); model.errorText = nil }
        }
        .question(L("report.title"), L("report.body", reportTarget.map { model.name($0) } ?? ""),
                  isPresented: Binding(get: { reportTarget != nil }, set: { if !$0 { reportTarget = nil } })) {
            Button(L("report.confirm")) {
                if let reportTarget { model.report(reportTarget) }
                reportTarget = nil
                notice = .reported
            }
            .buttonStyle(PrimaryButtonStyle(tint: Theme.danger))
            Button(L("common.cancel")) { reportTarget = nil }.buttonStyle(QuietButtonStyle())
        }
        .message(noticeTitle, notice == .reported ? L("report.thanksBody") : nil,
                 isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } }))
        .question(L("online.closeTitle"), L("online.closeBody"), isPresented: $confirmClose) {
            Button(L("online.closeStay")) { confirmClose = false }.buttonStyle(SecondaryButtonStyle())
            Button(L("online.close")) { dismiss() }.buttonStyle(PrimaryButtonStyle(tint: Theme.danger))
        }
    }

    /// Alone at a table for friends: without her it is gone, and nobody can come with the code she has just sent. So she is asked first.
    private func goBack() {
        if model.isHost, !room.quick, people.count == 1 { confirmClose = true } else { dismiss() }
    }

    private var noticeTitle: String {
        switch notice {
        case .reported: return L("report.thanksTitle")
        case .failed(let text): return text
        case nil: return ""
        }
    }

    /// "The game starts in 12 seconds" (random table).
    private var countdownText: String {
        if model.starting || model.secondsLeft == 0 { return L("online.startingNow") }
        if let seconds = model.secondsLeft { return L("online.startsIn", seconds) }
        return L("common.loading")
    }

    // MARK: Panels

    /// Random table: what is happening and when the game starts.
    private var searchPanel: some View {
        ShellSection(title: L("online.searching")) {
            HStack(spacing: Theme.M.m) {
                ProgressView()
                Text(countdownText)
                    .font(Theme.bodyStrong).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            Text(L("online.quickExplain")).font(Theme.body).foregroundStyle(Theme.inkSoft)
                .fixedSize(horizontal: false, vertical: true)
            Text(L10n.rulesLine(room.config)).font(Theme.label).foregroundStyle(Theme.inkSoft)
        }
    }

    /// Friends' table: the code to send and the rules.
    private var codePanel: some View {
        ShellSection(title: L("online.code")) {
            Text(room.code)
                .font(Theme.display(40).monospaced())
                .foregroundStyle(Theme.ink)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(L("online.code") + " " + room.code.map { String($0) }.joined(separator: " "))
            ShareLink(item: L("online.shareText", room.code)) { Text(L("online.share")) }
                .buttonStyle(SecondaryButtonStyle())
            Text(L10n.rulesLine(room.config))
                .font(Theme.body).foregroundStyle(Theme.inkSoft)
        }
    }

    private var screenTitle: String { room.quick ? L("online.quickLobby") : L("online.lobby") }

    /// Everything above the pinned button. What matters most comes first (the choice of computers before the list of
    /// players), because on a phone the lower part of a long screen is out of sight.
    @ViewBuilder
    private var lobbyContent: some View {
        if room.quick { searchPanel } else { codePanel }
        if !room.quick { computersPanel }
        ShellSection(title: L("online.players", people.count, room.maxPlayers)) {
            VStack(spacing: Theme.M.s) {
                ForEach(people) { seat in personRow(seat) }
                ForEach(0..<emptySeats, id: \.self) { _ in emptyRow }
            }
        }
        // The host of a random table has "Start Now" pinned here and "Back" above: a third button would only be half hidden.
        if !(room.quick && model.isHost) {
            Button(action: goBack) { Text(L("online.leave")) }
                .buttonStyle(DestructiveTextButtonStyle())
        }
    }

    /// Table of friends. The host chooses how many computers sit with the people; the others see what was chosen.
    @ViewBuilder
    private var computersPanel: some View {
        if model.isHost {
            ShellSection(title: L("online.computers")) {
                ChoiceRow(options: LobbyPolicy.botOptions(humans: people.count).map { (value: $0, title: String($0)) },
                          selection: Binding(get: { computers }, set: { model.setBots($0) }))
                Text(L("online.composition", people.count, computers))
                    .font(Theme.body).foregroundStyle(Theme.inkSoft)
            }
        } else {
            guestPanel
        }
    }

    /// The host's one big button. Never a faded, dead button (DESIGN.md §3.4): a table always has 3 to 5 seats, so the
    /// game can always start. At a random table nobody has to wait for the clock: start now and the computers sit down.
    @ViewBuilder
    private var hostFooter: some View {
        if model.starting {
            startingRow
        } else if room.quick {
            Button { model.start() } label: { Text(L("online.startNow")) }
                .buttonStyle(SecondaryButtonStyle())
        } else {
            Button { model.start() } label: { Text(L("online.start")) }
                .buttonStyle(PrimaryButtonStyle())
        }
    }

    @ViewBuilder
    private var guestPanel: some View {
        if !room.quick {
            VStack(alignment: .leading, spacing: Theme.M.s) {
                HStack(spacing: Theme.M.m) {
                    ProgressView()
                    Text(L("online.waitHost")).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
                }
                Text(L("online.composition", people.count, computers))
                    .font(Theme.body).foregroundStyle(Theme.inkSoft)
            }
            .padding(Theme.M.l)
            .frame(maxWidth: .infinity, alignment: .leading)
            .panelBackground()
        }
    }

    private var startingRow: some View {
        HStack(spacing: Theme.M.m) {
            ProgressView()
            Text(L("online.startingNow")).font(Theme.bodyStrong).foregroundStyle(Theme.ink)
        }
        .padding(Theme.M.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .panelBackground()
    }

    // MARK: Rows

    private func personRow(_ seat: Seat) -> some View {
        let name = Text(model.name(seat)).font(Theme.bodyStrong).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.6)
        let isMe = seat.uid == model.user.uid, isHost = seat.uid == room.hostUid && !room.quick
        let tags = HStack(spacing: Theme.M.s) {
            if isMe { Text(L("common.you")).font(Theme.label).foregroundStyle(Theme.inkSoft).lineLimit(1) }
            if isHost { Text(L("online.host")).font(Theme.label).foregroundStyle(Theme.primary).lineLimit(1) }
        }
        return HStack(spacing: Theme.M.s) {
            // Below a long name there is more room for the rest than beside it.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.M.s) { name; tags }
                VStack(alignment: .leading, spacing: 0) { name; tags }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel([model.name(seat), isMe ? L("common.you") : nil, isHost ? L("online.host") : nil].compactMap { $0 }.joined(separator: ", "))

            // Other people's names are visible to strangers, so every other human can be reported and blocked
            // (App Store guideline 1.2). The report goes to the app owner, see RoomService.report.
            if let uid = seat.uid, uid != model.user.uid {
                Button {
                    reportTarget = seat
                } label: {
                    Text(L("report.action")).font(Theme.label).foregroundStyle(Theme.ink)
                        .padding(.horizontal, Theme.M.m)
                        .frame(minHeight: pt(44))
                        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.canvasDeep))
                        .frame(minHeight: Theme.M.minTap)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("report.menuLabel", model.name(seat)))
            }
        }
        .padding(.horizontal, Theme.M.m).padding(.vertical, Theme.M.xs)
        .frame(maxWidth: .infinity, minHeight: Theme.M.buttonSecondary, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.canvas))
    }

    /// A seat nobody has taken. At a random table somebody may still come; at a table of friends a computer sits there.
    private var emptyRow: some View {
        HStack(spacing: Theme.M.s) {
            Text(room.quick ? L("online.waitingPlayer") : L("common.computer"))
                .font(Theme.body).foregroundStyle(Theme.inkSoft)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Theme.M.m)
        .frame(maxWidth: .infinity, minHeight: Theme.M.buttonSecondary, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous)
            .strokeBorder(Theme.line, style: StrokeStyle(lineWidth: 2, dash: [6, 5])))
        .accessibilityElement(children: .combine)
    }
}
