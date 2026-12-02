import Foundation

/// A session of a player: all completed games of the player on one calendar day
/// (`docs/STATS_DEFINITIONS.md` §1.3). The app derives sessions and does not store them.
public struct PlayerSession: Hashable, Sendable {
    /// The start of the day in the calendar that grouped the games.
    public var day: Date
    /// The analyses of the games, in date order.
    public var games: [GameAnalysis]
}

public enum Sessions {
    /// The sessions of a player, in date order. Only the games that the player played count.
    /// `analyses` must be in date order (as `StatsEngine.analyze` returns them).
    public static func sessions(of playerID: UUID, in analyses: [GameAnalysis],
                                calendar: Calendar = .current) -> [PlayerSession] {
        var result: [PlayerSession] = []
        for game in analyses where game.player(playerID) != nil {
            let day = calendar.startOfDay(for: game.date)
            if let last = result.last, last.day == day {
                result[result.count - 1].games.append(game)
            } else {
                result.append(PlayerSession(day: day, games: [game]))
            }
        }
        return result
    }
}
