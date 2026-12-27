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

/// Where everything on the table lies, or lay last: a place that has just left the screen is still needed. The views write
/// their places down here; nothing is drawn anew because of it, a travelling card looks them up in every picture.
final class TablePlaces {
    fileprivate static let space = "table"
    fileprivate(set) var all: [TableSpot: CGRect] = [:]
}

private struct TablePlacesKey: EnvironmentKey { static let defaultValue: TablePlaces? = nil }
extension EnvironmentValues {
    var tablePlaces: TablePlaces? {
        get { self[TablePlacesKey.self] }
        set { self[TablePlacesKey.self] = newValue }
    }
}

private struct SpotMark: ViewModifier {
    @Environment(\.tablePlaces) private var places
    let spot: TableSpot
    func body(content: Content) -> some View {
        content.onGeometryChange(for: CGRect.self) { $0.frame(in: .named(TablePlaces.space)) } action: { places?.all[spot] = $0 }
    }
}

extension View {
    func spot(_ s: TableSpot) -> some View { modifier(SpotMark(spot: s)) }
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
    let places = TablePlaces()

    func land(_ seq: Int) { if seq > landed ?? 0 { landed = seq } }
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
    static func duration(_ speed: GameSpeed) -> Double {
        #if DEBUG
        if let slowly = ScreenshotMode.flightTime { return slowly }
        #endif
        return 0.36 * speed.animation
    }

    /// Where a card goes. On a very full table some groups are only counted; their cards then fly to the table as such.
    fileprivate func target(_ f: Flight) -> CGRect? {
        guard case .meld = f.to, let table = places.all[.table] else { return places.all[f.to] }
        guard let meld = places.all[f.to] else { return table }
        let x = min(max(meld.midX, table.minX), table.maxX), y = min(max(meld.midY, table.minY), table.maxY)
        return CGRect(x: x - meld.width / 2, y: y - meld.height / 2, width: meld.width, height: meld.height)
    }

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

extension View {
    /// Cards can travel over this table.
    func flights(_ flights: [Flight], board: FlightBoard, duration: Double) -> some View {
        environment(\.tablePlaces, board.places)
            .overlay { FlightLayer(flights: flights, board: board, duration: duration) }
            .coordinateSpace(name: TablePlaces.space)
    }
}

/// Draws the travelling cards.
private struct FlightLayer: View {
    let flights: [Flight]
    let board: FlightBoard
    let duration: Double

    var body: some View {
        ZStack { ForEach(flights) { FlyingCard(flight: $0, board: board, duration: duration) } }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Both places are looked up in every picture: a card that has just been dealt gets its place while it is already on its way,
/// and a group can still be rolling into sight.
private struct FlyingCard: View {
    let flight: Flight
    let board: FlightBoard
    let duration: Double
    @State private var start = Date()

    private var width: CGFloat { pt(76) }

    /// Cards take the size of the card they come from or go to; at a player's plate they are small.
    private func scale(_ spot: TableSpot, _ r: CGRect) -> CGFloat {
        switch spot {
        case .seat: return 0.45
        case .card, .deck, .discard: return min(1.8, max(0.5, r.width / width))
        case .meld, .table, .hand: return min(0.85, max(0.4, r.height / CardView.height(forWidth: width)))      // as high as the small cards
        }
    }

    var body: some View {
        Color.clear
            .overlay {
                TimelineView(.animation) { clock in
                    if let from = board.places.all[flight.from], let to = board.target(flight) {
                        let t = CGFloat(min(1, max(0, clock.date.timeIntervalSince(start) / duration)))
                        let p = t * t * (3 - 2 * t)               // sets off and arrives gently
                        fan
                            .scaleEffect(scale(flight.from, from) * (1 - p) + scale(flight.to, to) * p)
                            .position(x: from.midX * (1 - p) + to.midX * p, y: from.midY * (1 - p) + to.midY * p)
                    }
                }
            }
            .task {
                try? await Task.sleep(nanoseconds: UInt64(duration * 1_000_000_000))
                if !Task.isCancelled { board.land(flight.id) }
            }
    }

    private var fan: some View {
        ZStack {
            ForEach(0..<flight.count, id: \.self) { i in
                CardView(flight.card, width: width, faceDown: flight.card.isHidden || i < flight.count - 1)
                    .rotationEffect(.degrees(Double(i - flight.count / 2) * 9))
                    .offset(x: CGFloat(i - flight.count / 2) * width * 0.22)
            }
        }
    }
}
