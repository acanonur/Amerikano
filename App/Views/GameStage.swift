import SwiftUI
import AmerikanoCore

// The stage: the one place on the table with something to press (DESIGN.md §4.4). While somebody draws it shows the
// two piles; when she is asked about a thrown card the question takes the deck's place and the card itself stays put.

/// Green cloth with a soft light above the table.
struct FeltBackground: View {
    var body: some View {
        GeometryReader { g in
            ZStack {
                Theme.felt
                RadialGradient(colors: [Color(hex: 0x36744F), Theme.felt.opacity(0)],
                               center: UnitPoint(x: 0.5, y: 0.34), startRadius: 0,
                               endRadius: max(g.size.width, g.size.height) * 0.62)
                LinearGradient(colors: [Theme.felt.opacity(0), Color(hex: 0x1E4833)],
                               startPoint: .center, endPoint: .bottom)
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.96 : 1)
    }
}

/// The deck or the thrown cards. Gold when she can take from it, dark when it is only there to be seen.
struct PileTile: View {
    let card: Card?
    var faceDown = false
    let title: String
    var detail: String? = nil
    var enabled = false
    /// May be pressed although it is not highlighted (asking for a card that is nobody's yet).
    var quietAction = false
    var ring: (start: Date, seconds: Double)? = nil
    var spot: TableSpot
    var action: () -> Void = {}

    static var cardW: CGFloat { pt(80) }

    var body: some View {
        if enabled || quietAction {
            Button(action: action) { tile }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel(spoken)
        } else {
            tile
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken)
        }
    }

    private var spoken: String {
        let top = faceDown ? nil : card.map { L10n.cardName($0) }
        return [top, title, detail].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". ")
    }

    private var tile: some View {
        VStack(spacing: pt(4)) {
            ZStack {
                if faceDown && card != nil {
                    // A pile, not a single card.
                    CardView(.hidden, width: Self.cardW, faceDown: true).offset(x: pt(5), y: pt(4))
                    CardView(.hidden, width: Self.cardW, faceDown: true).offset(x: pt(2.5), y: pt(2))
                }
                if let card {
                    CardView(card, width: Self.cardW, faceDown: faceDown)
                } else {
                    CardSlotView(width: Self.cardW)
                }
            }
            .spot(spot)
            .frame(height: CardView.height(forWidth: Self.cardW))
            VStack(spacing: 0) {
                Text(title).font(Theme.bodyStrong).lineLimit(1).minimumScaleFactor(0.75)
                Text(detail ?? " ").font(Theme.small).lineLimit(1).minimumScaleFactor(0.75)
            }
        }
        .foregroundStyle(enabled ? Theme.onAccent : Theme.onFelt)
        .padding(pt(6))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusPanel, style: .continuous)
            .fill(enabled ? Theme.accent : Theme.feltDeep))
        .overlay(alignment: .topTrailing) {
            if let ring { CountdownRing(start: ring.start, seconds: ring.seconds).padding(pt(8)) }
        }
        .contentShape(Rectangle())
    }
}

/// While she plays, the piles are small: they stay in sight, and the groups on the table get the room. The slot is as high as
/// the buttons that replace it when she picks a card, so nothing moves.
struct PileStrip: View {
    let deckCount: Int
    let top: Card?
    let detail: String

    var body: some View {
        HStack(spacing: Theme.M.s) {
            half(deckCount > 0 ? .hidden : nil, title: L("game.deck"), detail: L("game.drawDeckCount", deckCount), spot: .deck)
            half(top, title: top == nil ? L("game.pileEmpty") : L("game.pile"), detail: detail, spot: .discard)
        }
    }

    private func half(_ card: Card?, title: String, detail: String, spot: TableSpot) -> some View {
        HStack(spacing: pt(10)) {
            Group {
                if let card { CardView(card, width: pt(42), faceDown: card.isHidden) } else { CardSlotView(width: pt(42)) }
            }
            .spot(spot)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(Theme.label)
                Text(detail).font(Theme.small)
            }
            .lineLimit(1).minimumScaleFactor(0.7)
            Spacer(minLength: 0)
        }
        .foregroundStyle(Theme.onFelt)
        .padding(.horizontal, pt(10))
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.feltDeep))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([card.flatMap { $0.isHidden ? nil : L10n.cardName($0) }, title, detail].compactMap { $0 }.joined(separator: ". "))
    }
}

/// "Do you want this card?": two buttons of the same size in the place of the deck. What it costs to take the card is on the
/// button that takes it. No clock when she plays against the computer.
struct ClaimQuestion: View {
    let extraCard: Bool
    let onTake: () -> Void
    let onPass: () -> Void

    var body: some View {
        VStack(spacing: Theme.M.s) {
            Button(action: onTake) {
                VStack(spacing: 0) {
                    Text(L("claim.take"))
                    if extraCard {
                        Text(L("game.claimDetail")).font(Theme.small).lineLimit(2).minimumScaleFactor(0.7)
                    }
                }
            }
            .buttonStyle(ReadyButtonStyle(fills: true))
            Button(action: onPass) { Text(L("claim.pass")) }
                .buttonStyle(OnFeltButtonStyle(fills: true))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Seconds left to answer, as a ring and as a number (never colour only).
struct CountdownRing: View {
    let start: Date
    let seconds: Double

    var body: some View {
        TimelineView(.periodic(from: start, by: 0.25)) { ctx in
            let left = max(0, seconds - ctx.date.timeIntervalSince(start))
            ZStack {
                Circle().fill(Theme.surface)
                Circle().stroke(Theme.line, lineWidth: pt(5))
                Circle().trim(from: 0, to: CGFloat(left / max(seconds, 1)))
                    .stroke(Theme.ink, style: StrokeStyle(lineWidth: pt(5), lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text("\(Int(ceil(left)))").font(Theme.label).foregroundStyle(Theme.ink)
            }
            .frame(width: pt(40), height: pt(40))
        }
        .accessibilityHidden(true)
    }
}

/// While nobody has opened, the empty table shows what this hand asks for, as pictures.
struct GoalPicture: View {
    let contract: Contract

    var body: some View {
        ViewThatFits(in: .vertical) {
            pictures(card: pt(44))
            // Less room: smaller cards without their names. But never without the words above: they would look like groups on the table.
            pictures(card: pt(36), named: false)
            // Of all rules this one must be known.
            Text(contract.firstToOpenWins ? L("game.firstWins") : L("table.empty")).font(Theme.body).multilineTextAlignment(.center)
        }
        .foregroundStyle(Theme.onFelt)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(pt(8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel([L("table.empty"), L("game.goal", L10n.contractPhrase(contract)), L10n.contractRule(contract)].compactMap { $0 }.joined(separator: " "))
    }

    private func pictures(card: CGFloat, named: Bool = true) -> some View {
        VStack(spacing: pt(8)) {
            Text(L10n.contractRule(contract) ?? L("table.goalExample"))
                .font(Theme.body).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if !examples.isEmpty {
                FlowLayout(spacing: pt(8), centered: true) {
                    ForEach(examples) { MeldView($0, width: card, showCaption: named) }
                }
            }
        }
    }

    /// One example per group of the contract: different numbers and suits, so nobody takes them for real cards on the table.
    private var examples: [Meld] {
        let suits: [Suit] = [.spades, .hearts, .diamonds, .clubs]
        return contract.expanded.enumerated().compactMap { i, need in
            let size = need.kind == .pair ? 2 : need.size
            let cards = (0..<size).map { k -> Card in
                let id = 90_000 + i * 20 + k
                switch need.kind {
                case .set, .pair: return Card(id: id, suit: suits[(k + i) % 4], rank: [7, 12, 5, 9, 2, 10][i % 6])
                case .run: return Card(id: id, suit: suits[(i + 1) % 4], rank: [4, 6, 3, 5, 2, 7][i % 6] + k)
                }
            }
            return Meld.make(from: cards, allowJokers: false, config: RuleConfig(), id: 90_000 + i)
        }
    }
}
