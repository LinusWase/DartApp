import Foundation

/// The summary of the session of one player on one day (A9, G2): the X01 numbers of the day, the records
/// that the session set, and the session insights.
public struct SessionSummary: Hashable, Sendable {
    public var playerID: UUID
    /// The start of the day.
    public var day: Date
    /// Completed games of the player on the day, all modes, without training (§1.8).
    public var games: Int
    /// Completed training games of the player on the day.
    public var trainingGames: Int = 0
    /// The X01 statistics of the day ("X01 combined", no legacy).
    public var x01: PlayerStats
    /// The records that the games of the day set, in date order.
    public var records: [RecordEvent]
    /// At most 3 session insights (`Insights.session`).
    public var insights: [Insight]

    /// The summaries of all players with completed games on the day of `day`, in the order of the first game
    /// of each player. `analyses` must be in date order.
    public static func calculate(day: Date, analyses: [GameAnalysis], calendar: Calendar = .current) -> [SessionSummary] {
        let start = calendar.startOfDay(for: day)
        let range = start..<calendar.date(byAdding: .day, value: 1, to: start)!
        let ofDay = analyses.filter { range.contains($0.date) }
        var playerIDs: [UUID] = []
        for game in ofDay {
            for player in game.players where !playerIDs.contains(player.playerID) { playerIDs.append(player.playerID) }
        }
        return playerIDs.map { id in
            let filter = StatsFilter(gameType: .x01Combined, period: range, playerIDs: [id])
            let records = PersonalRecords.detect(playerID: id, analyses: analyses, calendar: calendar).events
                .filter { range.contains($0.date) }
            let played = ofDay.filter { $0.player(id) != nil }
            return SessionSummary(playerID: id, day: start, games: played.filter { !$0.isTraining }.count,
                                  trainingGames: played.filter(\.isTraining).count,
                                  x01: StatsEngine.playerStats(ofDay, filter: filter)[0], records: records,
                                  insights: Insights.session(playerID: id, day: start, analyses: analyses,
                                                             calendar: calendar))
        }
    }
}

extension Insights {
    /// The session insights of each player of a game that just ended, for the result screen. The session is the
    /// day of the game; `history` are the completed games (they may already contain `game`).
    public static func session(after game: GameAnalysis, history: [GameAnalysis],
                               calendar: Calendar = .current) -> [UUID: [Insight]] {
        guard game.modeID == X01State.modeID else { return [:] }
        let analyses = (history.filter { $0.gameID != game.gameID } + [game]).sorted { $0.date < $1.date }
        var result: [UUID: [Insight]] = [:]
        for player in game.players {
            let insights = session(playerID: player.playerID, day: game.date, analyses: analyses, calendar: calendar)
            if !insights.isEmpty { result[player.playerID] = insights }
        }
        return result
    }
}
