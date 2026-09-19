import SwiftUI
import AmerikanoCore

struct OnlineMenuView: View {
    @EnvironmentObject var auth: AuthService
    @Environment(\.dismiss) private var dismiss
    let onStart: (GameSession) -> Void

    @State private var lobby: LobbyModel?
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
            .navigationTitle("Online").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } } }
            .navigationDestination(isPresented: Binding(get: { lobby != nil }, set: { if !$0 { lobby = nil } })) {
                if let lobby { LobbyView(model: lobby, onStart: onStart) }
            }
            .alert("Hata", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } })) {
                Button("Tamam", role: .cancel) {}
            } message: { Text(error ?? "") }
        }
    }

    private var guestNotice: some View {
        VStack(spacing: 12) {
            Image(systemName: "person.crop.circle.badge.exclamationmark").font(.system(size: 48))
            Text("Online oynamak için Apple veya Google ile giriş yapmalısın.").multilineTextAlignment(.center)
            Button("Çıkış yap ve giriş ekranına dön") { auth.signOut(); dismiss() }
        }.padding()
    }

    private var form: some View {
        Form {
            Section("Hızlı eşleş") {
                Button { run { try await quick() } } label: { Label("Rastgele oda bul", systemImage: "bolt.fill") }
            }
            Section("Koda katıl") {
                TextField("Oda kodu", text: $code).textInputAutocapitalization(.characters).autocorrectionDisabled()
                Button("Katıl") { run { try await join() } }.disabled(code.count < 5)
            }
            Section("Yeni oda") {
                Stepper("Oyuncu sayısı: \(maxPlayers)", value: $maxPlayers, in: 3...5)
                Toggle("Herkese açık", isOn: $isPublic)
                Picker("El listesi", selection: $config.ruleSetId) { ForEach(RuleSets.all) { Text($0.name).tag($0.id) } }
                Button("Oda kur") { run { try await create() } }
            }
            if busy { ProgressView() }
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
        let name = ["Ayşe", "Mehmet", "Zeynep", "Kemal", "Elif", "Burak"].first { !used.contains($0) } ?? "Bot"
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
    let onStart: (GameSession) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        List {
            Section {
                HStack {
                    Text("Oda kodu").foregroundStyle(.secondary)
                    Spacer()
                    Text(model.room.code).font(.title2.monospaced().bold())
                    ShareLink(item: "Amerikano odama katıl! Kod: \(model.room.code)") { Image(systemName: "square.and.arrow.up") }
                }
                Text(RuleSets.find(model.room.config.ruleSetId).name).font(.footnote).foregroundStyle(.secondary)
            }
            Section("Oyuncular (\(model.room.seats.count)/\(model.room.maxPlayers))") {
                ForEach(model.room.seats) { seat in
                    HStack {
                        Text(seat.isBot ? "🤖 \(seat.name)" : seat.name)
                        if seat.uid == model.room.hostUid { Text("ev sahibi").font(.caption).foregroundStyle(.secondary) }
                        Spacer()
                        if model.isHost && seat.uid != model.user.uid {
                            Button(role: .destructive) { model.remove(seat) } label: { Image(systemName: "minus.circle") }.buttonStyle(.borderless)
                        }
                    }
                }
            }
            if model.isHost {
                Section {
                    Stepper("Oyuncu sayısı: \(model.room.maxPlayers)", value: Binding(get: { model.room.maxPlayers }, set: model.setMax), in: 3...5)
                    Button("Bot ekle") { model.addBot() }.disabled(model.room.seats.count >= model.room.maxPlayers)
                    Button("Eksikleri botlarla doldur") { model.fillWithBots() }.disabled(model.room.seats.count >= model.room.maxPlayers)
                    Button("Oyunu Başlat") { model.start() }.bold().disabled(model.room.seats.count < 3)
                } footer: { Text("En az 3 oyuncu gerekir; eksik yerleri botlar doldurabilir.") }
            } else {
                Section { HStack { ProgressView(); Text("Ev sahibinin oyunu başlatması bekleniyor…") } }
            }
        }
        .navigationTitle("Lobi").navigationBarTitleDisplayMode(.inline)
        .onChange(of: model.started?.id) { _ in if let g = model.started { onStart(g) } }
        .onChange(of: model.closed) { c in if c { dismiss() } }
        .onDisappear { model.leave() }
    }
}
