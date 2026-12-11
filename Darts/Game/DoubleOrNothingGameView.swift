import DartsCore
import SwiftUI

/// The Double or Nothing game: a grid with the banked points of each round, the pot of the current player with the
/// Bank button above the pad, and the result screen.
struct DoubleOrNothingGameView: View {
    let session: GameSession<DoubleOrNothingState>
    let onClose: () -> Void

    private var state: DoubleOrNothingState { session.state }

    var body: some View {
        GameScreen(session: session, title: session.config.summary,
                   progress: "Round \(min(state.round, state.config.rounds - 1) + 1) of \(state.config.rounds)",
                   bustText: { "\(session.players[$0].name) loses the pot" },
                   claimText: { "\(session.players[$0].name) banks \(state.lastBanked ?? 0)" }, onClose: onClose) {
            RoundScoreBoard(players: session.players, state: state) { Text("\($0 + 1)") }
        } accessory: {
            DoubleOrNothingPanel(player: session.players[state.currentPlayerIndex], state: state, onBank: session.bank)
        } result: {
            DoubleOrNothingResultView(players: session.players, state: state, onUndo: session.undo, onDone: onClose)
        }
    }
}

extension DoubleOrNothingState: RoundScoreGame {
    var roundCount: Int { config.rounds }
    func total(of player: Int) -> Int { players[player].total }
    func score(of player: Int, round: Int) -> Int { players[player].roundScores[round] }

    /// The banked points. While the player throws: the pot, for example "Pot 40".
    func cellText(player: Int, round: Int) -> String {
        player == currentPlayerIndex && round == self.round && !isOver ? "Pot \(pot)" : "\(score(of: player, round: round))"
    }
}

extension DoubleOrNothingConfig {
    /// For example "Double or Nothing · 5 rounds".
    nonisolated var summary: String { "Double or Nothing · \(rounds == 1 ? "1 round" : "\(rounds) rounds")" }
}

/// The panel above the pad: the player, what to do next, the pot in large text, the darts of the visit and the
/// Bank button. The panel has the same height in each state, so that the pad does not move.
struct DoubleOrNothingPanel: View {
    let player: PlayerSnapshot
    let state: DoubleOrNothingState
    let onBank: () -> Void

    @Environment(\.padModifier) private var modifier

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 10) {
                PlayerAvatarView(player: player, size: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text(player.name).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(hint).font(.headline)
                        .foregroundStyle(state.canBank ? Color.accentColor : .secondary)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                Text("\(state.pot)")
                    .font(.system(size: 72, weight: .heavy, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(state.pot)))
                    .accessibilityHidden(true)
            }
            HStack(spacing: 8) {
                // The grid shows the totals, so the slots have no total text: the Bank button needs the room.
                VisitSlots(visit: state.currentVisit, modifier: modifier, total: "")
                Button(action: onBank) {
                    Label("Bank", systemImage: "banknote")
                        .font(.headline)
                        .frame(minWidth: 88, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!state.canBank)
                .accessibilityLabel(state.canBank ? "Bank \(state.pot)" : "Bank")
                .accessibilityIdentifier("Bank")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("\(player.name), pot \(state.pot). \(hint)")
    }

    /// What the player can do now.
    private var hint: String {
        state.canBank ? "Bank, or hit a double for \(state.potIfDoubled)" : "Dart 1 starts the pot"
    }
}

/// The result screen of Double or Nothing: the totals, the banks and the best bank.
struct DoubleOrNothingResultView: View {
    let players: [PlayerSnapshot]
    let state: DoubleOrNothingState
    let onUndo: () -> Void
    let onDone: () -> Void

    var body: some View {
        ResultScaffold(placements: state.placements.map { $0.map { players[$0] } }, subtitle: state.config.summary,
                       onUndo: onUndo, onDone: onDone) {
            Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Player").gridColumnAlignment(.leading)
                    Text("Total")
                    Text("Banks")
                    Text("Best")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                Divider()
                ForEach(state.placements.flatMap { $0 }, id: \.self) { index in
                    GridRow {
                        Text(players[index].name).lineLimit(1).gridColumnAlignment(.leading)
                        Text("\(state.players[index].total)")
                        Text("\(state.players[index].banks)")
                        Text("\(state.players[index].bestBank)")
                    }
                    .font(.body.monospacedDigit())
                }
            }
        }
    }
}

#Preview {
    let state = DoubleOrNothingState.replay(config: DoubleOrNothingConfig(rounds: 5), playerCount: 2,
                                            darts: [.triple(20), .single(8)], banks: [0])
    VStack {
        RoundScoreBoard(players: PreviewData.snapshots(2), state: state) { Text("\($0 + 1)") }
        DoubleOrNothingPanel(player: PreviewData.snapshots(2)[1], state: state, onBank: {}).padding()
    }
}
