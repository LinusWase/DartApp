import DartsCore
import SwiftUI

/// A short message after a won leg or set. It shows until the first dart of the next leg.
struct LegWonBanner: View {
    let text: String

    /// The message for the state, or `nil` when no banner shows.
    static func text(for state: X01State, players: [PlayerSnapshot]) -> String? {
        guard !state.isOver, let last = state.legResults.last,
              state.players.allSatisfy({ $0.dartsThisLeg == 0 }) else { return nil }
        let unit = last.setIndex < state.setIndex ? "Set" : "Leg"
        let darts = last.winnerDarts == 1 ? "1 dart" : "\(last.winnerDarts) darts"
        return "\(unit) to \(players[last.winnerIndex].name) · \(last.checkout) checkout · \(darts)"
    }

    var body: some View {
        Label(text, systemImage: "flag.checkered")
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity)
            .background(Color.accentColor.opacity(0.15), in: Capsule())
            .accessibilityElement(children: .combine)
    }
}

#Preview {
    LegWonBanner(text: "Leg to Anna · 81 checkout · 15 darts").padding()
}
