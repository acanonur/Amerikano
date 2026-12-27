import SwiftUI
import AmerikanoCore

/// One of the other players: who they are, how many cards they hold, whether they have opened, and what they did last
/// ("attı 9♣"). The last line answers the question people ask most at a card table: "what did they just play?"
struct PlayerPlate: View {
    let player: PlayerState
    let active: Bool
    /// The last public move of this player in this hand.
    let last: Move?
    /// Two lines instead of three (short phones).
    let compact: Bool
    /// The name has a line of its own (see `namesNeedALine`).
    let stacked: Bool

    /// Two or three lines of text, whatever size the letters have on this phone.
    static func height(compact: Bool) -> CGFloat { compact ? pt(8 + 52 * Theme.letters) : pt(12 + 78 * Theme.letters) }

    /// Do the names get a line of their own? When one of them does not fit beside the number of cards: with four others at the
    /// table on a phone, and with a long name. It is decided for all plates together, so they look alike, and it stays the same
    /// during a game.
    static func namesNeedALine(_ names: [String], plate: CGFloat) -> Bool {
        let beside = plate - 2 * pt(8) - pt(6) - (pt(14) + pt(4) + Theme.labelWidth("13"))
        return names.contains { Theme.labelWidth($0) * 0.85 > beside }
    }

    var body: some View {
        // The frame of the active player needs air inside.
        VStack(alignment: .leading, spacing: compact ? 0 : pt(1)) {
            HStack(spacing: pt(6)) {
                if !compact && !stacked {
                    Avatar(player: player, size: pt(28)).spot(.seat(player.id))
                }
                Text(player.name)
                    .font(Theme.label).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                if compact && !stacked { count }
            }
            if !compact {
                HStack(spacing: pt(6)) {
                    count
                    if player.opened {
                        HStack(spacing: 2) {
                            Image(systemName: "checkmark").font(.system(size: pt(13), weight: .heavy))
                            Text(L("opp.opened")).font(Theme.small).lineLimit(1).minimumScaleFactor(0.75)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            HStack(spacing: pt(6)) {
                if compact && stacked { count }
                lastMove
            }
            .frame(height: pt(24 * Theme.letters), alignment: .leading)
        }
        .foregroundStyle(Theme.onFelt)
        .padding(.vertical, pt(4)).padding(.horizontal, pt(8))
        .frame(maxWidth: .infinity, minHeight: Self.height(compact: compact), maxHeight: Self.height(compact: compact), alignment: .leading)
        .background(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous).fill(Theme.feltDeep))
        .overlay(RoundedRectangle(cornerRadius: Theme.M.radiusChip, style: .continuous)
            .strokeBorder(active ? Theme.accent : Color.clear, lineWidth: pt(4)))
        .modifier(SpotIf(compact || stacked, .seat(player.id)))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(spoken)
    }

    /// A small card and a number. The word "kart" is read out by VoiceOver.
    private var count: some View {
        HStack(spacing: pt(4)) {
            RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                .fill(Theme.cardBack)
                .overlay(RoundedRectangle(cornerRadius: 2.5, style: .continuous).strokeBorder(.white, lineWidth: 1.5))
                .frame(width: pt(14), height: pt(19))
            Text("\(player.hand.count)").font(Theme.label)
        }
    }

    /// What they did last, as long as there is room for: "yerden aldı 9♣", "aldı 9♣", "aldı". A card that was thrown needs no word.
    @ViewBuilder private var lastMove: some View {
        if let last, !player.isAway {
            let word = L(Self.verbKey(last.kind) + ".short")
            ViewThatFits(in: .horizontal) {
                wordAndCard(L(Self.verbKey(last.kind)), last.card)
                wordAndCard(word, last.card)
                if last.kind == .discard, let card = last.card { CardChip(card: card) } else { line(word) }
            }
        } else {
            let word = player.isAway ? L("opp.away") : active ? L("opp.playing") : player.isBot ? L("common.computer") : " "
            ViewThatFits(in: .horizontal) {
                wordAndCard(word, nil)
                line(player.isAway ? word : " ")
            }
        }
    }

    private func wordAndCard(_ word: String, _ card: Card?) -> some View {
        HStack(spacing: pt(4)) {
            Text(word).font(Theme.small).lineLimit(1)
            if let card { CardChip(card: card) }
        }
    }

    private func line(_ text: String) -> some View {
        Text(text).font(Theme.small).lineLimit(1).minimumScaleFactor(0.6)
    }

    static func verbKey(_ k: Move.Kind) -> String {
        switch k {
        case .drawDeck: return "move.drawDeck"
        case .drawDiscard: return "move.drawDiscard"
        case .claim: return "move.claim"
        case .open: return "move.open"
        case .newGroup: return "move.newGroup"
        case .layOff: return "move.layOff"
        case .swapJoker: return "move.swapJoker"
        case .discard: return "move.discard"
        }
    }

    private var spoken: String {
        var parts = [player.name]
        if player.isAway { parts.append(L("opp.away")) }
        parts.append(L("common.cards", player.hand.count))
        if player.opened { parts.append(L("opp.opened")) }
        if active { parts.append(L("opp.playing")) }
        if let last {
            parts.append(L(Self.verbKey(last.kind)) + (last.card.map { " " + L10n.cardName($0) } ?? ""))
        }
        return parts.joined(separator: ", ")
    }
}

private struct SpotIf: ViewModifier {
    let on: Bool
    let spot: TableSpot
    init(_ on: Bool, _ spot: TableSpot) { self.on = on; self.spot = spot }
    func body(content: Content) -> some View { if on { content.spot(spot) } else { content } }
}

/// A card as a small white label in its suit colour, for use inside text.
struct CardChip: View {
    let card: Card
    @ObservedObject private var settings = AppSettings.shared

    var body: some View {
        Text(card.isJoker ? "★" : card.label)
            .font(Theme.small.weight(.bold))
            .foregroundStyle(Theme.suitColor(card.suit?.rawValue, fourColor: settings.fourColorDeck))
            .lineLimit(1).fixedSize()
            .padding(.horizontal, pt(5))
            .frame(height: pt(22 * Theme.letters))
            .background(RoundedRectangle(cornerRadius: pt(5), style: .continuous).fill(.white))
            .accessibilityLabel(L10n.cardName(card))
    }
}
