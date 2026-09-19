import SwiftUI
import AmerikanoCore

struct HomeView: View {
    @EnvironmentObject var auth: AuthService
    @State private var game: GameSession?
    @State private var sheet: Sheet?
    @State private var renaming = false
    @State private var newName = ""

    enum Sheet: String, Identifiable { case bots, online, rules; var id: String { rawValue } }

    var body: some View {
        ZStack {
            Theme.felt.ignoresSafeArea()
            VStack(spacing: 16) {
                profile
                Spacer()
                Text("Amerikano").font(.system(size: 40, weight: .heavy, design: .rounded)).foregroundStyle(Theme.gold)
                Button { sheet = .bots } label: { Label("Botlarla Oyna", systemImage: "cpu") }.buttonStyle(PrimaryButtonStyle())
                Button { sheet = .online } label: { Label("Online Oyna", systemImage: "globe") }
                    .buttonStyle(PrimaryButtonStyle(tint: .white.opacity(0.9)))
                Button { sheet = .rules } label: { Label("Kurallar ve Eller", systemImage: "book") }
                    .buttonStyle(PrimaryButtonStyle(tint: .white.opacity(0.25), text: .white))
                Spacer()
            }
            .padding(24)
        }
        .sheet(item: $sheet) { s in
            switch s {
            case .bots: BotSetupView { g in sheet = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { game = g } }
            case .online: OnlineMenuView { g in sheet = nil; DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { game = g } }
            case .rules: RulesView()
            }
        }
        .fullScreenCover(item: $game) { g in GameView(session: g) { game = nil } }
        .alert("Adını değiştir", isPresented: $renaming) {
            TextField("Ad", text: $newName)
            Button("Kaydet") { auth.rename(newName) }
            Button("Vazgeç", role: .cancel) {}
        }
    }

    private var profile: some View {
        HStack(spacing: 12) {
            Text(auth.user?.initial ?? "?").font(.title2.bold()).frame(width: 46, height: 46)
                .background(Theme.gold, in: Circle()).foregroundStyle(.black)
            VStack(alignment: .leading) {
                Text(auth.user?.name ?? "").font(.headline)
                Text(providerText).font(.caption).foregroundStyle(.white.opacity(0.7))
            }
            Spacer()
            Menu {
                Button("Adı değiştir") { newName = auth.user?.name ?? ""; renaming = true }
                Button("Çıkış yap", role: .destructive) { auth.signOut() }
            } label: { Image(systemName: "ellipsis.circle").font(.title2) }
        }
        .foregroundStyle(.white).padding(12).background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
    }

    private var providerText: String {
        switch auth.user?.provider {
        case .apple: return "Apple ile giriş yapıldı"
        case .google: return "Google ile giriş yapıldı"
        default: return "Misafir (online oyun için giriş yap)"
        }
    }
}

// MARK: Botlarla oyun kurulumu

struct BotSetupView: View {
    @EnvironmentObject var auth: AuthService
    @Environment(\.dismiss) private var dismiss
    let onStart: (GameSession) -> Void

    @State private var playerCount = 4
    @State private var level: BotLevel = .normal
    @State private var config = RuleConfig()

    var body: some View {
        NavigationStack {
            Form {
                Section("Oyuncular") {
                    Stepper("Oyuncu sayısı: \(playerCount)", value: $playerCount, in: 3...5)
                    Picker("Bot seviyesi", selection: $level) { ForEach(BotLevel.allCases, id: \.self) { Text($0.title).tag($0) } }
                }
                RuleOptionsSection(config: $config)
            }
            .navigationTitle("Botlarla Oyna").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Kapat") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Başla") { start() }.bold() }
            }
        }
    }

    private func start() {
        let names = ["Ayşe", "Mehmet", "Zeynep", "Kemal", "Elif"].shuffled()
        var players = [PlayerState(id: 0, name: auth.user?.name ?? "Sen", uid: auth.user?.uid, isBot: false)]
        for i in 1..<playerCount { players.append(PlayerState(id: i, name: names[i - 1], isBot: true, botLevel: level)) }
        onStart(HostSession(state: GameState(players: players, config: config), mySeat: 0))
    }
}

struct RuleOptionsSection: View {
    @Binding var config: RuleConfig
    var body: some View {
        Section("Kurallar") {
            Picker("El listesi", selection: $config.ruleSetId) { ForEach(RuleSets.all) { Text($0.name).tag($0.id) } }
            Picker("El sırası", selection: $config.handOrder) {
                Text("Sıralı").tag(HandOrder.sequential); Text("Karışık").tag(HandOrder.random)
            }
            Stepper("Ortadan alma hakkı: \(config.outOfTurnPickLimit)", value: $config.outOfTurnPickLimit, in: 0...5)
            Toggle("Ortadan alınca +1 kart çek", isOn: $config.outOfTurnPickExtraCard)
            Stepper("Açamama cezası: \(config.notOpenedPenalty)", value: $config.notOpenedPenalty, in: 0...200, step: 50)
        }
    }
}

struct RulesView: View {
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            List {
                Section("Özet") {
                    Text("Her el için bir kontrat vardır (örn. üçlü küt + üçlü seri). Kart çek, kontratı tamamlayınca masaya aç, sonraki turlardan itibaren gruplara kart işle ve elini bitir. En düşük toplam ceza kazanır.")
                    Text("İlk turda açılamaz • İlk açılışta joker yok • Açtıktan 1 tur sonra işlenir • Joker: 25, As: 11, J/Q/K: 10 puan")
                    Text("Ortadan alma: sırası gelmeden atılan kartı al, karşılığında 1 fazladan kart çekersin (el başına en fazla 4).")
                }
                ForEach(RuleSets.all) { rs in
                    Section(rs.name) {
                        ForEach(Array(rs.hands.enumerated()), id: \.offset) { i, h in Text("\(i + 1). \(h.name)") }
                    }
                }
            }
            .navigationTitle("Kurallar").toolbar { Button("Kapat") { dismiss() } }
        }
    }
}
