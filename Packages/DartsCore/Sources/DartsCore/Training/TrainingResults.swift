import Foundation

/// The mode IDs of the training games.
public enum TrainingModes {
    public static let ids: Set<String> = [DrillState.modeID, CheckoutTrainerState.modeID, ScoringDrillState.modeID]
}

/// The dart limit and the out rule of a checkout trainer session.
public struct CheckoutTrainerSettings: Hashable, Sendable {
    public var dartLimit: Int
    public var outRule: OutRule

    public init(dartLimit: Int, outRule: OutRule) {
        self.dartLimit = dartLimit
        self.outRule = outRule
    }
}

/// The training that a training game belongs to. The personal bests group by this value.
public enum TrainingMode: Hashable, Sendable {
    /// B1: the daily challenge of a day key.
    case daily(challengeID: String, day: Int)
    /// B2: target practice.
    case targetPractice
    /// B5: the three-dart challenge of a difficulty.
    case threeDart(TrainingDifficulty)
    /// B3: the checkout trainer. `difficulty` is `nil` for "My weakest range".
    case checkout(difficulty: TrainingDifficulty?, dartLimit: Int, outRule: OutRule)
    /// B4: beat your average.
    case scoring(targetAverage: Double)
}

/// The result of one player in one training game (`TR-*`, `docs/STATS_DEFINITIONS.md` §3.5).
public struct TrainingCounters: Hashable, Sendable {
    public var mode: TrainingMode
    /// Drill: the `TR-SCORE` sum. Scoring drill: the points. Checkout trainer: the numbers finished.
    public var score = 0
    public var darts = 0
    /// Drill: darts that hit the target segment.
    public var exactHits = 0
    /// Checkout trainer: the result of each number.
    public var attempts: [CheckoutAttempt] = []

    public init(mode: TrainingMode) {
        self.mode = mode
    }

    /// Adds the counts of another result. The mode stays.
    public mutating func add(_ other: TrainingCounters) {
        score += other.score
        darts += other.darts
        exactHits += other.exactHits
        attempts += other.attempts
    }

    /// Drill: `TR-TPHIT`, darts that hit the target segment of all darts.
    public var hitRate: Proportion { Proportion(successes: exactHits, attempts: darts) }

    /// Scoring drill: the 3-dart average, or `nil` without darts.
    public var average: Double? { darts == 0 ? nil : Double(score) / Double(darts) * 3 }

    /// Checkout trainer: `TR-COTR`, numbers finished of numbers attempted.
    public var conversion: Proportion {
        Proportion(successes: attempts.filter(\.finished).count, attempts: attempts.count)
    }

    /// Checkout trainer: the mean darts of the finished numbers, or `nil`.
    public var dartsPerFinish: Double? {
        let finished = attempts.filter(\.finished)
        return finished.isEmpty ? nil : Double(finished.map(\.darts).reduce(0, +)) / Double(finished.count)
    }

    /// Scoring drill: true when the average is at least the target.
    public var isTargetBeaten: Bool {
        guard case .scoring(let target) = mode, let average else { return false }
        return average >= target
    }
}

/// One completed training game of a player, for the history and the personal bests.
public struct TrainingResult: Hashable, Sendable {
    public var gameID: UUID
    public var date: Date
    public var counters: TrainingCounters
}

/// The training history and the personal bests of a player. Derived from the completed games, never stored.
public enum TrainingResults {
    /// The training results of the player in date order. `matching` selects the modes.
    public static func results(playerID: UUID, analyses: [GameAnalysis],
                               matching: (TrainingMode) -> Bool = { _ in true }) -> [TrainingResult] {
        analyses.compactMap { game in
            guard game.isTraining, let counters = game.player(playerID)?.training, matching(counters.mode)
            else { return nil }
            return TrainingResult(gameID: game.gameID, date: game.date, counters: counters)
        }
    }

    /// One daily challenge day: the best completed attempt of the day.
    public struct DailyDay: Hashable, Sendable {
        public var day: Int
        public var challengeID: String
        public var best: TrainingResult
        public var attempts: Int
    }

    /// The daily challenge days of the player, newest first (`TR-DAILY`).
    public static func dailyHistory(playerID: UUID, analyses: [GameAnalysis]) -> [DailyDay] {
        var days: [Int: DailyDay] = [:]
        for result in results(playerID: playerID, analyses: analyses) {
            guard case .daily(let id, let day) = result.counters.mode else { continue }
            if var entry = days[day] {
                entry.attempts += 1
                if result.counters.score > entry.best.counters.score { entry.best = result }
                days[day] = entry
            } else {
                days[day] = DailyDay(day: day, challengeID: id, best: result, attempts: 1)
            }
        }
        return days.values.sorted { $0.day > $1.day }
    }

    /// The personal best of a daily challenge: the highest score of the same challenge ID, or `nil`.
    public static func dailyBest(challengeID: String, playerID: UUID, analyses: [GameAnalysis]) -> Int? {
        results(playerID: playerID, analyses: analyses) { mode in
            if case .daily(let id, _) = mode { id == challengeID } else { false }
        }.map(\.counters.score).max()
    }

    /// The personal best of a three-dart challenge difficulty (`TR-3DC`), or `nil`.
    public static func threeDartBest(_ difficulty: TrainingDifficulty, playerID: UUID, analyses: [GameAnalysis]) -> Int? {
        results(playerID: playerID, analyses: analyses) { $0 == .threeDart(difficulty) }.map(\.counters.score).max()
    }

    /// The best scoring drill average (`TR-BEAT`), or `nil`.
    public static func scoringBest(playerID: UUID, analyses: [GameAnalysis]) -> Double? {
        results(playerID: playerID, analyses: analyses) { if case .scoring = $0 { true } else { false } }
            .compactMap(\.counters.average).max()
    }

    /// The checkout trainer numbers of the player for each dart limit and out rule (`TR-COTR`). A finish with a
    /// limit of 9 darts is not comparable with a finish with a limit of 3 darts.
    public static func checkoutTotalsBySettings(playerID: UUID, analyses: [GameAnalysis])
        -> [CheckoutTrainerSettings: TrainingCounters] {
        var totals: [CheckoutTrainerSettings: TrainingCounters] = [:]
        for result in results(playerID: playerID, analyses: analyses) {
            guard case .checkout(_, let limit, let rule) = result.counters.mode else { continue }
            let key = CheckoutTrainerSettings(dartLimit: limit, outRule: rule)
            totals[key, default: TrainingCounters(mode: result.counters.mode)].add(result.counters)
        }
        return totals
    }

    /// All checkout trainer numbers of the player, all settings together (`TR-COTR`): the conversion and the
    /// darts per finish.
    public static func checkoutTotals(playerID: UUID, analyses: [GameAnalysis]) -> TrainingCounters? {
        let all = results(playerID: playerID, analyses: analyses) { if case .checkout = $0 { true } else { false } }
        guard let first = all.first else { return nil }
        var total = TrainingCounters(mode: first.counters.mode)
        for result in all { total.add(result.counters) }
        return total
    }

    /// All target practice darts of the player (`TR-TPHIT`), or `nil`.
    public static func targetPracticeTotals(playerID: UUID, analyses: [GameAnalysis]) -> TrainingCounters? {
        let all = results(playerID: playerID, analyses: analyses) { $0 == .targetPractice }
        guard !all.isEmpty else { return nil }
        var total = TrainingCounters(mode: .targetPractice)
        for result in all { total.add(result.counters) }
        return total
    }
}
