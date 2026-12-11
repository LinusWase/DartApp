import DartsCore
import SwiftUI

/// The Checkout Clash game: a grid with the score left of each player in each round, the panel of the current
/// player with the checkout route above the pad, and the result screen.
struct CheckoutClashGameView: View {
    let session: GameSession<CheckoutClashState>
    let onClose: () -> Void

    private var state: CheckoutClashState { session.state }

    var body: some View {
        GameScreen(session: session, title: session.config.summary,
                   progress: "Round \(min(state.round, state.config.rounds - 1) + 1) of \(state.config.rounds)",
                   // The target of the busted visit: the bust can end the round, so `state.target` can be the next one.
                   bustText: { "\(session.players[$0].name) back to \(state.players[$0].results.last { $0 != nil }??.left ?? state.target)" },
                   persistentMessage: roundMessage, onClose: onClose) {
            RoundScoreBoard(players: session.players, state: state,
                            roundLabel: { Text("\(state.targets[$0])").lineLimit(1).minimumScaleFactor(0.6) },
                            spokenRound: { "Round \($0 + 1), target \(state.targets[$0])" },
                            roundTitle: "Target")
        } accessory: {
            CheckoutClashPanel(player: session.players[state.currentPlayerIndex], state: state)
        } result: {
            CheckoutClashResultView(players: session.players, state: state, onUndo: session.undo, onDone: onClose)
        }
    }

    /// The result of the last round, until the first dart of the next round. It comes from the state only.
    private var roundMessage: String? {
        guard !state.isOver, state.round > 0, state.currentPlayerIndex == 0, state.currentVisit.count == 0 else {
            return nil
        }
        let scorers = state.lastRoundScorers
        guard !scorers.isEmpty else { return "Round \(state.round): no point" }
        let names = scorers.map { session.players[$0].name }.formatted(.list(type: .and))
        let checkout = scorers.contains { state.players[$0].results[state.round - 1]?.isCheckout == true }
        return "Round \(state.round) to \(names)" + (checkout ? " · checkout +2" : " · +1")
    }
}

extension CheckoutClashState: RoundScoreGame {
    var roundCount: Int { config.rounds }
    func total(of player: Int) -> Int { players[player].total }
    func score(of player: Int, round: Int) -> Int { players[player].results[round]?.points ?? 0 }

    /// "Out +2" for a checkout, "12 +1" for the lowest score left, else the score left.
    /// While the player throws: the score left so far.
    func cellText(player: Int, round: Int) -> String {
        guard let result = players[player].results[round] else {
            return player == currentPlayerIndex && round == self.round ? "\(remaining)" : ""
        }
        let left = result.isCheckout ? "Out" : "\(result.left)"
        return result.points > 0 ? "\(left) +\(result.points)" : left
    }
}

extension CheckoutClashLevel {
    nonisolated var title: String {
        switch self {
        case .easy: "Easy"
        case .normal: "Normal"
        case .hard: "Hard"
        }
    }

    /// For example "Targets 61 to 100".
    nonisolated var detail: String { "Targets \(range.lowerBound) to \(range.upperBound)" }
}

/// The panel above the pad: the player, the checkout route, the score left in large text and the darts of the visit.
/// The panel has the same height in each state, so that the pad does not move.
struct CheckoutClashPanel: View {
    let player: PlayerSnapshot
    let state: CheckoutClashState

    @Environment(\.padModifier) private var modifier

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 10) {
                PlayerAvatarView(player: player, size: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text(player.name).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(routeText).font(.headline)
                        .foregroundStyle(state.checkoutRoute == nil ? .secondary : Color.accentColor)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                Text("\(state.remaining)")
                    .font(.system(size: 72, weight: .heavy, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(state.remaining)))
            }
            VisitSlots(visit: state.currentVisit, modifier: modifier,
                       total: state.currentVisit.count == 0 ? "Target \(state.target)" : "\(state.currentVisit.points)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name) throws at \(state.target), \(state.remaining) left. \(routeText)")
    }

    private var routeText: String {
        if let route = state.checkoutRoute { return "Checkout " + route.map(\.label).joined(separator: " ") }
        let darts = 3 - state.currentVisit.count
        return darts == 1 ? "No checkout with 1 dart" : "No checkout with \(darts) darts"
    }
}

/// The result screen of Checkout Clash: points and checkouts.
struct CheckoutClashResultView: View {
    let players: [PlayerSnapshot]
    let state: CheckoutClashState
    let onUndo: () -> Void
    let onDone: () -> Void

    var body: some View {
        ResultScaffold(placements: state.placements.map { $0.map { players[$0] } }, subtitle: state.config.summary,
                       onUndo: onUndo, onDone: onDone) {
            Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Player").gridColumnAlignment(.leading)
                    Text("Points")
                    Text("Checkouts")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                Divider()
                ForEach(state.placements.flatMap { $0 }, id: \.self) { index in
                    GridRow {
                        Text(players[index].name).lineLimit(1).gridColumnAlignment(.leading)
                        Text("\(state.players[index].total)")
                        Text("\(state.players[index].results.filter { $0?.isCheckout == true }.count)")
                    }
                    .font(.body.monospacedDigit())
                }
            }
        }
    }
}

#Preview {
    let state = CheckoutClashState.replay(config: CheckoutClashConfig(rounds: 5, seed: 7), playerCount: 2,
                                          darts: [.triple(20), .single(8), .miss, .single(20), .single(20)])
    VStack {
        RoundScoreBoard(players: PreviewData.snapshots(2), state: state) { Text("\(state.targets[$0])") }
        CheckoutClashPanel(player: PreviewData.snapshots(2)[1], state: state).padding()
    }
}
