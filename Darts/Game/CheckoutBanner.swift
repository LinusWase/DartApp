import DartsCore
import SwiftUI

/// What the checkout banner shows for the player who throws now.
enum CheckoutHint: Equatable {
    case route([Segment])
    case noCheckout

    /// The hint for the current player, or `nil` when there is nothing to show.
    /// "No checkout" shows only at the start of a visit, for a bogey number in the checkout range.
    init?(state: X01State) {
        guard !state.isOver else { return nil }
        let index = state.currentPlayerIndex
        if let route = state.checkoutRoute(forPlayer: index) {
            self = .route(route)
            return
        }
        let player = state.players[index]
        let maximum = state.config.outRule == .double ? 170 : CheckoutCalculator.maximumScore
        guard player.hasOpened, state.currentVisit.count == 0, player.remaining <= maximum,
              CheckoutCalculator.route(remaining: player.remaining, dartsLeft: 3, outRule: state.config.outRule) == nil
        else { return nil }
        self = .noCheckout
    }
}

/// The checkout route of the player who throws now. It shows above the input pad.
struct CheckoutBanner: View {
    let playerName: String
    let hint: CheckoutHint

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "scope")
                .font(.title3.weight(.semibold))
                .foregroundStyle(Color.accentColor)
            VStack(alignment: .leading, spacing: 2) {
                Text(playerName).font(.caption.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
                switch hint {
                case .route(let route):
                    HStack(spacing: 6) {
                        ForEach(Array(route.enumerated()), id: \.offset) { _, segment in
                            Text(segment.label)
                                .font(.title3.weight(.bold)).monospacedDigit()
                                .padding(.horizontal, 10)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.18), in: Capsule())
                        }
                    }
                case .noCheckout:
                    Text("No checkout").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        switch hint {
        case .route(let route): "Checkout for \(playerName): " + route.map(\.spokenName).joined(separator: ", ")
        case .noCheckout: "No checkout for \(playerName)"
        }
    }
}

#Preview {
    VStack {
        CheckoutBanner(playerName: "Linus", hint: .route([.triple(20), .single(1), .double(20)]))
        CheckoutBanner(playerName: "Pontus", hint: .noCheckout)
    }
    .padding()
}
