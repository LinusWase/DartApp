import Foundation

/// A count of successes in a count of attempts, with the 95 % Wilson score interval
/// (`docs/STATS_DEFINITIONS.md` §1.7).
public struct Proportion: Hashable, Sendable {
    public var successes: Int
    public var attempts: Int

    public init(successes: Int = 0, attempts: Int = 0) {
        precondition(successes >= 0 && attempts >= successes, "0 ≤ successes ≤ attempts")
        self.successes = successes
        self.attempts = attempts
    }

    /// The z value of a 95 % interval.
    public static let z = 1.96

    /// successes ÷ attempts (0...1), or `nil` with no attempts.
    public var rate: Double? { attempts == 0 ? nil : Double(successes) / Double(attempts) }

    /// The 95 % Wilson score interval, or `nil` with no attempts.
    public var interval: ClosedRange<Double>? {
        guard attempts > 0 else { return nil }
        let n = Double(attempts)
        let p = Double(successes) / n
        let z2 = Self.z * Self.z
        let denominator = 1 + z2 / n
        let centre = (p + z2 / (2 * n)) / denominator
        let half = Self.z * (p * (1 - p) / n + z2 / (4 * n * n)).squareRoot() / denominator
        return max(0, centre - half)...min(1, centre + half)
    }

    /// Half the width of the interval, or `nil` with no attempts.
    public var halfWidth: Double? { interval.map { ($0.upperBound - $0.lowerBound) / 2 } }

    /// The confidence label from the half-width of the interval.
    public var confidence: Confidence? { halfWidth.map(Confidence.init(halfWidth:)) }

    public static func + (a: Proportion, b: Proportion) -> Proportion {
        Proportion(successes: a.successes + b.successes, attempts: a.attempts + b.attempts)
    }

    public static func += (a: inout Proportion, b: Proportion) { a = a + b }

    /// Adds one attempt.
    public mutating func record(hit: Bool) {
        attempts += 1
        if hit { successes += 1 }
    }
}

/// The confidence of a claim, from the half-width of its 95 % interval.
public enum Confidence: String, Hashable, Sendable, Comparable {
    case low, medium, high

    /// high ≤ 0.07, medium ≤ 0.12, low > 0.12.
    public init(halfWidth: Double) {
        self = halfWidth <= 0.07 ? .high : halfWidth <= 0.12 ? .medium : .low
    }

    public static func < (a: Confidence, b: Confidence) -> Bool {
        let order: [Confidence] = [.low, .medium, .high]
        return order.firstIndex(of: a)! < order.firstIndex(of: b)!
    }
}

/// The mean of a set of values, with the standard deviation and a 95 % interval (mean ± 1.96 × SE).
public struct MeanEstimate: Hashable, Sendable {
    public var count: Int
    public var mean: Double
    /// The population standard deviation.
    public var standardDeviation: Double

    /// `nil` for an empty set.
    public init?(_ values: some Collection<Double>) {
        guard !values.isEmpty else { return nil }
        let n = Double(values.count)
        let mean = values.reduce(0, +) / n
        let variance = values.reduce(0) { $0 + ($1 - mean) * ($1 - mean) } / n
        count = values.count
        self.mean = mean
        standardDeviation = variance.squareRoot()
    }

    /// The standard error of the mean.
    public var standardError: Double { standardDeviation / Double(count).squareRoot() }

    public var interval: ClosedRange<Double> {
        let half = Proportion.z * standardError
        return (mean - half)...(mean + half)
    }
}

/// The result of a comparison of two estimates.
public enum Difference: Hashable, Sendable {
    /// The first estimate is clearly higher: its interval is completely above the other.
    case higher
    /// The first estimate is clearly lower.
    case lower
    /// The intervals overlap: no claim.
    case unclear

    /// Compares two intervals.
    public init(_ a: ClosedRange<Double>, _ b: ClosedRange<Double>) {
        self = a.lowerBound > b.upperBound ? .higher : a.upperBound < b.lowerBound ? .lower : .unclear
    }

    /// Compares two proportions by their Wilson intervals. `unclear` when one has no attempts.
    public init(_ a: Proportion, _ b: Proportion) {
        guard let x = a.interval, let y = b.interval else { self = .unclear; return }
        self.init(x, y)
    }

    /// Compares two means by mean ± 1.96 × SE.
    public init(_ a: MeanEstimate, _ b: MeanEstimate) { self.init(a.interval, b.interval) }
}

/// A sample-size gate: the minimum sample before the app shows a claim (`STATS_DEFINITIONS.md` §1.7).
public struct Gate: Hashable, Sendable {
    public var minimum: Int

    public init(_ minimum: Int) { self.minimum = minimum }

    /// `G-ACC`: a per-segment accuracy claim needs 30 darts at the target.
    public static let accuracy = Gate(30)
    /// `G-SW`: a strength or a weakness needs 50 attempts (and a clear difference).
    public static let strengthWeakness = Gate(50)
    /// `G-VIS`: a visit distribution needs 30 visits.
    public static let visits = Gate(30)
    /// `G-SESSION`: a session average record needs 30 darts.
    public static let sessionDarts = Gate(30)
    /// `G-GAME`: a game average record needs 9 darts.
    public static let gameDarts = Gate(9)
    /// `G-TREND` for X01: 90 darts in each period.
    public static let trendX01Darts = Gate(90)
    /// `HC-SCORE`: best scoring segments need 100 scoring-phase darts.
    public static let scoringDarts = Gate(100)
    /// `HC-CORANGE`: checkout ranges need 50 opportunities in a range (as `G-SW`).
    public static let checkoutRange = Gate(50)
    /// `G-TREND` for the checkout %: each period ≥ 30 darts at a finish (the denominator), in addition to
    /// `trendX01Darts`.
    public static let checkoutTrendAttempts = Gate(30)

    public func passes(_ sample: Int) -> Bool { sample >= minimum }

    /// The progress text "12/30".
    public func progress(_ sample: Int) -> String { "\(min(sample, minimum))/\(minimum)" }
}
