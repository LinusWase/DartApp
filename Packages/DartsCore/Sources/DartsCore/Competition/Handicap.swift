import Foundation

/// The X01 handicap (C2, `docs/STATS_DEFINITIONS.md` §3.5 `C2-HCP`). The handicap gives each player a start
/// score, so that all players need about the same number of darts for a leg.
///
/// Formula: start(i) = base × average(i) ÷ highest average, rounded to a whole number. The player with the
/// highest average starts with the base score. The averages are the 3-dart averages of the last 10 X01 sessions
/// (`recentAverage`). A player below the gate (`Gate.trendX01Darts`) has no average: then the setup has no
/// suggestion and the owner enters the start scores.
public enum Handicap {
    /// The 3-dart average of the last 10 X01 sessions, or `nil` below `Gate.trendX01Darts` darts.
    public static func recentAverage(playerID: UUID, analyses: [GameAnalysis], calendar: Calendar = .current) -> Double? {
        recentSample(playerID: playerID, analyses: analyses, calendar: calendar).average
    }

    /// The average of `recentAverage` (`nil` below the gate) with its sample size (the X01 darts), for the screen.
    public static func recentSample(playerID: UUID, analyses: [GameAnalysis],
                                    calendar: Calendar = .current) -> (average: Double?, darts: Int) {
        let x01 = analyses.filter { $0.modeID == X01State.modeID }
        var stats = PlayerStats(playerID: playerID)
        for game in Sessions.sessions(of: playerID, in: x01, calendar: calendar).suffix(10).flatMap(\.games) {
            if let player = game.player(playerID) { stats.add(player) }
        }
        let average = Gate.trendX01Darts.passes(stats.x01.darts) ? stats.threeDartAverage : nil
        return (average, stats.x01.darts)
    }

    /// The suggested start scores for `base` and the averages of the players in throw order. `nil` if a player
    /// has no average, or if an average is not above 0.
    public static func suggestedStartScores(base: Int, averages: [Double?]) -> [Int]? {
        let values = averages.compactMap { $0 }
        guard values.count == averages.count, let best = values.max(), values.allSatisfy({ $0 > 0 && $0.isFinite }) else { return nil }
        return values.map { average in
            let score = (Double(base) * average / best).rounded()
            return min(max(Int(score), X01Config.startScoreRange.lowerBound), base)
        }
    }
}
