import Foundation

/// The thrown card and who may have it, in the usual Amerikano order: first the player in turn, then anybody else in
/// turn order (who draws one more card for it). Lives on the device that referees the game and knows nothing about
/// clocks or screens, so the whole order of events is covered by unit tests.
///
/// * A computer never takes the card while the person in turn is still thinking.
/// * People are asked only when the card would bring them closer to opening (`Advisor.claimWouldHelp`), or when they
///   asked for it themselves. Asking about every card would stop the game about twenty times a hand for nothing.
public struct ClaimDesk: Equatable, Sendable {

    /// What should happen to the thrown card now.
    public enum Step: Equatable, Sendable {
        /// Nobody out of turn takes it (now): the player in turn goes on.
        case nothing
        /// These people may want it and have not answered yet.
        case ask([Int])
        /// This seat takes it out of turn.
        case give(Int)
    }

    private var card: Int?                     // which throw this is about (hand and move number)
    public private(set) var declined: Set<Int> = []
    public private(set) var wanting: Set<Int> = []
    private var curious: Set<Int> = []         // asked to see the offer although the card does not obviously help

    public init() {}

    /// A number for the card that was thrown last, or nil when there is none that could be taken.
    public static func throwID(_ s: GameState) -> Int? {
        guard s.phase == .draw, s.discardFresh, !s.discard.isEmpty else { return nil }
        return s.handIndex * 10_000 + (s.moves?.last { $0.kind == .discard }?.seq ?? s.eventSeq % 10_000)
    }

    /// Call with the current state before anything else: another card means new questions. True for a new card.
    @discardableResult
    public mutating func sync(_ s: GameState) -> Bool {
        let now = Self.throwID(s)
        guard now != card else { return false }
        self = ClaimDesk()
        card = now
        return now != nil
    }

    public mutating func decline(_ seat: Int) { declined.insert(seat); wanting.remove(seat); curious.remove(seat) }
    public mutating func want(_ seat: Int) { wanting.insert(seat); declined.remove(seat) }
    /// She tapped the thrown card although nobody asked her: ask her now.
    public mutating func ask(_ seat: Int) { curious.insert(seat); declined.remove(seat) }

    /// `timeIsUp`: the people who were asked had their time (online). `inTurnPassed`: the player in turn wants to draw
    /// from the deck, so the card is free for the others.
    public func step(_ s: GameState, timeIsUp: Bool = false, inTurnPassed: Bool = false) -> Step {
        guard Self.throwID(s) != nil, let from = s.lastDiscardBy else { return .nothing }
        let n = s.players.count, inTurn = s.players[s.current]
        let computerInTurn = inTurn.isBot || inTurn.isAway
        // The player in turn has the first right. A computer decides at once.
        if computerInTurn && Bot.nextAction(state: s, seat: s.current) == .drawDiscard { return .nothing }

        let eligible = Set(s.claimEligibleSeats())
        let order = (1..<n).map { (from + $0) % n }.filter { eligible.contains($0) }
        let undecided = timeIsUp ? [] : order.filter {
            let p = s.players[$0]
            return !p.isBot && !p.isAway && !declined.contains($0) && !wanting.contains($0)
                && (curious.contains($0) || Advisor.claimWouldHelp(state: s, seat: $0))
        }
        // Somebody said yes: they get it, unless a person who comes before them has not answered yet.
        if computerInTurn || inTurnPassed || timeIsUp, let taker = order.first(where: { wanting.contains($0) }) {
            let before = order.prefix { $0 != taker }
            if !undecided.contains(where: { before.contains($0) }) { return .give(taker) }
        }
        if !undecided.isEmpty { return .ask(undecided) }
        if computerInTurn || inTurnPassed,
           let computer = order.first(where: { s.players[$0].isBot && Bot.wantsClaim(state: s, seat: $0) }) {
            return .give(computer)
        }
        return .nothing
    }
}
