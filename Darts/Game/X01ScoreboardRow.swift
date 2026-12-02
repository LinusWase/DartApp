import DartsCore
import SwiftUI

/// One player's row on the X01 scoreboard.
struct X01ScoreboardRow: View {
    let player: PlayerSnapshot
    let index: Int
    let state: X01State

    @ScaledMetric(relativeTo: .title) private var scoreSize: CGFloat = 28

    private var playerState: X01PlayerState { state.players[index] }
    private var isActive: Bool { !state.isOver && state.currentPlayerIndex == index }
    /// The last completed visit. The panel above the pad shows the current visit of the active player.
    private var visit: Visit? { playerState.lastVisit }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            PlayerAvatarView(player: player, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if isActive {
                        Image(systemName: "arrowtriangle.right.fill")
                            .font(.caption2)
                            .foregroundStyle(Color.accentColor)
                            .accessibilityHidden(true)
                    }
                    Text(player.name).font(.headline).lineLimit(1)
                    if let place = state.place(of: index) { PlaceBadge(place: place) }
                }
                Text(statsLine).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.75)
            }
            .layoutPriority(1)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 0) {
                Text("\(playerState.remaining)")
                    .font(.system(size: scoreSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(playerState.remaining)))
                    .fixedSize()
                Text(lastVisitText)
                    .font(.caption.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(visit?.isBust == true ? Color.red : Color.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isActive ? AnyShapeStyle(Color.accentColor.opacity(0.14)) : AnyShapeStyle(.background.secondary))
        }
        .overlay {
            if isActive {
                RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .opacity(state.isPlaced(index) ? 0.6 : 1)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var statsLine: String {
        var parts: [String] = []
        if state.config.format.sets != nil { parts.append("Sets \(playerState.setsWon)") }
        parts.append("Legs \(playerState.legsWon)")
        parts.append(playerState.dartsThisLeg == 1 ? "1 dart" : "\(playerState.dartsThisLeg) darts")
        if let average = playerState.threeDartAverage {
            parts.append("Avg " + average.formatted(.number.precision(.fractionLength(1))))
        }
        return parts.joined(separator: " · ")
    }

    /// For example "Last 85 · T20 20 5", or "Bust · T20 T20".
    private var lastVisitText: String {
        guard let visit, visit.count > 0 else { return " " }
        return (visit.isBust ? "Bust" : "Last \(visit.points)") + " · "
            + visit.segments.map(\.label).joined(separator: " ")
    }

    private var accessibilityText: String {
        var text = "\(player.name), " + (state.place(of: index).map { "\(ordinal($0)) place, " } ?? "")
            + "\(playerState.remaining) left"
        if isActive { text += ", throwing now" }
        text += ", " + statsLine
        if let visit, visit.count > 0 {
            text += ", last visit " + visit.segments.map(\.spokenName).joined(separator: ", ")
            text += visit.isBust ? ", bust" : ", \(visit.points) points"
        }
        return text
    }
}
