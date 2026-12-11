import DartsCore
import SwiftUI

/// The Shanghai game: a score grid with one row for each round, and the result screen.
struct ShanghaiGameView: View {
    let session: GameSession<ShanghaiState>
    let onClose: () -> Void

    private var state: ShanghaiState { session.state }

    var body: some View {
        GameScreen(session: session, title: session.config.summary,
                   progress: "Round \(state.target) of \(state.config.rounds) · Target \(state.target)",
                   highlightedNumbers: [state.target], onClose: onClose) {
            RoundScoreBoard(players: session.players, state: state) { Text("\($0 + 1)") }
        } accessory: {
            VisitStrip(player: session.players[state.currentPlayerIndex], visit: state.currentVisit,
                       resultText: "+\(state.currentVisit.points)")
        } result: {
            ShanghaiResultView(players: session.players, state: state, onContinue: session.continuePlaying,
                              onUndo: session.undo, onDone: onClose)
        }
    }
}

/// A game with a score for each player in each round: Shanghai and Colours.
protocol RoundScoreGame: DartGame {
    /// The current round, starting at 0.
    var round: Int { get }
    var roundCount: Int { get }
    func total(of player: Int) -> Int
    func score(of player: Int, round: Int) -> Int
    /// The text of a cell of the grid. The default is the score of the round.
    func cellText(player: Int, round: Int) -> String
}

extension RoundScoreGame {
    func cellText(player: Int, round: Int) -> String { "\(score(of: player, round: round))" }
}

extension ShanghaiState: RoundScoreGame {
    var roundCount: Int { config.rounds }
    func total(of player: Int) -> Int { players[player].total }
    func score(of player: Int, round: Int) -> Int { players[player].roundScores[round] }
}

extension ColoursState: RoundScoreGame {
    var roundCount: Int { config.rounds }
    func total(of player: Int) -> Int { players[player].total }
    func score(of player: Int, round: Int) -> Int { players[player].roundScores[round] }
}

/// The score grid: totals at the top, then one row for each round. The current round is highlighted.
struct RoundScoreBoard<Game: RoundScoreGame, RoundLabel: View>: View {
    let players: [PlayerSnapshot]
    let state: Game
    /// The label of a round in the first column, for example "3".
    @ViewBuilder var roundLabel: (Int) -> RoundLabel
    /// The name of a round for VoiceOver, for example "Round 3" or "Round 3, red".
    var spokenRound: (Int) -> String = { "Round \($0 + 1)" }
    /// The title of the first column.
    var roundTitle = "Round"

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(players.count > 5 ? [.vertical, .horizontal] : .vertical) {
                Grid(horizontalSpacing: 4, verticalSpacing: 4) {
                    GridRow {
                        Text(roundTitle).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                            .lineLimit(1).minimumScaleFactor(0.5).frame(width: 52)
                        ForEach(players.indices, id: \.self) { index in
                            VStack(spacing: 2) {
                                PlayerAvatarView(player: players[index], size: 28)
                                Text(players[index].name).font(.caption.weight(.semibold)).lineLimit(1)
                                if let place = state.place(of: index) { PlaceBadge(place: place) }
                                Text("\(state.total(of: index))")
                                    .font(.title3.weight(.bold)).monospacedDigit()
                                    .contentTransition(.numericText(value: Double(state.total(of: index))))
                            }
                            .frame(minWidth: 56, maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(background(player: index, round: nil),
                                        in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .accessibilityElement(children: .combine)
                            .accessibilityLabel("\(players[index].name), total \(state.total(of: index))"
                                                + (isActive(index) ? ", throwing now" : ""))
                        }
                    }
                    ForEach(0..<state.roundCount, id: \.self) { round in
                        GridRow {
                            roundLabel(round)
                                .font(.headline.monospacedDigit())
                                .foregroundStyle(round == state.round ? Color.accentColor : .secondary)
                                .frame(width: 52, height: 34)
                            ForEach(players.indices, id: \.self) { index in
                                Text(cellText(player: index, round: round))
                                    .font(.body.monospacedDigit())
                                    .frame(minWidth: 56, maxWidth: .infinity, minHeight: 34)
                                    .background(background(player: index, round: round),
                                                in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            }
                        }
                        .id(round)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(rowLabel(round))
                    }
                }
                .padding(12)
            }
            .onAppear { proxy.scrollTo(state.round, anchor: .center) }
            .onChange(of: state.round) { _, round in
                withAnimation(.snappy) { proxy.scrollTo(round, anchor: .center) }
            }
        }
    }

    private func isActive(_ index: Int) -> Bool { !state.isOver && state.currentPlayerIndex == index }

    /// The score of a played round, empty for a future round.
    private func cellText(player: Int, round: Int) -> String {
        isPlayed(player: player, round: round) ? state.cellText(player: player, round: round) : ""
    }

    private func isPlayed(player: Int, round: Int) -> Bool {
        round < state.round || (round == state.round && player < state.currentPlayerIndex)
            || (round == state.round && player == state.currentPlayerIndex && state.currentVisit.count > 0)
    }

    private func rowLabel(_ round: Int) -> String {
        let cells = players.indices.map { index in
            "\(players[index].name) " + (isPlayed(player: index, round: round)
                ? state.cellText(player: index, round: round) : "not played")
        }
        return spokenRound(round) + (round == state.round ? ", current round" : "") + ": "
            + cells.joined(separator: ", ")
    }

    private func background(player: Int, round: Int?) -> AnyShapeStyle {
        if isActive(player) && (round == nil || round == state.round) {
            return AnyShapeStyle(Color.accentColor.opacity(0.2))
        }
        if round == state.round { return AnyShapeStyle(Color.accentColor.opacity(0.07)) }
        return AnyShapeStyle(.background.secondary)
    }
}

/// The result screen of Shanghai: totals, and the Shanghai badge for an instant win.
struct ShanghaiResultView: View {
    let players: [PlayerSnapshot]
    let state: ShanghaiState
    var onContinue: () -> Void = {}
    let onUndo: () -> Void
    let onDone: () -> Void

    var body: some View {
        ResultScaffold(placements: state.placements.map { $0.map { players[$0] } }, subtitle: state.config.summary,
                       badge: state.shanghaiPlayerIndex == nil ? nil : "Shanghai!",
                       nextPlace: state.nextPlace, onContinue: onContinue, onUndo: onUndo, onDone: onDone) {
            Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Player").gridColumnAlignment(.leading)
                    Text("Total")
                    Text("Darts")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                Divider()
                ForEach(ranking, id: \.self) { index in
                    GridRow {
                        Text(players[index].name).lineLimit(1).gridColumnAlignment(.leading)
                        Text("\(state.players[index].total)")
                        Text("\(state.players[index].darts)")
                    }
                    .font(.body.monospacedDigit())
                }
            }
        }
    }
}

extension ShanghaiResultView {
    /// The players by place (a Shanghai can win with fewer points), then the others by total.
    var ranking: [Int] {
        let placed = state.placements.flatMap { $0 }
        return placed + state.players.indices.filter { !placed.contains($0) }
            .sorted { state.players[$0].total > state.players[$1].total }
    }
}

#Preview {
    let state = ShanghaiState.replay(config: ShanghaiConfig(), playerCount: 3,
                                     darts: [.single(1), .double(1), .miss, .triple(1), .miss, .miss, .single(1)])
    RoundScoreBoard(players: PreviewData.snapshots(3), state: state) { Text("\($0 + 1)") }
}
