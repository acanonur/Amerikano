import SwiftUI
import AmerikanoCore

struct GameView: View {
    @ObservedObject var session: GameSession
    let onExit: () -> Void

    @State private var selected: [Int] = []
    @State private var staged: [[Int]] = []
    @State private var order: [Int] = []
    @State private var pendingLayOff: (card: Int, meld: Int, options: [LayOffOption])?
    @State private var showScores = false
    @State private var confirmExit = false

    var body: some View {
        ZStack {
            Theme.felt.ignoresSafeArea()
            if let s = session.state {
                content(s)
                if s.phase == .handOver || s.phase == .gameOver { resultOverlay(s) }
            } else {
                VStack(spacing: 12) { ProgressView().tint(.white); Text("Bağlanıyor…").foregroundStyle(.white) }
            }
            if let t = session.toast {
                VStack { Text(t).font(.callout.bold()).padding(10).background(.thinMaterial, in: Capsule()).padding(.top, 60); Spacer() }
                    .transition(.opacity).allowsHitTesting(false)
            }
        }
        .animation(.default, value: session.toast)
        .confirmationDialog("Nereye işlensin?", isPresented: Binding(get: { pendingLayOff != nil }, set: { if !$0 { pendingLayOff = nil } })) {
            if let p = pendingLayOff {
                ForEach(Array(p.options.enumerated()), id: \.offset) { _, opt in
                    Button(label(for: opt)) { send(.layOff(card: p.card, meld: p.meld, option: opt)) }
                }
            }
        }
        .confirmationDialog("Oyundan çıkılsın mı?", isPresented: $confirmExit, titleVisibility: .visible) {
            Button("Çık", role: .destructive) { session.close(); onExit() }
            Button("Vazgeç", role: .cancel) {}
        }
        .sheet(isPresented: $showScores) { if let s = session.state { ScoreboardView(state: s) } }
    }

    // MARK: Ana içerik

    @ViewBuilder
    private func content(_ s: GameState) -> some View {
        let me = s.players[session.mySeat]
        let myTurn = s.current == session.mySeat
        VStack(spacing: 8) {
            header(s, me)
            opponents(s)
            tableMelds(s, me)
            piles(s, me, myTurn)
            if !staged.isEmpty { stagedBar(s) }
            actionBar(s, me, myTurn)
            handView(s, me)
        }
        .padding(.horizontal, 10)
        .onChange(of: s.eventSeq) { _ in
            selected.removeAll { id in !me.hand.contains { $0.id == id } }
            if me.opened { staged = [] }
        }
        .onChange(of: s.handIndex) { _ in selected = []; staged = []; order = [] }
    }

    private func header(_ s: GameState, _ me: PlayerState) -> some View {
        HStack {
            Button { confirmExit = true } label: { Image(systemName: "xmark.circle.fill").font(.title2) }
            VStack(alignment: .leading, spacing: 1) {
                Text("El \(s.handIndex + 1)/\(s.handCount) · \(s.contract.name)").font(.subheadline.bold())
                Text(me.opened ? "Açtın ✓" : (s.canOpenNow(seat: me.id) ? "Açabilirsin" : "İlk turda açılamaz"))
                    .font(.caption).foregroundStyle(me.opened ? Theme.gold : .white.opacity(0.7))
            }
            Spacer()
            if let code = session.roomCode { Text(code).font(.caption.monospaced()).padding(6).background(Theme.panel, in: Capsule()) }
            Button { showScores = true } label: { Image(systemName: "list.number").font(.title2) }
        }
        .foregroundStyle(.white).padding(.top, 4)
    }

    private func opponents(_ s: GameState) -> some View {
        HStack(spacing: 6) {
            ForEach(s.players.filter { $0.id != session.mySeat }) { p in
                VStack(spacing: 2) {
                    Text(p.isBot ? "🤖 \(p.name)" : p.name).font(.caption.bold()).lineLimit(1)
                    HStack(spacing: 4) {
                        Image(systemName: "rectangle.portrait.on.rectangle.portrait").font(.caption2)
                        Text("\(p.hand.count)").font(.caption.monospacedDigit())
                        if p.opened { Image(systemName: "checkmark.seal.fill").font(.caption2).foregroundStyle(Theme.gold) }
                    }
                    Text("\(p.totalScore) puan").font(.caption2).foregroundStyle(.white.opacity(0.7))
                }
                .foregroundStyle(.white).padding(6).frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 10).fill(s.current == p.id && s.phase != .handOver ? Theme.gold.opacity(0.35) : Theme.panel))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(s.current == p.id ? Theme.gold : .clear, lineWidth: 1.5))
            }
        }
    }

    private func tableMelds(_ s: GameState, _ me: PlayerState) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                if s.melds.isEmpty {
                    Text("Masa boş — henüz kimse açmadı").font(.footnote).foregroundStyle(.white.opacity(0.6))
                        .frame(maxWidth: .infinity).padding(.top, 20)
                }
                ForEach(s.players) { p in
                    let ms = s.melds.filter { $0.owner == p.id }
                    if !ms.isEmpty {
                        Text(p.id == session.mySeat ? "Sen" : p.name).font(.caption.bold()).foregroundStyle(.white.opacity(0.8))
                        FlowLayout(spacing: 6) {
                            ForEach(ms) { m in
                                MeldView(meld: m, highlight: selected.count == 1 && canTarget(m, s))
                                    .onTapGesture { tapMeld(m, s, me) }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: .infinity)
        .padding(8).background(RoundedRectangle(cornerRadius: 14).fill(Theme.panel))
    }

    private func piles(_ s: GameState, _ me: PlayerState, _ myTurn: Bool) -> some View {
        let canDraw = s.phase == .draw && myTurn
        let canClaim = s.claimEligibleSeats().contains(session.mySeat)
        return HStack(spacing: 22) {
            VStack(spacing: 3) {
                CardView(card: .hidden, faceDown: true, width: 48)
                    .overlay(alignment: .bottom) { Text("\(s.deck.count)").font(.caption2.bold()).foregroundStyle(.white).padding(2).background(.black.opacity(0.6), in: Capsule()) }
                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.gold, lineWidth: canDraw ? 2 : 0))
                    .onTapGesture { if canDraw { send(.drawDeck) } }
                Text("Deste").font(.caption2).foregroundStyle(.white.opacity(0.7))
            }
            VStack(spacing: 3) {
                Group {
                    if let top = s.discard.last { CardView(card: top, width: 48) }
                    else { RoundedRectangle(cornerRadius: 6).stroke(.white.opacity(0.4)).frame(width: 48, height: 68) }
                }
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.gold, lineWidth: canDraw ? 2 : 0))
                .onTapGesture { if canDraw { send(.drawDiscard) } }
                Text("Yer").font(.caption2).foregroundStyle(.white.opacity(0.7))
            }
            if canClaim {
                Button { send(.claim) } label: {
                    VStack(spacing: 2) { Image(systemName: "hand.raised.fill"); Text("Ortadan Al").font(.caption.bold()) }
                }
                .buttonStyle(PrimaryButtonStyle(tint: .orange)).frame(width: 110)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(turnText(s, myTurn)).font(.footnote.bold()).foregroundStyle(.white).multilineTextAlignment(.trailing)
                if let last = s.log.last { Text(last).font(.caption2).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.trailing) }
            }
        }
    }

    private func turnText(_ s: GameState, _ myTurn: Bool) -> String {
        if s.phase == .handOver || s.phase == .gameOver { return "" }
        if myTurn { return s.phase == .draw ? "Sıra sende:\nkart çek" : "Sıra sende:\naç / işle / at" }
        return "\(s.players[s.current].name) oynuyor…"
    }

    private func stagedBar(_ s: GameState) -> some View {
        let byID = Dictionary(uniqueKeysWithValues: (s.players[session.mySeat].hand).map { ($0.id, $0) })
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack {
                ForEach(Array(staged.enumerated()), id: \.offset) { i, g in
                    HStack(spacing: 4) {
                        Text(g.compactMap { byID[$0]?.label }.joined(separator: " ")).font(.caption.bold())
                        Button { staged.remove(at: i) } label: { Image(systemName: "xmark.circle.fill") }
                    }
                    .foregroundStyle(.black).padding(.horizontal, 8).padding(.vertical, 5).background(Theme.gold, in: Capsule())
                }
            }
        }
    }

    // MARK: Aksiyonlar

    @ViewBuilder
    private func actionBar(_ s: GameState, _ me: PlayerState, _ myTurn: Bool) -> some View {
        if s.phase == .play && myTurn {
            HStack(spacing: 8) {
                if !me.opened {
                    Button("Öner") { suggest(s, me) }.buttonStyle(PrimaryButtonStyle(tint: .white.opacity(0.85)))
                    Button("Grup") { addGroup() }.buttonStyle(PrimaryButtonStyle(tint: .white.opacity(0.85)))
                        .disabled(selected.count < 2)
                    Button("Aç") { openNow(s, me) }.buttonStyle(PrimaryButtonStyle())
                        .disabled(staged.isEmpty && selected.count < 2)
                }
                Button("At") { if let c = selected.first, selected.count == 1 { send(.discard(card: c)) } }
                    .buttonStyle(PrimaryButtonStyle(tint: Color(red: 1, green: 0.55, blue: 0.5)))
                    .disabled(selected.count != 1)
            }
        } else if s.phase == .draw && myTurn {
            Text("Desteden çek ya da yerdeki kartı al").font(.footnote).foregroundStyle(Theme.gold)
        } else {
            Color.clear.frame(height: 6)
        }
    }

    private func handView(_ s: GameState, _ me: PlayerState) -> some View {
        let hand = orderedHand(me.hand)
        let stagedIDs = Set(staged.flatMap { $0 })
        return VStack(spacing: 4) {
            HStack {
                Text("Elin (\(me.hand.count))").font(.caption.bold()).foregroundStyle(.white.opacity(0.8))
                Spacer()
                Button("Sayıya göre") { order = me.hand.sorted { ($0.rank == 0 ? 99 : $0.rank, $0.suit?.rawValue ?? 9) < ($1.rank == 0 ? 99 : $1.rank, $1.suit?.rawValue ?? 9) }.map { $0.id } }
                Button("Renge göre") { order = me.hand.sorted { ($0.suit?.rawValue ?? 9, $0.rank) < ($1.suit?.rawValue ?? 9, $1.rank) }.map { $0.id } }
            }
            .font(.caption).foregroundStyle(Theme.gold)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: -20) {
                    ForEach(hand) { c in
                        CardView(card: c, selected: selected.contains(c.id), dimmed: stagedIDs.contains(c.id))
                            .onTapGesture { toggle(c.id, stagedIDs) }
                    }
                }
                .padding(.top, 14).padding(.horizontal, 12)
            }
        }
        .padding(.bottom, 4)
    }

    private func orderedHand(_ hand: [Card]) -> [Card] {
        let idx = Dictionary(uniqueKeysWithValues: order.enumerated().map { ($1, $0) })
        return hand.enumerated().sorted {
            let a = idx[$0.element.id] ?? (1000 + $0.offset), b = idx[$1.element.id] ?? (1000 + $1.offset)
            return a < b
        }.map { $0.element }
    }

    private func toggle(_ id: Int, _ stagedIDs: Set<Int>) {
        if stagedIDs.contains(id) { staged = staged.map { $0.filter { $0 != id } }.filter { !$0.isEmpty }; return }
        if let i = selected.firstIndex(of: id) { selected.remove(at: i) } else { selected.append(id) }
    }

    private func addGroup() {
        guard selected.count >= 2 else { return }
        staged.append(selected); selected = []
    }

    private func suggest(_ s: GameState, _ me: PlayerState) {
        guard s.canOpenNow(seat: me.id) else { session.showToast("İlk turda açılamaz."); return }
        selected = []
        if s.contract.goOutFromHand {
            if let r = Solver.findGoOut(hand: me.hand, config: s.config) { staged = r.groups.map { $0.map { $0.id } } }
            else { session.showToast("Elini bitirecek bir dizilim yok.") }
        } else if let g = Solver.findOpening(hand: me.hand, contract: s.contract, config: s.config) {
            staged = g.map { $0.map { $0.id } }
        } else { session.showToast("Henüz \(s.contract.name) yok.") }
    }

    private func openNow(_ s: GameState, _ me: PlayerState) {
        var groups = staged
        if selected.count >= 2 { groups.append(selected) }
        var discard: Int?
        if s.contract.goOutFromHand {
            let used = Set(groups.flatMap { $0 })
            let rest = me.hand.filter { !used.contains($0.id) }
            if rest.count == 1 { discard = rest[0].id }
        }
        send(.open(groups: groups, discard: discard))
    }

    private func canTarget(_ m: Meld, _ s: GameState) -> Bool {
        guard let id = selected.first, let c = s.players[session.mySeat].hand.first(where: { $0.id == id }) else { return false }
        return !m.options(for: c, config: s.config).isEmpty
    }

    private func tapMeld(_ m: Meld, _ s: GameState, _ me: PlayerState) {
        guard selected.count == 1, let c = me.hand.first(where: { $0.id == selected[0] }) else {
            session.showToast("Önce işlenecek tek bir kart seç."); return
        }
        guard s.phase == .play, s.current == me.id else { return }
        guard me.opened else { session.showToast("İşlemek için önce açmalısın."); return }
        guard s.canLayOff(seat: me.id) else { session.showToast("Açtıktan sonra 1 tur beklemelisin."); return }
        let opts = m.options(for: c, config: s.config)
        switch opts.count {
        case 0: session.showToast("Bu kart oraya işlenemez.")
        case 1: send(.layOff(card: c.id, meld: m.id, option: opts[0]))
        default: pendingLayOff = (c.id, m.id, opts)
        }
    }

    private func label(for o: LayOffOption) -> String {
        switch o {
        case .runLow: return "Başa ekle"
        case .runHigh: return "Sona ekle"
        case .setAdd: return "Küte ekle"
        case .swap: return "Jokerle değiştir (jokeri al)"
        }
    }

    private func send(_ a: Action) {
        session.submit(a)
        selected = []
        if case .open = a {} else { }
    }

    // MARK: Sonuç ekranı

    private func resultOverlay(_ s: GameState) -> some View {
        ZStack {
            Color.black.opacity(0.6).ignoresSafeArea()
            VStack(spacing: 12) {
                if s.phase == .gameOver {
                    Text("🏆 Oyun bitti").font(.title.bold())
                    Text("Kazanan: \(s.standings[0].name)").font(.title3).foregroundStyle(Theme.gold)
                } else if let r = s.lastResult {
                    Text(r.winnerSeat.map { "\(s.players[$0].name) eli bitirdi" } ?? "El berabere").font(.title3.bold())
                    Text(r.reason).font(.footnote).foregroundStyle(.white.opacity(0.8))
                }
                ForEach(s.phase == .gameOver ? s.standings : s.players) { p in
                    HStack {
                        Text(p.isBot ? "🤖 \(p.name)" : p.name).bold()
                        Spacer()
                        if s.phase == .handOver, let r = s.lastResult { Text("+\(r.points[p.id])").foregroundStyle(r.points[p.id] == 0 ? Theme.gold : .white) }
                        Text("\(p.totalScore)").font(.headline.monospacedDigit()).frame(width: 60, alignment: .trailing)
                    }
                }
                if s.phase == .gameOver {
                    Button("Ana Menü") { session.close(); onExit() }.buttonStyle(PrimaryButtonStyle())
                } else if session.isHost {
                    Button("Sonraki El") { session.submit(.nextHand) }.buttonStyle(PrimaryButtonStyle())
                } else {
                    Text("Ev sahibi bekleniyor…").font(.footnote)
                }
            }
            .foregroundStyle(.white).padding(20)
            .background(RoundedRectangle(cornerRadius: 20).fill(Color(red: 0.06, green: 0.2, blue: 0.16)))
            .padding(24)
        }
    }
}

struct ScoreboardView: View {
    let state: GameState
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            ScrollView([.horizontal, .vertical]) {
                Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 8) {
                    GridRow {
                        Text("El").bold().gridColumnAlignment(.leading)
                        ForEach(state.players) { Text($0.name).bold().lineLimit(1) }
                    }
                    Divider()
                    ForEach(0..<state.players[0].handScores.count, id: \.self) { i in
                        GridRow {
                            Text("\(i + 1). \(state.contracts[i].name)").font(.caption).gridColumnAlignment(.leading)
                            ForEach(state.players) { Text("\($0.handScores[i])").monospacedDigit() }
                        }
                    }
                    Divider()
                    GridRow {
                        Text("Toplam").bold()
                        ForEach(state.players) { Text("\($0.totalScore)").bold().monospacedDigit() }
                    }
                }.padding()
            }
            .navigationTitle("Puan Tablosu").navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Kapat") { dismiss() } }
        }
    }
}
