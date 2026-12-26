import SwiftUI
import AmerikanoCore

// Cards travel (DESIGN.md §3.6): every public move is a card that goes from one place on the table to another, so she
// sees who did what without reading. The views mark their places with `.spot(...)`; `FlightLayer` draws the cards that
// are on their way above everything else and never takes a touch.

/// A place on the table.
enum TableSpot: Hashable {
    case deck, discard, hand, table
    case seat(Int), card(Int), meld(Int)
}

struct SpotKey: PreferenceKey {
    static let defaultValue: [TableSpot: Anchor<CGRect>] = [:]
    static func reduce(value: inout [TableSpot: Anchor<CGRect>], nextValue: () -> [TableSpot: Anchor<CGRect>]) {
        value.merge(nextValue()) { _, new in new }
    }
}

extension View {
    func spot(_ s: TableSpot) -> some View {
        anchorPreference(key: SpotKey.self, value: .bounds) { [s: $0] }
    }
}

/// One card (or a small fan of cards) on its way.
struct Flight: Identifiable, Equatable {
    var id: Int                 // the move's number
    var card: Card
    var from: TableSpot
    var to: TableSpot
    /// How many cards are drawn on top of each other.
    var count = 1
}

/// Knows which moves have already been shown. A move is "on its way" from the moment it appears in the state until its
/// card has arrived, so the very first picture after a move already leaves the card's new place empty (no flicker).
@MainActor
final class FlightBoard: ObservableObject {
    /// The number of the last move whose card has arrived. Nil before the table is shown for the first time.
    @Published private(set) var landed: Int?
    /// Which hand the numbers belong to: they start again with every deal.
    private(set) var hand = -1
    /// The last known place of everything, for places that have just left the screen.
    fileprivate(set) var places: [TableSpot: CGRect] = [:]

    func land(_ seq: Int) { landed = max(landed ?? 0, seq) }
    /// Everything up to `seq` is simply there: a new hand, undo, "hurry", Reduce Motion.
    func skip(to seq: Int) { if landed != seq { landed = seq } }
    func begin(hand: Int, seq: Int) { self.hand = hand; skip(to: seq) }

    /// The moves whose cards are still travelling. More than three at once (the phone was asleep) are not replayed.
    func pending(_ s: GameState, still: Bool) -> [Move] {
        guard let landed, hand == s.handIndex, !still else { return [] }
        let fresh = (s.moves ?? []).filter { $0.seq > landed }
        return fresh.count > 3 ? [] : fresh
    }
}

extension FlightBoard {
    static func duration(_ speed: GameSpeed) -> Double { 0.36 * speed.animation }

    /// The card a move carries. Drawing from the deck is public but the card is not, except to the person who drew it.
    static func flight(_ m: Move, state s: GameState, mySeat: Int) -> Flight? {
        let mine = m.seat == mySeat
        let me = s.players[mySeat]
        switch m.kind {
        case .drawDeck:
            if mine, let c = me.hand.last { return Flight(id: m.seq, card: c, from: .deck, to: .card(c.id)) }
            return Flight(id: m.seq, card: .hidden, from: .deck, to: .seat(m.seat))
        case .drawDiscard, .claim:
            guard let c = m.card else { return nil }
            return Flight(id: m.seq, card: c, from: .discard, to: mine ? .card(c.id) : .seat(m.seat))
        case .discard:
            guard let c = m.card else { return nil }
            return Flight(id: m.seq, card: c, from: mine ? .card(c.id) : .seat(m.seat), to: .discard)
        case .open, .newGroup:
            guard let meld = s.melds.last(where: { $0.owner == m.seat }), let c = meld.cards.first else { return nil }
            return Flight(id: m.seq, card: c, from: mine ? .hand : .seat(m.seat), to: .meld(meld.id), count: 3)
        case .layOff, .swapJoker:
            guard let c = m.card, let meld = s.melds.first(where: { $0.cards.contains { $0.id == c.id } }) else { return nil }
            return Flight(id: m.seq, card: c, from: mine ? .card(c.id) : .seat(m.seat), to: .meld(meld.id))
        }
    }

    /// Cards of groups that must not be visible yet.
    static func hiddenOnTable(_ moves: [Move], state s: GameState) -> Set<Int> {
        var out = Set<Int>()
        for m in moves {
            switch m.kind {
            case .open: s.melds.filter { $0.owner == m.seat }.forEach { out.formUnion($0.cards.map { $0.id }) }
            case .newGroup: if let meld = s.melds.last(where: { $0.owner == m.seat }) { out.formUnion(meld.cards.map { $0.id }) }
            case .layOff, .swapJoker: if let c = m.card { out.insert(c.id) }
            default: break
            }
        }
        return out
    }

    /// The sound of a move. Cards make a sound when they are put down, and a soft slide when they are taken.
    static func sound(_ m: Move) -> (sound: Sound, late: Bool) {
        switch m.kind {
        case .drawDeck, .drawDiscard, .claim: return (.slide, false)
        case .open, .newGroup: return (.opened, true)
        default: return (.place, true)
        }
    }
}

/// Draws the travelling cards.
struct FlightLayer: View {
    let flights: [Flight]
    let spots: [TableSpot: Anchor<CGRect>]
    @ObservedObject var board: FlightBoard
    let duration: Double

    var body: some View {
        GeometryReader { geo in
            let places = resolve(geo)
            ZStack(alignment: .topLeading) {
                ForEach(flights) { f in
                    if let a = places[f.from] ?? board.places[f.from], let b = target(f, places) {
                        FlyingCard(flight: f, from: a, to: b, duration: duration) { board.land(f.id) }
                    } else {
                        Color.clear.onAppear { board.land(f.id) }
                    }
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func resolve(_ geo: GeometryProxy) -> [TableSpot: CGRect] {
        let now = spots.mapValues { geo[$0] }
        // Not published on purpose: this is only a memory of where things were.
        board.places.merge(now) { _, new in new }
        return now
    }

    /// Groups can be scrolled out of sight; their cards then fly to the edge of the table.
    private func target(_ f: Flight, _ places: [TableSpot: CGRect]) -> CGRect? {
        guard case .meld = f.to else { return places[f.to] ?? board.places[f.to] }
        guard let table = places[.table] else { return places[f.to] }
        guard let meld = places[f.to] else { return table }
        let x = min(max(meld.midX, table.minX), table.maxX), y = min(max(meld.midY, table.minY), table.maxY)
        return CGRect(x: x - meld.width / 2, y: y - meld.height / 2, width: meld.width, height: meld.height)
    }
}

private struct FlyingCard: View {
    let flight: Flight
    let from: CGRect
    let to: CGRect
    let duration: Double
    let onLanded: () -> Void
    @State private var arrived = false

    private var width: CGFloat { pt(76) }

    /// Cards take the size of the card they come from or go to; at a player's plate they are small.
    private func scale(_ spot: TableSpot, _ r: CGRect) -> CGFloat {
        switch spot {
        case .seat: return 0.45
        case .card, .deck, .discard: return min(1.8, max(0.5, r.width / width))
        case .meld, .table, .hand: return 0.85
        }
    }

    var body: some View {
        ZStack {
            ForEach(0..<flight.count, id: \.self) { i in
                CardView(flight.card, width: width, faceDown: flight.card.isHidden || i < flight.count - 1)
                    .rotationEffect(.degrees(Double(i - flight.count / 2) * 9))
                    .offset(x: CGFloat(i - flight.count / 2) * width * 0.22)
            }
        }
        .scaleEffect(arrived ? scale(flight.to, to) : scale(flight.from, from))
        .position(x: arrived ? to.midX : from.midX, y: arrived ? to.midY : from.midY)
        .onAppear {
            withAnimation(.easeInOut(duration: duration)) { arrived = true }
        }
        .task {
            try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
            onLanded()
        }
    }
}
