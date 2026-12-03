import Foundation

/// The periods of the player profile (A1).
public enum ProfilePeriod: String, Hashable, Sendable, CaseIterable {
    case today, lastTenSessions, last30Days, allTime

    /// The date ranges of the period and of the previous comparable period (`X01-TREND`).
    ///
    /// - Today: the current day; previous = the last session day before today.
    /// - Last 10 sessions: from the day of the 10th most recent session to the end of today;
    ///   previous = the 10 sessions before.
    /// - Last 30 days: [now − 30 days, now); previous = the 30 days before.
    /// - All time: `nil` (no range) and no previous period.
    ///
    /// `sessionDays` are the start-of-day dates of the player's sessions in date order (`Sessions`).
    public func ranges(sessionDays: [Date], now: Date, calendar: Calendar = .current)
        -> (current: Range<Date>?, previous: Range<Date>?) {
        let today = calendar.startOfDay(for: now)
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today)!
        func dayRange(_ start: Date) -> Range<Date> { start..<calendar.date(byAdding: .day, value: 1, to: start)! }
        let pastDays = sessionDays.filter { $0 < today }
        switch self {
        case .today:
            return (today..<tomorrow, pastDays.last.map(dayRange))
        case .lastTenSessions:
            let days = sessionDays.filter { $0 < tomorrow }
            guard !days.isEmpty else { return (today..<tomorrow, nil) }
            let currentStart = days[max(0, days.count - 10)]
            let earlier = days.filter { $0 < currentStart }
            let previous = earlier.isEmpty ? nil : earlier[max(0, earlier.count - 10)]..<currentStart
            return (currentStart..<tomorrow, previous)
        case .last30Days:
            let start = now.addingTimeInterval(-30 * 86_400)
            return (start..<now, start.addingTimeInterval(-30 * 86_400)..<start)
        case .allTime:
            return (nil, nil)
        }
    }
}

/// The change of one number against the previous comparable period (`X01-TREND`).
public struct Trend: Hashable, Sendable {
    public var current: Double
    public var previous: Double

    public var change: Double { current - previous }

    /// A trend exists only when both periods pass the gate and both values exist.
    public init?(current: Double?, previous: Double?, currentSample: Int, previousSample: Int, gate: Gate) {
        guard let current, let previous, gate.passes(currentSample), gate.passes(previousSample) else { return nil }
        self.current = current
        self.previous = previous
    }
}

/// The consistency of the X01 scoring visits of a player (`CONS-*`).
public struct Consistency: Hashable, Sendable {
    public enum Label: String, Hashable, Sendable {
        case steady, variable, streaky
    }

    /// The scoring visits that count: complete 3-dart visits in the scoring phase, without bust.
    public var visits: Int
    /// The values below are `nil` when `visits` does not pass `Gate.visits`.
    public var mean: Double?
    public var standardDeviation: Double?
    public var coefficientOfVariation: Double?
    /// The 25th and 75th percentile (nearest rank): "most visits between …".
    public var lowerQuartile: Int?
    public var upperQuartile: Int?
    public var label: Label?

    public static let gate = Gate.visits

    /// The limits of the labels: steady below 0.35, variable below 0.50, else streaky (`CONS-LABEL`).
    public static let steadyLimit = 0.35
    public static let variableLimit = 0.50

    public init(visits all: [X01VisitSummary]) {
        let points = all.filter { $0.phase == .scoring && $0.isComplete && !$0.isBust }.map(\.points).sorted()
        visits = points.count
        guard Self.gate.passes(points.count), let estimate = MeanEstimate(points.map(Double.init)) else { return }
        mean = estimate.mean
        standardDeviation = estimate.standardDeviation
        lowerQuartile = Self.percentile(points, 0.25)
        upperQuartile = Self.percentile(points, 0.75)
        guard estimate.mean > 0 else { return }
        let cv = estimate.standardDeviation / estimate.mean
        coefficientOfVariation = cv
        label = cv < Self.steadyLimit ? .steady : cv < Self.variableLimit ? .variable : .streaky
    }

    /// The nearest-rank percentile of sorted values.
    static func percentile(_ sorted: [Int], _ p: Double) -> Int {
        let rank = max(1, Int((p * Double(sorted.count)).rounded(.up)))
        return sorted[rank - 1]
    }
}

/// The modes of the heatmap (A4).
public enum HeatmapMode: String, Hashable, Sendable, CaseIterable {
    /// All segments hit (`HM-HITS`).
    case hits
    /// Doubles only (`HM-DBL`).
    case doubles
    /// Triples only (`HM-TRP`).
    case triples
    /// Hit rate on known targets (`HM-ACC`).
    case accuracy
}

/// The data of the heatmap for one player.
public struct BoardData: Hashable, Sendable {
    /// The count of each segment, indexed by `Segment.statsIndex` (from `PlayerStats.segmentCounts`).
    public var counts: [Int]
    /// Known-target accuracy for each number (index 1...20, 25 for the bull area): any ring of the number is a hit.
    public var numberAccuracy: [Int: Proportion]
    /// Known-target accuracy for targets with a known ring (Klockan doubles/triples only, training).
    public var ringAccuracy: [Target: Proportion]

    public init(stats: PlayerStats, analyses: [GameAnalysis]) {
        counts = stats.segmentCounts
        (numberAccuracy, ringAccuracy) = Self.knownAccuracy(playerID: stats.playerID, analyses: analyses)
    }

    /// `HM-ACC`: the accuracy of the K darts of a player for each number (any ring hits) and for each target
    /// with a known ring. With `anyRingTargetsOnly`, the numbers use only the darts at a target without a ring
    /// (Shanghai, Klockan standard): a drill at T19 does not make 19 look weak (`A2-NUMBER`).
    public static func knownAccuracy(playerID: UUID, analyses: [GameAnalysis], anyRingTargetsOnly: Bool = false)
        -> (numbers: [Int: Proportion], rings: [Target: Proportion]) {
        var numbers: [Int: Proportion] = [:]
        var rings: [Target: Proportion] = [:]
        for game in analyses {
            guard let player = game.player(playerID) else { continue }
            for dart in player.targetedDarts where dart.level == .known {
                if !anyRingTargetsOnly || dart.target.ring == nil {
                    numbers[dart.target.number, default: Proportion()].record(hit: dart.target.isNumberHit(by: dart.segment))
                }
                if dart.target.ring != nil { rings[dart.target, default: Proportion()].record(hit: dart.isHit) }
            }
        }
        return (numbers, rings)
    }

    /// Darts that hit the board (miss and bounce-out excluded).
    public var boardHits: Int { counts.indices.filter { $0 > 1 }.reduce(0) { $0 + counts[$1] } }

    public func count(_ segment: Segment) -> Int { counts[segment.statsIndex] }

    /// The share of a segment in a count mode: count ÷ the darts of the mode (board hits, doubles or triples).
    /// `nil` for the accuracy mode or with no darts.
    public func share(of segment: Segment, mode: HeatmapMode) -> Double? {
        let whole: Int
        switch mode {
        case .hits: whole = boardHits
        case .doubles:
            guard segment.isDouble else { return nil }
            whole = Segment.allScoring.filter(\.isDouble).reduce(0) { $0 + count($1) }
        case .triples:
            guard segment.isTriple else { return nil }
            whole = Segment.allScoring.filter(\.isTriple).reduce(0) { $0 + count($1) }
        case .accuracy: return nil
        }
        return whole == 0 ? nil : Double(count(segment)) / Double(whole)
    }
}

/// One entry of the hot and cold zones (A5).
public struct Zone: Hashable, Sendable {
    public enum Kind: String, Hashable, Sendable { case strong, weak }
    public var label: String
    public var proportion: Proportion
    /// The pooled proportion of all other items of the same list.
    public var others: Proportion
    public var kind: Kind
}

/// The hot and cold zones of a player (`HC-*`).
public struct HotColdZones: Hashable, Sendable {
    /// Doubles at a one-dart finish (suggested level), strongest first, then the weak ones (`HC-DBL`).
    public var doubles: [Zone]
    /// Doubles with a known ring (Klockan doubles only, training), as a separate list.
    public var knownDoubles: [Zone]
    /// Checkout ranges (`HC-CORANGE`).
    public var checkoutRanges: [Zone]
    /// The conversion of each range of `ranges`, also below the gate (`WK-4060` uses 2–40 and 41–60).
    public var rangeConversion: [Proportion]
    /// A number and its share of the darts.
    public struct NumberShare: Hashable, Sendable {
        public var number: Int
        public var share: Double
    }

    /// The numbers that the player hits most in X01 scoring visits, with their share (`HC-SCORE`).
    public var scoringNumbers: [NumberShare]
    /// Darts in X01 scoring visits; `scoringNumbers` is empty below `Gate.scoringDarts`.
    public var scoringDarts: Int
    /// The largest sample of a double, for the "not enough data" text of the doubles.
    public var largestDoubleSample: Int

    /// At most this many strong and this many weak entries in each list.
    public static let maximumEach = 3

    /// The checkout ranges of `HC-CORANGE`.
    public static let ranges: [ClosedRange<Int>] = [2...40, 41...60, 61...80, 81...100, 101...130, 131...170]

    /// - Parameter analyses: the games of the period, all modes. Only X01 games have X01 visits and darts at a
    ///   one-dart finish; the known doubles come from Klockan.
    public init(playerID: UUID, analyses: [GameAnalysis]) {
        // Doubles at a one-dart finish: the darts with the finishing double as target. A dart for which the
        // screen showed another target (for example 10 from 50) does not count.
        var finish = [Proportion](repeating: Proportion(), count: 26)
        // X01 games only, so that the list equals `X01-DHR(n)`; the checkout trainer has its own `TR-COTR`.
        for game in analyses where game.modeID == X01State.modeID {
            guard let player = game.player(playerID) else { continue }
            for dart in player.targetedDarts where dart.source == .oneDartFinish {
                finish[dart.target.number].record(hit: dart.isHit)
            }
        }
        let finishDoubles = (Array(1...20) + [25]).map { ($0 == 25 ? "Bull" : "D\($0)", finish[$0]) }
        doubles = Self.zones(finishDoubles, gate: .strengthWeakness)
        largestDoubleSample = finishDoubles.map(\.1.attempts).max() ?? 0

        var known: [Target: Proportion] = [:]
        var ranges = [Proportion](repeating: Proportion(), count: Self.ranges.count)
        var scoringCounts = [Int](repeating: 0, count: 26)
        var scoringTotal = 0
        for game in analyses {
            guard let player = game.player(playerID) else { continue }
            for dart in player.knownDoubleDarts {
                known[dart.target, default: Proportion()].record(hit: dart.isHit)
            }
            let checkoutGame = game.x01OutRule.map { $0 != .straight } ?? false
            for visit in player.x01Visits {
                if checkoutGame, visit.phase == .finish,
                   let index = Self.ranges.firstIndex(where: { $0.contains(visit.startRemaining) }) {
                    ranges[index].record(hit: visit.isCheckout)
                }
                if visit.phase == .scoring && visit.isComplete {
                    for segment in visit.darts.segments {
                        scoringTotal += 1
                        if let number = segment.number { scoringCounts[number] += 1 }
                    }
                }
            }
        }
        knownDoubles = Self.zones(known.map { ($0.key.label, $0.value) }.sorted { $0.0 < $1.0 }, gate: .strengthWeakness)
        rangeConversion = ranges
        checkoutRanges = Self.zones(zip(Self.ranges, ranges).map { ("\($0.lowerBound)–\($0.upperBound)", $1) },
                                    gate: .checkoutRange)
        scoringDarts = scoringTotal
        if Gate.scoringDarts.passes(scoringTotal) {
            scoringNumbers = (Array(1...20) + [25])
                .map { NumberShare(number: $0, share: Double(scoringCounts[$0]) / Double(scoringTotal)) }
                .filter { $0.share > 0 }
                .sorted { $0.share != $1.share ? $0.share > $1.share : $0.number > $1.number }
                .prefix(Self.maximumEach).map { $0 }
        } else {
            scoringNumbers = []
        }
    }

    /// Strong and weak entries: an entry passes the gate and its Wilson interval is above (below) the interval of
    /// all other entries together. Strongest first, then the weakest first.
    static func zones(_ items: [(String, Proportion)], gate: Gate) -> [Zone] {
        let total = items.reduce(Proportion()) { $0 + $1.1 }
        var strong: [Zone] = []
        var weak: [Zone] = []
        for (label, proportion) in items where gate.passes(proportion.attempts) {
            let others = Proportion(successes: total.successes - proportion.successes,
                                    attempts: total.attempts - proportion.attempts)
            switch Difference(proportion, others) {
            case .higher: strong.append(Zone(label: label, proportion: proportion, others: others, kind: .strong))
            case .lower: weak.append(Zone(label: label, proportion: proportion, others: others, kind: .weak))
            case .unclear: break
            }
        }
        strong.sort { ($0.proportion.rate ?? 0) > ($1.proportion.rate ?? 0) }
        weak.sort { ($0.proportion.rate ?? 0) < ($1.proportion.rate ?? 0) }
        return Array(strong.prefix(maximumEach)) + Array(weak.prefix(maximumEach))
    }
}

/// Accuracy with the assumed target: the X01 darts in scoring visits of a player who set a usual scoring
/// target. The screens say "assuming you aim at T20" (`TargetLevel.assumed`).
public struct AssumedAccuracy: Hashable, Sendable {
    public var target: Segment
    /// Darts that hit the target segment.
    public var segment: Proportion
    /// Darts that hit the number of the target in any ring.
    public var number: Proportion

    public init?(target: Segment, playerID: UUID, analyses: [GameAnalysis]) {
        guard let aim = Target(segment: target) else { return nil }
        self.target = target
        segment = Proportion()
        number = Proportion()
        for game in analyses {
            guard let player = game.player(playerID) else { continue }
            for visit in player.x01Visits where visit.phase == .scoring && visit.isComplete {
                for dart in visit.darts.segments {
                    segment.record(hit: aim.isHit(by: dart))
                    number.record(hit: aim.isNumberHit(by: dart))
                }
            }
        }
    }
}
