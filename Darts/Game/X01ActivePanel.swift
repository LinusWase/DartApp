import DartsCore
import SwiftUI

/// What the checkout row shows for the player who throws now.
enum CheckoutHint: Equatable {
    case route([Segment])
    case noCheckout

    /// The hint for the current player, or `nil` when there is nothing to show.
    /// "No checkout" shows only at the start of a visit, for a bogey number in the checkout range.
    init?(state: X01State, planner: CheckoutPlanner? = nil) {
        guard !state.isOver else { return nil }
        let index = state.currentPlayerIndex
        if let route = state.checkoutRoute(forPlayer: index, planner: planner) {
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

/// The player who throws now, above the input pad: name, a very large remaining score that the group
/// can read from 2–3 m, the checkout route, and the darts of the current visit.
/// The panel has the same height in each state, so that the pad and the board do not move.
struct X01ActivePanel: View {
    let player: PlayerSnapshot
    let state: X01State
    /// The personal checkout routes of the player, or `nil` for the standard routes.
    var planner: CheckoutPlanner?

    @Environment(\.padModifier) private var modifier

    private var playerState: X01PlayerState { state.players[state.currentPlayerIndex] }
    private var hint: CheckoutHint? { CheckoutHint(state: state, planner: planner) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 10) {
                PlayerAvatarView(player: player, size: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text(player.name).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.6)
                    checkout
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                Text("\(playerState.remaining)")
                    .font(.system(size: 84, weight: .heavy, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(playerState.remaining)))
                    // The score is the most important number: the checkout chips scale down first.
                    .layoutPriority(2)
            }
            VisitSlots(visit: state.currentVisit, modifier: modifier,
                       total: state.currentVisit.count == 0 ? "" : "\(state.currentVisit.points)")
        }
        // A new player replaces the content with a fade: the score must not count from the previous player.
        .id(state.currentPlayerIndex)
        .transition(.opacity)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    /// The checkout route, "No checkout", or an empty line of the same height.
    @ViewBuilder private var checkout: some View {
        HStack(spacing: 5) {
            switch hint {
            case .route(let route):
                // The word "Checkout" goes first when the space is not enough, before the chips get smaller.
                ViewThatFits(in: .horizontal) {
                    routeRow(route, showsWord: true)
                    routeRow(route, showsWord: false)
                }
            case .noCheckout:
                Text("No checkout").font(.title3.weight(.semibold)).foregroundStyle(.secondary)
            case nil:
                Text(" ").font(.title3.weight(.bold)).padding(.vertical, 1).accessibilityHidden(true)
            }
        }
        .minimumScaleFactor(0.5)
    }

    /// A checkered flag and outlined chips: the route is a suggestion, not darts of the visit.
    private func routeRow(_ route: [Segment], showsWord: Bool) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "flag.checkered")
                .font(.headline).foregroundStyle(.secondary)
                .accessibilityHidden(true)
            if showsWord {
                Text("Checkout").font(.headline).foregroundStyle(.secondary).lineLimit(1)
            }
            ForEach(Array(route.enumerated()), id: \.offset) { _, segment in
                Text(segment.label)
                    .font(.title3.weight(.bold)).monospacedDigit()
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 1)
                    .overlay(Capsule().strokeBorder(Color.accentColor, lineWidth: 2))
            }
        }
    }

    private var accessibilityText: String {
        var text = "\(player.name), \(playerState.remaining) remaining"
        switch hint {
        case .route(let route): text += ", checkout " + route.map(\.spokenName).joined(separator: ", ")
        case .noCheckout: text += ", no checkout"
        case nil: break
        }
        let visit = state.currentVisit
        if visit.count > 0 {
            text += ", this visit " + visit.segments.map(\.spokenName).joined(separator: ", ") + ", \(visit.points) points"
        }
        if let title = modifier.title { text += ", \(title) on" }
        return text
    }
}

/// The three dart slots of a visit, the DOUBLE or TRIPLE label and the visit result.
struct VisitSlots: View {
    let visit: Visit
    var modifier: InputPadView.Modifier = .single
    let total: String
    /// For each dart, true when it hit the target (Klockan). A hit has a green slot with a check mark.
    var hits: [Bool] = []

    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<3, id: \.self) { slot in
                DartSlot(segment: visit[slot], isHit: hits.indices.contains(slot) && hits[slot])
                    .frame(width: 52, height: 30)
            }
            if let title = modifier.title {
                Text(title.uppercased())
                    .font(.caption.weight(.heavy))
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .foregroundStyle(.white)
                    .background(modifier == .double ? Color.orange : Color.purple, in: Capsule())
                    .transition(.opacity)
            }
            Spacer(minLength: 4)
            Text(total)
                .font(.title3.weight(.bold)).monospacedDigit()
                .lineLimit(1)
        }
        .animation(.easeInOut(duration: 0.12), value: modifier)
    }
}

/// One dart of a visit: the label, or "–" for a dart that is not thrown. A hit is green with a check mark.
struct DartSlot: View {
    let segment: Segment?
    var isHit = false
    var font: Font = .headline

    var body: some View {
        Text(segment?.label ?? "–").font(font).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.5)
            .padding(.horizontal, 3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // A fixed size in the corner: the check mark never takes width from the label.
            .overlay(alignment: .topLeading) {
                if isHit {
                    Image(systemName: "checkmark").font(.system(size: 8, weight: .heavy))
                        .padding(3).accessibilityHidden(true)
                }
            }
        .foregroundStyle(isHit ? Color.goodText : Color.primary)
        .background(isHit ? AnyShapeStyle(Color.green.opacity(0.28)) : AnyShapeStyle(.fill.tertiary),
                    in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }
}

extension Color {
    /// Green text with enough contrast (a hit, a better value): dark green in light mode, light green in dark mode.
    /// The system green is too light for text on white.
    static let goodText = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.62, green: 0.95, blue: 0.66, alpha: 1)
        : UIColor(red: 0.05, green: 0.38, blue: 0.12, alpha: 1) })

    /// Red text with enough contrast (a bust, a worse value). The system red is too light for small text on white.
    static let badText = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 1.0, green: 0.56, blue: 0.54, alpha: 1)
        : UIColor(red: 0.70, green: 0.07, blue: 0.07, alpha: 1) })

    /// The text of a double dart: the orange of the DOUBLE key, dark enough to read.
    static let doubleText = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 1.0, green: 0.72, blue: 0.42, alpha: 1)
        : UIColor(red: 0.54, green: 0.24, blue: 0.0, alpha: 1) })

    /// The text of a triple dart: the purple of the TRIPLE key, dark enough to read.
    static let tripleText = Color(UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.86, green: 0.70, blue: 1.0, alpha: 1)
        : UIColor(red: 0.45, green: 0.18, blue: 0.66, alpha: 1) })
}

#Preview {
    let state = X01Engine.replay(config: X01Config(startScore: 101), playerCount: 2, darts: [.triple(20)])
    X01ActivePanel(player: PreviewData.snapshots(1)[0], state: state)
        .environment(\.padModifier, .double)
        .padding()
}
