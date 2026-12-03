import DartsCore
import SwiftUI

/// The Treben game: one row for each player with the lives, the panel with the score to beat, and the result screen.
struct TrebenGameView: View {
    let session: GameSession<TrebenState>
    let onClose: () -> Void

    private var state: TrebenState { session.state }

    var body: some View {
        GameScreen(session: session, title: session.config.summary, progress: "Round \(state.round + 1)",
                   onClose: onClose) {
            TrebenBoard(players: session.players, state: state)
        } accessory: {
            TrebenActivePanel(player: session.players[state.currentPlayerIndex], state: state)
        } result: {
            TrebenResultView(players: session.players, state: state, onUndo: session.undo, onDone: onClose)
        }
    }
}

extension TrebenState {
    /// The task of the current visit, for example "Beat 87", "Equal 120 to stay" or "Set the score".
    /// In King of the Hill an equal score wins a point: "Equal 120 for a point".
    var taskText: String {
        guard let target = scoreToBeat else { return "Set the score" }
        guard equalIsEnough(against: target) else { return "Beat \(target)" }
        return isHill ? "Equal \(target) for a point" : "Equal \(target) to stay"
    }

    /// The lives of a player as text, for example "2 lives", or the points in King of the Hill ("3 points").
    func livesText(_ index: Int) -> String {
        if config.variant == .kingOfTheHill {
            let points = players[index].points
            return points == 1 ? "1 point" : "\(points) points"
        }
        let lives = players[index].lives
        return lives == 1 ? "1 life" : "\(lives) lives"
    }

    var isHill: Bool { config.variant == .kingOfTheHill }
}

/// The status of a player: the lives as hearts, or in King of the Hill the points, the crown of the king
/// and the streak.
struct TrebenStatusView: View {
    let state: TrebenState
    let index: Int

    var body: some View {
        if state.isHill {
            let player = state.players[index]
            HStack(spacing: 6) {
                if state.king == index {
                    Image(systemName: "crown.fill").foregroundStyle(.yellow)
                        .accessibilityLabel("King")
                }
                if player.streak >= 2 {
                    Label("\(player.streak)", systemImage: "flame.fill")
                        .labelStyle(.titleAndIcon).foregroundStyle(.orange)
                        .accessibilityLabel("Streak \(player.streak)")
                }
                Text("\(player.points)/\(state.config.pointsToWin)").monospacedDigit().fontWeight(.semibold)
                    .accessibilityLabel(state.livesText(index) + " of \(state.config.pointsToWin)")
            }
        } else {
            LivesView(lives: state.players[index].lives, maximum: state.config.lives)
        }
    }
}

/// The player who throws now: name, the score to beat, a large visit total and the darts of the visit.
/// The panel has the same height in each state, so that the pad and the board do not move.
struct TrebenActivePanel: View {
    let player: PlayerSnapshot
    let state: TrebenState

    @Environment(\.padModifier) private var modifier

    private var total: Int { state.currentVisit.points }

    /// True when the darts so far already keep the life.
    private var isSafe: Bool { state.scoreToBeat != nil && state.keepsLife(with: total) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 10) {
                PlayerAvatarView(player: player, size: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text(player.name).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.6)
                    HStack(spacing: 6) {
                        Text(state.taskText)
                            .font(.title3.weight(.bold)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .padding(.horizontal, 10).padding(.vertical, 2)
                            .background(isSafe ? Color.green.opacity(0.25) : Color.primary.opacity(0.08), in: Capsule())
                        if isSafe {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                                .accessibilityHidden(true)
                        }
                        TrebenStatusView(state: state, index: state.currentPlayerIndex)
                    }
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                // The label tells that the large number is the total of this visit, not a score of the game.
                VStack(alignment: .trailing, spacing: -4) {
                    // A small label: at large text it must not take the width of the task chip.
                    Text("This Visit").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        .lineLimit(1)
                        .dynamicTypeSize(...DynamicTypeSize.xLarge)
                    Text("\(total)")
                        .font(.system(size: 76, weight: .heavy, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .contentTransition(.numericText(value: Double(total)))
                }
                // The total is the key number of the panel: the task and the lives scale down first.
                .layoutPriority(2)
            }
            VisitSlots(visit: state.currentVisit, modifier: modifier, total: "")
        }
        // A new player replaces the content with a fade: the total must not count from the previous player.
        .id(state.currentPlayerIndex)
        .transition(.opacity)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var parts = ["\(player.name), \(state.taskText)", state.livesText(state.currentPlayerIndex)]
        if state.currentVisit.count > 0 {
            parts.append("this visit " + state.currentVisit.segments.map(\.spokenName).joined(separator: ", ")
                         + ", total \(total)")
        }
        if isSafe { parts.append("safe") }
        if let title = modifier.title { parts.append("\(title) on") }
        return parts.joined(separator: ", ")
    }
}

/// The lives as hearts. A lost life is an empty heart.
struct LivesView: View {
    let lives: Int
    let maximum: Int

    var body: some View {
        HStack(spacing: 2) {
            if maximum <= 5 {
                ForEach(0..<maximum, id: \.self) { index in
                    Image(systemName: index < lives ? "heart.fill" : "heart")
                        .foregroundStyle(index < lives ? Color.red : Color.secondary)
                }
            } else {
                Image(systemName: lives > 0 ? "heart.fill" : "heart")
                    .foregroundStyle(lives > 0 ? Color.red : Color.secondary)
                Text("\(lives)").monospacedDigit()
            }
        }
        .font(.subheadline)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lives == 1 ? "1 life" : "\(lives) lives")
    }
}

/// One row for each player: lives, the last visit and its result. Players who are out are dimmed.
struct TrebenBoard: View {
    let players: [PlayerSnapshot]
    let state: TrebenState

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                ForEach(players.indices, id: \.self) { index in
                    row(index)
                }
            }
            .padding(12)
        }
    }

    private func isActive(_ index: Int) -> Bool { !state.isOver && state.currentPlayerIndex == index }

    private func row(_ index: Int) -> some View {
        let player = state.players[index]
        return HStack(spacing: 10) {
            if isActive(index) {
                Image(systemName: "play.fill").font(.caption).foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
            }
            PlayerAvatarView(player: players[index], size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(players[index].name).font(.title3.weight(.semibold)).lineLimit(1)
                Text(lastVisitText(index))
                    .font(.subheadline).monospacedDigit()
                    .foregroundStyle(player.lastResult == .lostLife ? Color.red
                                     : player.lastResult == .beat && state.isHill ? Color.primary : .secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if let place = state.place(of: index) {
                PlaceBadge(place: place)
            } else if player.isOut {
                Text("Out").font(.headline).foregroundStyle(.secondary)
            } else {
                TrebenStatusView(state: state, index: index).font(.title3)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(isActive(index) ? AnyShapeStyle(Color.accentColor.opacity(0.15)) : AnyShapeStyle(.background.secondary),
                    in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay {
            if isActive(index) {
                RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .opacity(player.isOut ? 0.5 : 1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText(index))
    }

    /// For example "Last 45 · Lost a life" or "Last 60 · T20 0 0".
    private func lastVisitText(_ index: Int) -> String {
        guard let visit = state.players[index].lastVisit else { return "No visit yet" }
        let result: String = switch state.players[index].lastResult {
        case .setTarget: "First score"
        case .beat: state.isHill ? "Beat · +1 point" : "Beat"
        case .lostLife: state.players[index].isOut ? "Out" : "Lost a life"
        case .notBeaten: "Not beaten"
        case nil: ""
        }
        return "Last \(visit.points) · \(result)"
    }

    private func accessibilityText(_ index: Int) -> String {
        var parts = [players[index].name]
        if let place = state.place(of: index) {
            parts.append("\(ordinal(place)) place")
        } else {
            parts.append(state.players[index].isOut ? "out" : state.livesText(index))
        }
        parts.append(lastVisitText(index))
        if isActive(index) { parts.append("throwing now") }
        return parts.joined(separator: ", ")
    }
}

/// The result screen of Treben: the places and the lives left.
struct TrebenResultView: View {
    let players: [PlayerSnapshot]
    let state: TrebenState
    let onUndo: () -> Void
    let onDone: () -> Void

    var body: some View {
        ResultScaffold(placements: state.placements.map { $0.map { players[$0] } }, subtitle: state.config.summary,
                       nextPlace: nil, onUndo: onUndo, onDone: onDone) {
            Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Player").gridColumnAlignment(.leading)
                    Text(state.isHill ? "Points" : "Lives")
                    if state.isHill { Text("Streak") }
                    Text("Darts")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                Divider()
                ForEach(state.placements.flatMap { $0 }, id: \.self) { index in
                    GridRow {
                        Text(players[index].name).lineLimit(1).gridColumnAlignment(.leading)
                        Text("\(state.isHill ? state.players[index].points : state.players[index].lives)")
                        if state.isHill { Text("\(state.players[index].bestStreak)") }
                        Text("\(state.players[index].darts)")
                    }
                    .font(.body.monospacedDigit())
                }
            }
        }
    }
}

#Preview("Board") {
    let darts: [Segment] = [.triple(20), .single(5), .single(1), .single(20), .single(1), .miss, .single(19)]
    let state = TrebenState.replay(config: TrebenConfig(), playerCount: 3, darts: darts)
    VStack {
        TrebenBoard(players: PreviewData.snapshots(3), state: state)
        TrebenActivePanel(player: PreviewData.snapshots(3)[2], state: state).padding()
    }
}

#Preview("King of the Hill") {
    let darts: [Segment] = [.single(20), .single(5), .miss, .single(20), .single(10), .miss, .triple(20), .miss, .miss]
    let state = TrebenState.replay(config: TrebenConfig(variant: .kingOfTheHill), playerCount: 3, darts: darts)
    VStack {
        TrebenBoard(players: PreviewData.snapshots(3), state: state)
        TrebenActivePanel(player: PreviewData.snapshots(3)[0], state: state).padding()
    }
}
