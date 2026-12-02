import DartsCore
import SwiftUI

/// The message after a won leg or set. It shows until the first dart of the next leg.
enum LegWonBanner {
    /// The message for the state, or `nil` when no message shows.
    static func text(for state: X01State, players: [PlayerSnapshot]) -> String? {
        guard !state.isOver, let last = state.legResults.last,
              state.players.allSatisfy({ $0.dartsThisLeg == 0 }) else { return nil }
        let unit = last.setIndex < state.setIndex ? "Set" : "Leg"
        let darts = last.winnerDarts == 1 ? "1 dart" : "\(last.winnerDarts) darts"
        return "\(unit) to \(players[last.winnerIndex].name) · \(last.checkout) checkout · \(darts)"
    }
}

#Preview {
    GameMessageView(message: GameMessage(id: -1, text: "Leg to Anna · 81 checkout · 15 darts", style: .info)).padding()
}
