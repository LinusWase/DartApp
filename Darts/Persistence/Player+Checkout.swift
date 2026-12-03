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

/// What the checkout planner of a player needs, as plain values. The app makes it on the main thread and
/// resolves it off the main thread, because the learned profile reads all analyses.
nonisolated enum CheckoutProfileRequest: Sendable, Hashable {
    case standard
    case learned(playerID: UUID, usualScoringTarget: Segment?)
    case chosen(CheckoutProfile)

    /// The profile, or `nil` for the standard routes. `analyses` are all analyses of the store.
    func resolve(analyses: [GameAnalysis], now: Date = .now) -> CheckoutProfile? {
        switch self {
        case .standard: nil
        case .learned(let playerID, let usualScoringTarget):
            CheckoutProfile.learned(playerID: playerID, analyses: analyses, now: now,
                                    usualScoringTarget: usualScoringTarget)
        case .chosen(let profile): profile
        }
    }

    /// The checkout planner, or `nil` for the standard routes. "Learned" also gets the personal finish
    /// probability model (E2), which can replace a standard route.
    func planner(outRule: OutRule, analyses: [GameAnalysis], now: Date = .now) -> CheckoutPlanner? {
        let profile = resolve(analyses: analyses, now: now)
        guard case .learned(let playerID, _) = self else {
            return profile.map { CheckoutPlanner(outRule: outRule, profile: $0) }
        }
        let model = SegmentModel.learned(playerID: playerID, analyses: analyses)
        return CheckoutPlanner(outRule: outRule, profile: profile, finish: FinishPlanner(outRule: outRule, model: model))
    }
}

extension PlayerSnapshot {
    /// The checkout profile request under the player's checkout style.
    var checkoutProfileRequest: CheckoutProfileRequest {
        switch checkoutStyle {
        case .standard: .standard
        case .learned: .learned(playerID: id, usualScoringTarget: usualScoringTarget)
        case .chosen: .chosen(CheckoutProfile.chosen(scoringNumber: scoringNumber, favouriteDouble: favouriteDouble))
        }
    }
}
