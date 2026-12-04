import DartsCore
import SwiftUI

/// One player's row on the X01 scoreboard: the name and the labelled numbers on the left, the remaining score
/// and the darts of the last visit on the right. The row stays compact, so that 4 players fit without a scroll.
struct X01ScoreboardRow: View {
    let player: PlayerSnapshot
    let index: Int
    let state: X01State
    /// The all-time X01 average of the player, or `nil` before the stats load.
    var baseline: FormBaseline?

    @ScaledMetric(relativeTo: .title) private var scoreSize: CGFloat = 28

    private var playerState: X01PlayerState { state.players[index] }
    private var isActive: Bool { !state.isOver && state.currentPlayerIndex == index }
    /// The last completed visit. The panel above the pad shows the current visit of the active player.
    private var visit: Visit? { playerState.lastVisit }
    private var average: FormValue {
        FormValue(label: "Avg", spokenName: "average", value: playerState.threeDartAverage, fractionDigits: 1,
                  gameDarts: playerState.matchDarts, baseline: baseline, threshold: FormComparison.x01Threshold,
                  gameGate: FormComparison.x01GameGate)
    }

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Group {
            // At accessibility text sizes the chips have no space next to the name: stack the parts.
            // The choice comes from the text size only, so that a row never changes its layout during play.
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .center, spacing: 10) {
                        PlayerAvatarView(player: player, size: 32)
                        nameLine.layoutPriority(1)
                        Spacer(minLength: 4)
                        score
                    }
                    statsLine
                    LastVisitChips(visit: visit)
                }
            } else {
                HStack(alignment: .center, spacing: 10) {
                    PlayerAvatarView(player: player, size: 32)
                    VStack(alignment: .leading, spacing: 2) {
                        nameLine
                        statsLine
                    }
                    .layoutPriority(1)
                    Spacer(minLength: 4)
                    VStack(alignment: .trailing, spacing: 2) {
                        score
                        LastVisitChips(visit: visit)
                    }
                }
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

    private var nameLine: some View {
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
    }

    private var statsLine: some View {
        FormStatItem(form: average, font: .caption, leading: leadingStats)
    }

    private var score: some View {
        Text("\(playerState.remaining)")
            .font(.system(size: scoreSize, weight: .bold, design: .rounded))
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(playerState.remaining)))
            .fixedSize()
    }

    /// "Sets" (only with sets), "Legs" and the darts of the leg, before "Avg".
    private var leadingStats: [(label: String, value: String)] {
        var items: [(label: String, value: String)] = []
        if state.config.format.sets != nil { items.append(("Sets", "\(playerState.setsWon)")) }
        items.append(("Legs", "\(playerState.legsWon)"))
        items.append(("Darts", "\(playerState.dartsThisLeg)"))
        return items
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
