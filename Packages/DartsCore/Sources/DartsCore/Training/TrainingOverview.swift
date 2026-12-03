import Foundation

/// The training numbers of one player for the setup screens of the Train section: personal bests, totals,
/// the suggested target of "Beat Your Average" and the weak targets. Calculate it off the main thread.
public struct TrainingOverview: Hashable, Sendable {
    public var playerID: UUID
    /// The day key of `today`.
    public var today: Int
    /// The personal best of today's daily challenge: the best score of the same challenge ID on any day, today
    /// included (`TR-DAILY`), or `nil`.
    public var dailyBest: Int?
    /// The best score of today's daily challenge today, or `nil` before the first completed attempt.
    public var dailyToday: Int?
    /// The best score of each three-dart difficulty (`TR-3DC`).
    public var threeDartBests: [TrainingDifficulty: Int]
    /// All checkout trainer numbers of all settings (`TR-COTR`), or `nil`.
    public var checkout: TrainingCounters?
    /// The checkout trainer numbers for each dart limit and out rule.
    public var checkoutBySettings: [CheckoutTrainerSettings: TrainingCounters]
    /// All target practice darts (`TR-TPHIT`), or `nil`.
    public var targetPractice: TrainingCounters?
    /// The best "Beat Your Average" average, or `nil`.
    public var scoringBest: Double?
    /// The suggested target average (`TR-BEAT`), or `nil` below the gate.
    public var suggestedTarget: Double?
    /// The weak targets for "My Weaknesses" (all time), or empty.
    public var weakTargets: [TargetPractice.WeakTarget]
    /// The checkout range with the lowest conversion (all time), or `nil`.
    public var weakestRange: ClosedRange<Int>?
    /// The conversion of `weakestRange`, or `nil`.
    public var weakestRangeConversion: Proportion?
    /// The largest sample of the checkout ranges, for "Not enough data yet (n/gate)".
    public var largestRangeSample: Int

    /// - Parameter analyses: all completed games in date order (`StatsEngine.analyze`).
    public static func calculate(playerID: UUID, analyses: [GameAnalysis], now: Date,
                                 calendar: Calendar = .current) -> TrainingOverview {
        let today = DailyChallenge.dayKey(for: now, calendar: calendar)
        let challengeID = DailyChallenge.challenge(forDay: today).id
        var dailyBest: Int?
        var dailyToday: Int?
        for day in TrainingResults.dailyHistory(playerID: playerID, analyses: analyses) where day.challengeID == challengeID {
            let score = day.best.counters.score
            if day.day == today { dailyToday = score }
            dailyBest = max(dailyBest ?? score, score)
        }
        var bests: [TrainingDifficulty: Int] = [:]
        for difficulty in TrainingDifficulty.allCases {
            bests[difficulty] = TrainingResults.threeDartBest(difficulty, playerID: playerID, analyses: analyses)
        }
        let played = analyses.filter { $0.player(playerID) != nil }
        let zones = HotColdZones(playerID: playerID, analyses: played)
        let aiming = AimingAdvice(playerID: playerID, zones: zones, analyses: played, usualTarget: nil)
        let weakest = CheckoutTrainer.weakestRange(zones)
        return TrainingOverview(
            playerID: playerID, today: today, dailyBest: dailyBest, dailyToday: dailyToday, threeDartBests: bests,
            checkout: TrainingResults.checkoutTotals(playerID: playerID, analyses: analyses),
            checkoutBySettings: TrainingResults.checkoutTotalsBySettings(playerID: playerID, analyses: analyses),
            targetPractice: TrainingResults.targetPracticeTotals(playerID: playerID, analyses: analyses),
            scoringBest: TrainingResults.scoringBest(playerID: playerID, analyses: analyses),
            suggestedTarget: ScoringDrillConfig.suggestedTarget(playerID: playerID, analyses: analyses, calendar: calendar),
            weakTargets: TargetPractice.weakTargets(zones: zones, aiming: aiming),
            weakestRange: weakest,
            weakestRangeConversion: weakest.flatMap { range in
                HotColdZones.ranges.firstIndex(of: range).map { zones.rangeConversion[$0] }
            },
            largestRangeSample: zones.rangeConversion.map(\.attempts).max() ?? 0)
    }
}
