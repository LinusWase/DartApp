import Foundation

/// The statistics for a filter: one `PlayerStats` for each selected player, and chart data.
/// Only completed games are input. Call the functions off the main thread for large data.
public enum StatsEngine {
    /// Analyses all games. Games with an unknown mode or a bad configuration are left out.
    public static func analyze(_ inputs: [StatsGameInput]) -> [GameAnalysis] {
        inputs.compactMap(GameAnalysis.analyze).sorted { $0.date < $1.date }
    }

    /// The analyses that match the game type and the period of the filter.
    public static func filtered(_ analyses: [GameAnalysis], by filter: StatsFilter) -> [GameAnalysis] {
        analyses.filter(filter.includes)
    }

    /// The statistics of each player of the filter, in the order of the filter.
    /// `legacy` (imported old-app stats by player) is added only when the filter allows it (SPEC §7.4).
    public static func playerStats(_ analyses: [GameAnalysis], filter: StatsFilter,
                                   legacy: [UUID: LegacyStats] = [:]) -> [PlayerStats] {
        let games = filtered(analyses, by: filter)
        return filter.playerIDs.map { id in
            var stats = PlayerStats(playerID: id)
            for game in games {
                if let player = game.player(id) { stats.add(player) }
            }
            if filter.allowsLegacy, let baseline = legacy[id] { stats.add(legacy: baseline) }
            return stats
        }
    }

    /// The statistics of all players who played a game of the filter or have legacy stats that apply
    /// (the player list of the filter is not used). For the leaderboards: training games are left out (§1.8).
    public static func allPlayerStats(_ analyses: [GameAnalysis], filter: StatsFilter,
                                      legacy: [UUID: LegacyStats] = [:]) -> [PlayerStats] {
        var byID: [UUID: PlayerStats] = [:]
        for game in filtered(analyses, by: filter) where !game.isTraining {
            for player in game.players {
                byID[player.playerID, default: PlayerStats(playerID: player.playerID)].add(player)
            }
        }
        if filter.allowsLegacy {
            for (id, baseline) in legacy {
                byID[id, default: PlayerStats(playerID: id)].add(legacy: baseline)
            }
        }
        return Array(byID.values)
    }

    /// The head-to-head records of a player against each opponent in the filtered games.
    /// The better place wins. A player without a place ranks after all players with a place.
    /// The X01 numbers (legs, average, checkout, 180s) come only from games of 2 players, because in a larger game
    /// the counters of a player are not against one opponent. Training games and co-operative games never count.
    public static func headToHead(_ analyses: [GameAnalysis], playerID: UUID, filter: StatsFilter) -> [HeadToHead] {
        var records: [UUID: HeadToHead] = [:]
        // Date order, so that the recent form is the last results.
        for game in filtered(analyses, by: filter).sorted(by: { $0.date < $1.date }) where !game.isTraining && !game.isCoop {
            guard let me = game.player(playerID) else { continue }
            for opponent in game.players where opponent.playerID != playerID {
                var record = records[opponent.playerID, default: HeadToHead(opponentID: opponent.playerID)]
                record.games += 1
                let mine = me.place ?? Int.max
                let theirs = opponent.place ?? Int.max
                if mine < theirs {
                    record.wins += 1
                    record.results.append(.win)
                } else if mine > theirs {
                    record.losses += 1
                    record.results.append(.loss)
                } else {
                    record.draws += 1
                    record.results.append(.draw)
                }
                if game.players.count == 2, let x01 = me.x01, let other = opponent.x01 {
                    record.x01.add(x01)
                    record.opponentX01.add(other)
                    record.legsWon += x01.legsWon
                    record.legsLost += other.legsWon
                }
                records[opponent.playerID] = record
            }
        }
        return records.values.sorted { $0.games > $1.games }
    }

    // MARK: - Average over time

    /// The grouping of the average-over-time chart.
    public enum Granularity: String, Hashable, Sendable, CaseIterable {
        case game, week, month
    }

    /// One point of the average-over-time chart.
    public struct TimelinePoint: Hashable, Sendable {
        public var playerID: UUID
        /// The date of the game, or the start of the week or month.
        public var date: Date
        public var value: Double
        public var games: Int
    }

    /// The value of the chart for a mode: X01 3-dart average, Cricket MPR, Shanghai score,
    /// Klockan darts to finish, Treben visit average, Colours points per round, Showdown darts to finish, Checkout Clash checkout %,
    /// Dart Cartographer wedges per game, Heist lock hit %, Double or Nothing points per round. `nil` for all modes together.
    public static func timeline(_ analyses: [GameAnalysis], filter: StatsFilter, granularity: Granularity,
                                calendar: Calendar = .current) -> [TimelinePoint] {
        guard filter.gameType.modeID != nil else { return [] }
        let games = filtered(analyses, by: filter)
        var points: [TimelinePoint] = []
        for id in filter.playerIDs {
            // Group the games of the player into buckets, and add the counters of each bucket.
            var buckets: [(date: Date, stats: PlayerStats)] = []
            for game in games {
                guard let player = game.player(id) else { continue }
                let date: Date = switch granularity {
                case .game: game.date
                case .week: calendar.dateInterval(of: .weekOfYear, for: game.date)?.start ?? game.date
                case .month: calendar.dateInterval(of: .month, for: game.date)?.start ?? game.date
                }
                if granularity != .game, let last = buckets.last, last.date == date {
                    buckets[buckets.count - 1].stats.add(player)
                } else {
                    var stats = PlayerStats(playerID: id)
                    stats.add(player)
                    buckets.append((date, stats))
                }
            }
            for bucket in buckets {
                if let value = timelineValue(bucket.stats, modeID: filter.gameType.modeID!) {
                    points.append(TimelinePoint(playerID: id, date: bucket.date, value: value,
                                                games: bucket.stats.gamesPlayed))
                }
            }
        }
        return points
    }

    private static func timelineValue(_ stats: PlayerStats, modeID: String) -> Double? {
        switch modeID {
        case X01State.modeID: stats.threeDartAverage
        case CricketState.modeID: stats.marksPerRound
        case ShanghaiState.modeID: stats.shanghaiAverageScore
        case KlockanState.modeID: stats.klockanAverageDarts
        case TrebenState.modeID: stats.trebenVisitAverage
        case ColoursState.modeID: stats.coloursPointsPerRound
        case ShowdownState.modeID: stats.showdownAverageDarts
        case CheckoutClashState.modeID: stats.clashCheckoutPercentage
        case CartographerState.modeID: stats.cartographerWedgesPerGame
        case HeistState.modeID: stats.heistHitPercentage
        case DoubleOrNothingState.modeID: stats.doubleOrNothingPointsPerRound
        default: nil
        }
    }
}
