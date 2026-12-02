import DartsCore
import SwiftUI

/// One player's row on the X01 scoreboard.
struct X01ScoreboardRow: View {
    let player: PlayerSnapshot
    let index: Int
    let state: X01State

    @ScaledMetric(relativeTo: .largeTitle) private var activeScoreSize: CGFloat = 40
    @ScaledMetric(relativeTo: .largeTitle) private var scoreSize: CGFloat = 30
    @ScaledMetric(relativeTo: .caption) private var boxWidth: CGFloat = 36
    @ScaledMetric(relativeTo: .caption) private var boxHeight: CGFloat = 22

    private var playerState: X01PlayerState { state.players[index] }
    private var isActive: Bool { !state.isOver && state.currentPlayerIndex == index }
    /// The active player shows the current visit. The other players show their last visit.
    private var visit: Visit? { isActive ? state.currentVisit : playerState.lastVisit }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                PlayerAvatarView(player: player, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        if isActive {
                            Image(systemName: "arrowtriangle.right.fill")
                                .font(.caption2)
                                .foregroundStyle(Color.accentColor)
                        }
                        Text(player.name).font(.headline).lineLimit(1)
                        if let place = state.place(of: index) { PlaceBadge(place: place) }
                    }
                    Text(statsLine).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                Text("\(playerState.remaining)")
                    .font(.system(size: isActive ? activeScoreSize : scoreSize, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: Double(playerState.remaining)))
                    .fixedSize()
            }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                visitBoxes
            }
        }
        .padding(12)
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

    private var visitBoxes: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { slot in
                Text(visit?[slot]?.label ?? "–")
                    .font(.caption.weight(.semibold)).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.6)
                    .frame(width: boxWidth, height: boxHeight)
                    .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            }
            Text(visitTotal)
                .font(.caption.weight(.bold)).monospacedDigit()
                .foregroundStyle(visit?.isBust == true ? Color.red : Color.secondary)
                .frame(minWidth: 36, alignment: .trailing)
        }
    }

    private var visitTotal: String {
        guard let visit, visit.count > 0 else { return "" }
        return visit.isBust ? "BUST" : "\(visit.points)"
    }

    private var accessibilityText: String {
        var text = "\(player.name), " + (state.place(of: index).map { "\(ordinal($0)) place, " } ?? "")
            + "\(playerState.remaining) left"
        if isActive { text += ", throwing now" }
        text += ", " + statsLine
        if let visit, visit.count > 0 {
            text += ", visit " + visit.segments.map(\.spokenName).joined(separator: ", ")
            text += visit.isBust ? ", bust" : ", \(visit.points) points"
        }
        return text
    }
}
