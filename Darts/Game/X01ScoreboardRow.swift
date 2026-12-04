import DartsCore
import SwiftUI

/// One player's card on the X01 scoreboard: the name and the remaining score, then the labelled numbers
/// and the darts of the last visit. The panel above the pad shows the active player, so the active card
/// has only the border and "▶".
struct X01ScoreboardRow: View {
    let player: PlayerSnapshot
    let index: Int
    let state: X01State
    /// The all-time X01 average of the player, or `nil` before the stats load.
    var baseline: FormBaseline?
    /// True with 2 or 3 players: the cards have space for a larger remaining score.
    var isRoomy = false

    @ScaledMetric(relativeTo: .title) private var compactScoreSize: CGFloat = 30
    @ScaledMetric(relativeTo: .largeTitle) private var roomyScoreSize: CGFloat = 52

    private var playerState: X01PlayerState { state.players[index] }
    private var isActive: Bool { !state.isOver && state.currentPlayerIndex == index }
    /// The last completed visit. The panel above the pad shows the current visit of the active player.
    private var visit: Visit? { playerState.lastVisit }
    private var average: FormValue {
        FormValue(label: "Avg", spokenName: "average", value: playerState.threeDartAverage, fractionDigits: 1,
                  gameDarts: playerState.matchDarts, baseline: baseline, threshold: FormComparison.x01Threshold,
                  gameGate: FormComparison.x01GameGate)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: isRoomy ? 10 : 6) {
            HStack(alignment: .center, spacing: 10) {
                PlayerAvatarView(player: player, size: isRoomy ? 40 : 32)
                HStack(spacing: 4) {
                    if isActive {
                        Image(systemName: "arrowtriangle.right.fill")
                            .font(.caption)
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                    }
                    Text(player.name).font(isRoomy ? .title3.weight(.semibold) : .headline).lineLimit(1)
                    if let place = state.place(of: index) { PlaceBadge(place: place) }
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                Text("\(playerState.remaining)")
                    .font(.system(size: isRoomy ? roomyScoreSize : compactScoreSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText(value: Double(playerState.remaining)))
                    .layoutPriority(2)
            }
            Divider()
            // Always two lines, so that the card keeps its height when the numbers get longer.
            // At large text the numbers wrap.
            VStack(alignment: .leading, spacing: 8) {
                FlowRow(spacing: 12) { statItems }
                LastVisitChips(visit: visit)
            }
        }
        .padding(16)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isActive ? AnyShapeStyle(Color.accentColor.opacity(0.14)) : AnyShapeStyle(.background.secondary))
        }
        .overlay {
            if isActive {
                RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .opacity(state.isPlaced(index) ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    @ViewBuilder private var statItems: some View {
        if state.config.format.sets != nil { LabeledStat(label: "Sets", value: "\(playerState.setsWon)") }
        LabeledStat(label: "Legs", value: "\(playerState.legsWon)")
        LabeledStat(label: "Darts", value: "\(playerState.dartsThisLeg)")
        FormStatItem(form: average)
    }

    private var spokenStats: String {
        var parts: [String] = []
        if state.config.format.sets != nil { parts.append("sets \(playerState.setsWon)") }
        parts.append("legs \(playerState.legsWon)")
        parts.append(playerState.dartsThisLeg == 1 ? "1 dart this leg" : "\(playerState.dartsThisLeg) darts this leg")
        let spokenAverage = average.spoken
        if !spokenAverage.isEmpty { parts.append(spokenAverage) }
        return parts.joined(separator: ", ")
    }

    private var accessibilityText: String {
        var text = "\(player.name), " + (state.place(of: index).map { "\(ordinal($0)) place, " } ?? "")
            + "\(playerState.remaining) left"
        if isActive { text += ", throwing now" }
        text += ", " + spokenStats
        if let visit, visit.count > 0 {
            text += ", last visit " + visit.segments.map(\.spokenName).joined(separator: ", ")
            text += visit.isBust ? ", bust" : ", \(visit.points) points"
        }
        return text
    }
}
