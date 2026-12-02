import DartsCore
import SwiftUI

/// The avatar colours. The raw value is stored in `Player.colorName`. Do not change raw values.
enum PlayerColor: String, CaseIterable, Identifiable {
    case red, orange, yellow, green, mint, teal, cyan, blue, indigo, purple, pink, brown

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .red: .red
        case .orange: .orange
        case .yellow: .yellow
        case .green: .green
        case .mint: .mint
        case .teal: .teal
        case .cyan: .cyan
        case .blue: .blue
        case .indigo: .indigo
        case .purple: .purple
        case .pink: .pink
        case .brown: .brown
        }
    }

    var title: String { rawValue.capitalized }

    /// True for the light colours, which need dark initials for enough contrast.
    /// White text reaches 4.5:1 only on the dark colours.
    var needsDarkText: Bool {
        switch self {
        case .orange, .yellow, .green, .mint, .teal, .cyan, .pink: true
        case .red, .blue, .indigo, .purple, .brown: false
        }
    }

    static func named(_ name: String) -> PlayerColor { PlayerColor(rawValue: name) ?? .blue }
}

/// The data that an avatar needs. Views use this snapshot, so they do not depend on the model object.
struct PlayerSnapshot: Identifiable, Hashable {
    var id: UUID
    var name: String
    var colorName: String
    var emoji: String?
    var checkoutStyle = CheckoutStyle.learned
    var scoringNumber = 20
    var favouriteDouble: Int?
    /// The usual scoring target (`Player.usualScoringTargetCode`), or `nil`.
    var usualScoringTarget: Segment?

    init(id: UUID, name: String, colorName: String, emoji: String?) {
        self.id = id
        self.name = name
        self.colorName = colorName
        self.emoji = emoji
    }

    init(_ player: Player) {
        self.init(id: player.id, name: player.name, colorName: player.colorName, emoji: player.emoji)
        checkoutStyle = player.checkoutStyle
        scoringNumber = player.scoringNumber
        favouriteDouble = player.favouriteDouble
        usualScoringTarget = player.usualScoringTargetCode.flatMap(Segment.init(code:))
    }

    /// A placeholder for a player that is not in the store.
    static func unknown(id: UUID) -> PlayerSnapshot {
        PlayerSnapshot(id: id, name: "Unknown player", colorName: PlayerColor.brown.rawValue, emoji: nil)
    }

    var initials: String {
        let words = name.split(separator: " ").prefix(2)
        let letters = words.compactMap(\.first).map(String.init).joined()
        return letters.isEmpty ? "?" : letters.uppercased()
    }
}

/// A round avatar with the emoji, or the initials, of a player.
struct PlayerAvatarView: View {
    let player: PlayerSnapshot
    var size: CGFloat = 36

    var body: some View {
        let color = PlayerColor.named(player.colorName)
        let tint = color.color
        ZStack {
            Circle().fill(tint.gradient)
            if let emoji = player.emoji, !emoji.isEmpty {
                Text(emoji).font(.system(size: size * 0.55))
            } else {
                Text(player.initials)
                    .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
                    .foregroundStyle(color.needsDarkText ? Color.black.opacity(0.8) : Color.white)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

#Preview {
    HStack {
        PlayerAvatarView(player: PlayerSnapshot(id: UUID(), name: "Anna Berg", colorName: "green", emoji: nil))
        PlayerAvatarView(player: PlayerSnapshot(id: UUID(), name: "Erik", colorName: "orange", emoji: "🦊"), size: 56)
    }
}
