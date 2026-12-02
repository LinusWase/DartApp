import Foundation

/// The aiming recommendations of a player (A2, `docs/STATS_DEFINITIONS.md` §3.4). Each recommendation passed
/// its gate; the app shows the advice, a reason, the numbers, n and the confidence of the main proportion.
public struct AimingAdvice: Hashable, Sendable {
    /// `A2-BESTDBL`: the first strong double at a one-dart finish (S), else the first strong known double (K).
    public var bestDouble: Zone?
    /// The level of `bestDouble`: `.suggested` or `.known`.
    public var bestDoubleLevel: TargetLevel?
    /// `A2-DRIFT(n)`: K drifts by sample (at most 3), then the drift of the usual scoring target (A level).
    public var drifts: [Drift]
    /// `A2-NUMBER`: the pair of numbers with the largest clear difference (K darts).
    public var numbers: Comparison?
    /// `A2-RING`: the pair of segments of the same ring with the largest clear difference (K darts, known ring).
    public var rings: Comparison?

    public var isEmpty: Bool { bestDouble == nil && drifts.isEmpty && numbers == nil && rings == nil }

    /// `A2-DRIFT(n)`: where the darts at `number` go when they hit a neighbour.
    public struct Drift: Hashable, Sendable {
        public var number: Int
        /// `.known` (mode targets) or `.assumed` (the usual scoring target: "assuming you aim at T20").
        public var level: TargetLevel
        /// The assumed target, for the label of an `.assumed` drift.
        public var assumedTarget: Segment?
        public var leftNumber: Int
        public var rightNumber: Int
        /// Right neighbour hits of all neighbour hits.
        public var right: Proportion

        public var leftHits: Int { right.attempts - right.successes }
        /// True when most neighbour hits are on the right (the clockwise neighbour).
        public var isRight: Bool { (right.rate ?? 0) > 0.5 }
        /// The neighbour that the player hits more.
        public var mostHit: Int { isRight ? rightNumber : leftNumber }
        /// The share of the neighbour hits on `mostHit` (0.5...1).
        public var share: Double { isRight ? right.rate ?? 0 : 1 - (right.rate ?? 0) }
    }

    /// Two targets with a clear difference of accuracy: `better` is clearly above `worse`.
    public struct Comparison: Hashable, Sendable {
        public var better: String
        public var betterAccuracy: Proportion
        public var worse: String
        public var worseAccuracy: Proportion
    }

    /// `A2-DRIFT`: at least this many neighbour hits.
    public static let driftGate = Gate(30)
    /// At most this many K drifts.
    public static let maximumDrifts = 3

    /// - Parameters:
    ///   - zones: the hot and cold zones of the same games (`HC-DBL`).
    ///   - analyses: the games of the period, all modes.
    ///   - usualTarget: the usual scoring target of the player, or `nil`.
    public init(playerID: UUID, zones: HotColdZones, analyses: [GameAnalysis], usualTarget: Segment?) {
        if let zone = zones.doubles.first(where: { $0.kind == .strong }) {
            bestDouble = zone
            bestDoubleLevel = .suggested
        } else if let zone = zones.knownDoubles.first(where: { $0.kind == .strong }) {
            bestDouble = zone
            bestDoubleLevel = .known
        }

        var known = [Proportion](repeating: Proportion(), count: 21)
        var numberAccuracy: [Int: Proportion] = [:]
        var ringAccuracy: [Target: Proportion] = [:]
        var assumed = Proportion()
        let aim = usualTarget?.number.flatMap { (1...20).contains($0) ? $0 : nil }
        for game in analyses {
            guard let player = game.player(playerID) else { continue }
            for dart in player.targetedDarts where dart.level == .known {
                let number = dart.target.number
                numberAccuracy[number, default: Proportion()].record(hit: dart.target.isNumberHit(by: dart.segment))
                if dart.target.ring != nil { ringAccuracy[dart.target, default: Proportion()].record(hit: dart.isHit) }
                if (1...20).contains(number), let side = Self.side(of: dart.segment, from: number) {
                    known[number].record(hit: side)
                }
            }
            if let aim, game.modeID == X01State.modeID {
                for visit in player.x01Visits where visit.phase == .scoring && visit.isComplete {
                    for segment in visit.darts.segments {
                        if let side = Self.side(of: segment, from: aim) { assumed.record(hit: side) }
                    }
                }
            }
        }

        func drift(_ number: Int, _ right: Proportion, level: TargetLevel) -> Drift? {
            guard Self.driftGate.passes(right.attempts), let interval = right.interval, !interval.contains(0.5)
            else { return nil }
            let (left, rightNumber) = Self.neighbours(of: number)
            return Drift(number: number, level: level, assumedTarget: level == .assumed ? usualTarget : nil,
                         leftNumber: left, rightNumber: rightNumber, right: right)
        }
        let knownDrifts = (1...20).compactMap { drift($0, known[$0], level: .known) }
            .sorted { $0.right.attempts != $1.right.attempts ? $0.right.attempts > $1.right.attempts : $0.number > $1.number }
        drifts = Array(knownDrifts.prefix(Self.maximumDrifts)) + [aim.flatMap { drift($0, assumed, level: .assumed) }]
            .compactMap { $0 }

        numbers = Self.largestDifference(numberAccuracy.filter { (1...20).contains($0.key) }
            .map { ("\($0.key)", $0.value) })
        // Rings: only pairs with the same ring.
        rings = Target.Ring.allCases.compactMap { ring in
            Self.largestDifference(ringAccuracy.filter { $0.key.ring == ring }.map { ($0.key.label, $0.value) })
        }.max { Self.gap($0) < Self.gap($1) }
    }

    /// The left and the right neighbour of a number, seen by the player.
    public static func neighbours(of number: Int) -> (left: Int, right: Int) {
        let order = DartboardLayout.order
        let i = DartboardLayout.position(of: number)
        return (order[(i + order.count - 1) % order.count], order[(i + 1) % order.count])
    }

    /// `true` for a hit on the right neighbour of `number`, `false` for the left one, `nil` for other segments.
    static func side(of segment: Segment, from number: Int) -> Bool? {
        guard let hit = segment.number, hit != 25 else { return nil }
        let (left, right) = neighbours(of: number)
        return hit == right ? true : hit == left ? false : nil
    }

    static func gap(_ comparison: Comparison) -> Double {
        (comparison.betterAccuracy.rate ?? 0) - (comparison.worseAccuracy.rate ?? 0)
    }

    /// The pair with a clear difference (Wilson intervals do not overlap, `G-ACC` for both) and the largest
    /// difference of the rates. Equal differences: the first pair in label order.
    static func largestDifference(_ items: [(String, Proportion)]) -> Comparison? {
        let gated = items.filter { Gate.accuracy.passes($0.1.attempts) }.sorted { $0.0 < $1.0 }
        var best: Comparison?
        for a in gated {
            for b in gated where Difference(a.1, b.1) == .higher {
                let candidate = Comparison(better: a.0, betterAccuracy: a.1, worse: b.0, worseAccuracy: b.1)
                if best.map({ gap(candidate) > gap($0) }) ?? true { best = candidate }
            }
        }
        return best
    }
}
