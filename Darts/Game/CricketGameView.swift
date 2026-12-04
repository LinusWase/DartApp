import DartsCore
import SwiftData
import SwiftUI

/// The Cricket game: the classic marks board, the current visit and the result screen.
struct CricketGameView: View {
    let session: GameSession<CricketState>
    let onClose: () -> Void

    @Environment(StatsStore.self) private var stats
    @Environment(\.modelContext) private var context
    /// The all-time MPR of each player, for the colour of "MPR" in the columns.
    @State private var baselines: [UUID: FormBaseline] = [:]

    private var state: CricketState { session.state }

    var body: some View {
        GameScreen(session: session, title: session.config.summary, progress: progressText,
                   highlightedNumbers: openTargets, onClose: onClose) {
            // Up to 5 players, the columns fill the width. More players scroll sideways.
            ScrollView(session.players.count > 5 ? [.vertical, .horizontal] : .vertical) {
                CricketBoard(players: session.players, state: state, baselines: baselines)
                    .padding(12)
            }
            .defaultScrollAnchor(.top)
        } accessory: {
            VisitStrip(player: session.players[state.currentPlayerIndex], visit: state.currentVisit,
                       resultText: visitText)
        } result: {
            CricketResultView(players: session.players, state: state, onContinue: session.continuePlaying,
                              onUndo: session.undo, onDone: onClose)
        }
        .task(id: stats.version) {
            let ids = session.players.map(\.id)
            let history = stats.analyses
            let made = await Task.detached(priority: .userInitiated) {
                FormComparison.cricketBaselines(history, playerIDs: ids)
            }.value
            guard !Task.isCancelled else { return }
            baselines = made
        }
        .task { await stats.refreshIfNeeded(container: context.container) }
    }

    private var progressText: String {
        let round = min(state.round, (state.config.roundLimit ?? .max) - 1) + 1
        return state.config.roundLimit.map { "Round \(round) of \($0)" } ?? "Round \(round)"
    }

    private var openTargets: Set<Int> {
        Set(CricketTarget.numbers.indices.filter { !state.isDead(target: $0) }.map { CricketTarget.numbers[$0] })
    }

    private var visitText: String {
        let marks = state.currentVisit.segments.reduce(0) { $0 + CricketTarget.marks(of: $1) }
        return marks == 1 ? "1 mark" : "\(marks) marks"
    }
}

/// The marks board: one row for each target, one column for each player.
struct CricketBoard: View {
    let players: [PlayerSnapshot]
    let state: CricketState
    /// The all-time MPR of each player. Empty before the stats load.
    var baselines: [UUID: FormBaseline] = [:]

    /// The width of the target column. It grows with the text size, so that "Bull" fits.
    @ScaledMetric(relativeTo: .headline) private var targetWidth: CGFloat = 44

    var body: some View {
        Grid(horizontalSpacing: 4, verticalSpacing: 4) {
            GridRow {
                Text("").frame(width: targetWidth)
                ForEach(players.indices, id: \.self) { index in
                    VStack(spacing: 2) {
                        PlayerAvatarView(player: players[index], size: 28)
                        Text(players[index].name).font(.caption.weight(.semibold)).lineLimit(1)
                        if let place = state.place(of: index) { PlaceBadge(place: place) }
                        Text("\(state.players[index].points)")
                            .font(.title3.weight(.bold)).monospacedDigit()
                            .contentTransition(.numericText(value: Double(state.players[index].points)))
                        FormStatItem(form: mpr(index), font: .caption)
                            .minimumScaleFactor(0.7)
                    }
                    .frame(minWidth: 56, maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(columnBackground(index), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("\(players[index].name), "
                                        + (state.place(of: index).map { "\(ordinal($0)) place, " } ?? "")
                                        + "\(state.players[index].points) points"
                                        + spokenMPR(index)
                                        + (isActive(index) ? ", throwing now" : ""))
                }
            }
            ForEach(CricketTarget.numbers.indices, id: \.self) { target in
                let dead = state.isDead(target: target)
                GridRow {
                    Text(CricketTarget.numbers[target] == 25 ? "Bull" : "\(CricketTarget.numbers[target])")
                        .font(.headline.monospacedDigit())
                        .strikethrough(dead)
                        .foregroundStyle(dead ? .secondary : .primary)
                        .frame(width: targetWidth, height: 40)
                        .accessibilityLabel(targetName(target) + (dead ? ", closed by all" : ""))
                    ForEach(players.indices, id: \.self) { index in
                        let marks = state.players[index].marks[target]
                        Text(Self.symbol(marks))
                            .font(.title2.weight(.bold))
                            .foregroundStyle(marks >= 3 ? Color.accentColor : .primary)
                            .frame(minWidth: 56, maxWidth: .infinity, minHeight: 40)
                            .background(columnBackground(index), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .opacity(dead ? 0.45 : 1)
                            .accessibilityLabel("\(players[index].name), \(targetName(target)), \(Self.spoken(marks))")
                    }
                }
            }
        }
    }

    /// The MPR of the game in progress against the all-time MPR of the player.
    private func mpr(_ index: Int) -> FormValue {
        let player = state.players[index]
        return FormValue(label: "MPR", spokenName: "marks per round", value: player.marksPerRound, fractionDigits: 2,
                         gameDarts: player.darts, baseline: baselines[players[index].id],
                         threshold: FormComparison.cricketThreshold, gameGate: FormComparison.cricketGameGate)
    }

    private func spokenMPR(_ index: Int) -> String {
        let text = mpr(index).spoken
        return text.isEmpty ? "" : ", " + text
    }

    private func isActive(_ index: Int) -> Bool { !state.isOver && state.currentPlayerIndex == index }

    private func columnBackground(_ index: Int) -> AnyShapeStyle {
        isActive(index) ? AnyShapeStyle(Color.accentColor.opacity(0.16)) : AnyShapeStyle(.background.secondary)
    }

    private func targetName(_ target: Int) -> String {
        CricketTarget.numbers[target] == 25 ? "Bull" : "\(CricketTarget.numbers[target])"
    }

    /// The classic marks: "/" for 1, "X" for 2, "Ⓧ" for closed.
    static func symbol(_ marks: Int) -> String {
        switch marks {
        case 0: ""
        case 1: "/"
        case 2: "X"
        default: "Ⓧ"
        }
    }

    static func spoken(_ marks: Int) -> String {
        switch marks {
        case 0: "no marks"
        case 1: "1 mark"
        case 2: "2 marks"
        default: "closed"
        }
    }
}

/// The result screen of Cricket: points, marks and marks per round.
struct CricketResultView: View {
    let players: [PlayerSnapshot]
    let state: CricketState
    var onContinue: () -> Void = {}
    let onUndo: () -> Void
    let onDone: () -> Void

    var body: some View {
        ResultScaffold(placements: state.placements.map { $0.map { players[$0] } }, subtitle: state.config.summary,
                       nextPlace: state.nextPlace, onContinue: onContinue, onUndo: onUndo, onDone: onDone) {
            Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Player").gridColumnAlignment(.leading)
                    Text("Points")
                    Text("Marks")
                    Text("MPR")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                Divider()
                ForEach(players.indices.sorted { (state.place(of: $0) ?? 99, $0) < (state.place(of: $1) ?? 99, $1) }, id: \.self) { index in
                    let player = state.players[index]
                    GridRow {
                        Text(players[index].name).lineLimit(1).gridColumnAlignment(.leading)
                        Text("\(player.points)")
                        Text("\(player.totalMarks)")
                        Text(player.marksPerRound.map { $0.formatted(.number.precision(.fractionLength(2))) } ?? "–")
                    }
                    .font(.body.monospacedDigit())
                }
            }
        }
    }
}

#Preview {
    let state = CricketState.replay(config: CricketConfig(), playerCount: 3,
                                    darts: [.triple(20), .single(20), .double(19), .single(18), .bull, .miss])
    CricketBoard(players: PreviewData.snapshots(3), state: state).padding()
}
