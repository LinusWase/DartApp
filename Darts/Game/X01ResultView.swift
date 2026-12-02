import DartsCore
import SwiftUI

/// The result screen of a finished X01 match. Undo reopens the match.
struct X01ResultView: View {
    let players: [PlayerSnapshot]
    let state: X01State
    /// The records that this game set, by player ID.
    var newRecords: [UUID: [RecordEvent]] = [:]
    /// The session insights after this game, by player ID (at most 3 for each player).
    var insights: [UUID: [Insight]] = [:]
    var onContinue: () -> Void = {}
    let onUndo: () -> Void
    let onDone: () -> Void

    var body: some View {
        ResultScaffold(placements: state.placements.map { $0.map { players[$0] } }, subtitle: state.config.summary,
                       nextPlace: state.nextPlace, onContinue: onContinue, onUndo: onUndo, onDone: onDone) {
            VStack(alignment: .leading, spacing: 16) {
                table
                if !recordRows.isEmpty { records }
                if !insightRows.isEmpty { insightsCard }
            }
        }
        .adviceSheetHost()
    }

    /// The new records of the players, in throw order.
    private var recordRows: [(player: PlayerSnapshot, record: RecordEvent)] {
        players.flatMap { player in (newRecords[player.id] ?? []).map { (player, $0) } }
    }

    private var records: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            Label("New Records", systemImage: "trophy").font(.headline).foregroundStyle(.tint)
            ForEach(recordRows.indices, id: \.self) { index in
                let row = recordRows[index]
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(row.player.name): \(RecordText.title(row.record)) \(RecordText.value(row.record))")
                        .font(.subheadline.weight(.semibold))
                    if let previous = row.record.previous {
                        Text("Before: " + RecordText.value(previous, kind: row.record.kind))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
        .accessibilityIdentifier("newRecords")
    }

    /// The session insights of the players, in throw order. The id of a row is the player and the insight type.
    private var insightRows: [(id: String, player: PlayerSnapshot, item: AdviceItem)] {
        players.flatMap { player in
            (insights[player.id] ?? []).map {
                ("\(player.id)-\($0.id)", player, AdviceText.item($0, before: "the \(Insights.sessionBeforeDays) days before"))
            }
        }
    }

    private var insightsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider()
            Label("Today's Session", systemImage: "lightbulb").font(.headline).foregroundStyle(.tint)
            ForEach(insightRows, id: \.id) { row in
                VStack(alignment: .leading, spacing: 2) {
                    if players.count > 1 {
                        Text(row.player.name).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    }
                    AdviceRow(item: row.item)
                }
            }
        }
        .accessibilityIdentifier("sessionInsights")
    }

    private var table: some View {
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

#Preview {
    let state = X01Engine.replay(config: X01Config(startScore: 101, format: MatchFormat(legs: .firstTo(1))),
                                 playerCount: 2, darts: [.triple(20), .single(1), .double(20)])
    X01ResultView(players: PreviewData.snapshots(2), state: state, onUndo: {}, onDone: {})
}

#Preview("New Records") {
    let players = PreviewData.snapshots(2)
    let state = X01Engine.replay(config: X01Config(startScore: 101, format: MatchFormat(legs: .firstTo(1))),
                                 playerCount: 2, darts: [.triple(20), .single(1), .double(20)])
    let record = RecordEvent(kind: .highestCheckout, value: 101, previous: 84, gameID: UUID(), date: .now)
    X01ResultView(players: players, state: state, newRecords: [players[0].id: [record]],
                  insights: [players[0].id: [PreviewData.insight]], onUndo: {}, onDone: {})
}
