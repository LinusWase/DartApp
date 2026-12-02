import DartsCore
import SwiftUI

/// The result screen of a finished X01 match. Undo reopens the match.
struct X01ResultView: View {
    let players: [PlayerSnapshot]
    let state: X01State
    var onContinue: () -> Void = {}
    let onUndo: () -> Void
    let onDone: () -> Void

    var body: some View {
        ResultScaffold(placements: state.placements.map { $0.map { players[$0] } }, subtitle: state.config.summary,
                       nextPlace: state.nextPlace, onContinue: onContinue, onUndo: onUndo, onDone: onDone) {
            Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Player").gridColumnAlignment(.leading)
                    if state.config.format.sets != nil { Text("Sets") }
                    Text("Legs")
                    Text("Avg")
                    Text("Best leg")
                    Text("High out")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                Divider()
                ForEach(players.indices.sorted { (state.place(of: $0) ?? 99, $0) < (state.place(of: $1) ?? 99, $1) }, id: \.self) { index in
                    let player = state.players[index]
                    let won = state.legResults.filter { $0.winnerIndex == index }
                    GridRow {
                        Text(players[index].name).lineLimit(1).gridColumnAlignment(.leading)
                        if state.config.format.sets != nil { Text("\(player.setsWon)") }
                        Text("\(player.totalLegsWon)")
                        Text(player.threeDartAverage?.formatted(.number.precision(.fractionLength(1))) ?? "–")
                        Text(won.map(\.winnerDarts).min().map { "\($0)" } ?? "–")
                        Text(won.map(\.checkout).max().map { "\($0)" } ?? "–")
                    }
                    .font(.body.monospacedDigit())
                }
            }
        }
    }
}

#Preview {
    let state = X01Engine.replay(config: X01Config(startScore: 101, format: MatchFormat(legs: .firstTo(1))),
                                 playerCount: 2, darts: [.triple(20), .single(1), .double(20)])
    X01ResultView(players: PreviewData.snapshots(2), state: state, onUndo: {}, onDone: {})
}
