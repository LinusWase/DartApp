import DartsCore
import Foundation

/// How the app suggests X01 checkout routes for a player. The raw value is stored in
/// `Player.checkoutStyleRaw`. Do not change raw values.
enum CheckoutStyle: String, CaseIterable, Identifiable {
    /// The standard routes for all players.
    case standard
    /// Routes from the scoring number and the doubles of the player's X01 games.
    case learned
    /// Routes from a scoring number and a favourite double that the player chose.
    case chosen

    var id: String { rawValue }

    var title: String {
        switch self {
        case .standard: "Standard"
        case .learned: "Learned"
        case .chosen: "My Choice"
        }
    }

    var detail: String {
        switch self {
        case .standard: "The standard routes, the same for all players."
        case .learned: "The app learns the number you aim at and the doubles you hit best from your X01 games. Until it has enough darts, it uses the standard routes."
        case .chosen: "Routes that set up with your number and finish on your favourite double when it is clearly better."
        }
    }
}

extension Player {
    var checkoutStyle: CheckoutStyle {
        get { CheckoutStyle(rawValue: checkoutStyleRaw) ?? .learned }
        set { checkoutStyleRaw = newValue.rawValue }
    }
}

/// The text of a double for the pickers: "D16" or "Bull".
func doubleTitle(_ number: Int) -> String { number == 25 ? "Bull" : "D\(number)" }

extension StatsStore {
    /// The checkout profile that the app learned for a player from all completed X01 games.
    /// Games of the last 90 days count two times, so that the profile follows a change of style.
    /// `nil` when there is too little data (`CheckoutProfile.learned(from:)`).
    func learnedCheckoutProfile(for playerID: UUID, now: Date = .now) -> CheckoutProfile? {
        let recent = now.addingTimeInterval(-90 * 86_400)
        var weighted = X01Counters()
        var sample = X01Counters()
        for analysis in analyses where analysis.modeID == X01State.modeID {
            guard let x01 = analysis.player(playerID)?.x01 else { continue }
            sample.add(x01)
            weighted.add(x01)
            if analysis.date >= recent { weighted.add(x01) }
        }
        // The minimum data counts each dart one time.
        return CheckoutProfile.learned(from: weighted, sample: sample)
    }

    /// The checkout profile for a player under the player's checkout style, or `nil` for the standard routes.
    func checkoutProfile(for player: PlayerSnapshot) -> CheckoutProfile? {
        switch player.checkoutStyle {
        case .standard: nil
        case .learned: learnedCheckoutProfile(for: player.id)
        case .chosen: CheckoutProfile.chosen(scoringNumber: player.scoringNumber, favouriteDouble: player.favouriteDouble)
        }
    }
}
