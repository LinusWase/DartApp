import Foundation

/// Everything that the player profile shows for one player and one period (A1, A4–A7).
/// The app calculates it off the main thread; the views only show it.
public struct PlayerProfileReport: Sendable {
    public var playerID: UUID
    public var period: ProfilePeriod
    /// The date ranges of the period (`nil` for all time) and of the previous period.
    public var range: Range<Date>?
    public var previousRange: Range<Date>?
    /// Completed games of the player in the period, all modes, without training (§1.8).
    public var games: Int
    /// The X01 statistics of the period ("X01 combined"). Legacy only for all time with the switch on.
    public var x01: PlayerStats
    /// The X01 statistics of the previous period, or `nil` (all time, or no previous period).
    public var previousX01: PlayerStats?
    /// `X01-TREND` of the key numbers; `nil` below the gate.
    public var averageTrend: Trend?
    public var checkoutTrend: Trend?
    public var doubleTrend: Trend?
    public var consistency: Consistency
    /// The heatmap data of the period, all modes. Legacy counts only for all time with the switch on.
    public var board: BoardData
    public var zones: HotColdZones
    /// Accuracy with the usual scoring target, or `nil` when the player did not set one.
    public var assumed: AssumedAccuracy?
    /// The current records of the player (all time, never legacy).
    public var records: [RecordEvent]
    /// At most 3 weaknesses of the period (A3, `Insights.profile`).
    public var insights: [Insight]
    /// The aiming recommendations of the period (A2).
    public var aiming: AimingAdvice

    /// Calculates the report.
    /// - Parameters:
    ///   - analyses: all analyses in date order (`StatsEngine.analyze`).
    ///   - legacy: the imported old-app stats of the player, already `nil` when the switch is off.
    ///   - usualTarget: the usual scoring target of the player, or `nil`.
    public static func calculate(analyses: [GameAnalysis], playerID: UUID, period: ProfilePeriod, now: Date,
                                 calendar: Calendar = .current, legacy: LegacyStats? = nil,
                                 usualTarget: Segment? = nil) -> PlayerProfileReport {
        let sessions = Sessions.sessions(of: playerID, in: analyses, calendar: calendar)
        let ranges = period.ranges(sessionDays: sessions.map(\.day), now: now, calendar: calendar)
        let legacyByPlayer = legacy.map { [playerID: $0] } ?? [:]

        func stats(_ type: StatsGameType, _ range: Range<Date>?) -> PlayerStats {
            StatsEngine.playerStats(analyses, filter: StatsFilter(gameType: type, period: range, playerIDs: [playerID]),
                                    legacy: legacyByPlayer)[0]
        }
        func games(_ range: Range<Date>?, mode: String? = nil) -> [GameAnalysis] {
            analyses.filter { game in
                game.player(playerID) != nil && (range?.contains(game.date) ?? true)
                    && (mode.map { $0 == game.modeID } ?? true)
            }
        }

        let x01 = stats(.x01Combined, ranges.current)
        let previous = ranges.previous.map { stats(.x01Combined, $0) }
        let gate = Gate.trendX01Darts
        func trend(_ value: (PlayerStats) -> Double?) -> Trend? {
            guard let previous else { return nil }
            return Trend(current: value(x01), previous: value(previous), currentSample: x01.darts - x01.legacyDarts,
                         previousSample: previous.darts, gate: gate)
        }
        // The checkout % needs enough darts at a finish in both periods, not only enough darts.
        let checkoutAttempts = Gate.checkoutTrendAttempts
        let checkoutTrend = previous.flatMap { previous in
            checkoutAttempts.passes(x01.x01.finishDarts) && checkoutAttempts.passes(previous.x01.finishDarts)
                ? trend(\.checkoutPercentage) : nil
        }
        let periodGames = games(ranges.current)
        let x01Games = periodGames.filter { $0.modeID == X01State.modeID }
        let all = stats(.all, ranges.current)
        // All modes: the known doubles come from Klockan. Only X01 games have X01 visits.
        let zones = HotColdZones(playerID: playerID, analyses: periodGames)

        return PlayerProfileReport(
            playerID: playerID, period: period, range: ranges.current, previousRange: ranges.previous,
            games: periodGames.filter { !$0.isTraining }.count, x01: x01, previousX01: previous,
            averageTrend: trend(\.threeDartAverage), checkoutTrend: checkoutTrend,
            doubleTrend: trend(\.doublePercentage),
            consistency: Consistency(visits: x01Games.compactMap { $0.player(playerID) }.flatMap(\.x01Visits)),
            board: BoardData(stats: all, analyses: periodGames),
            zones: zones,
            assumed: usualTarget.flatMap { AssumedAccuracy(target: $0, playerID: playerID, analyses: x01Games) },
            records: PersonalRecords.detect(playerID: playerID, analyses: analyses, calendar: calendar).current,
            insights: Insights.profile(playerID: playerID, analyses: analyses, range: ranges.current, calendar: calendar),
            aiming: AimingAdvice(playerID: playerID, zones: zones, analyses: periodGames, usualTarget: usualTarget))
    }
}
