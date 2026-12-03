import Foundation

/// E1: the expected points per dart at each scoring target (`E1-EPD`, `docs/STATS_DEFINITIONS.md` §3.6).
///
/// The darts are the darts aimed at a target with a known ring: known (a mode or a drill defines the target)
/// or assumed (the darts of complete X01 scoring-phase visits at the usual scoring target, as `AssumedAccuracy`;
/// the screen labels these).
/// A target needs `gate` darts. "Higher" needs a clear difference: the 95 % intervals do not overlap.
public struct ScoringTargets: Hashable, Sendable {
    public struct Entry: Hashable, Sendable {
        public var target: Segment
        public var darts: Int
        /// The darts with the level assumed (the rest are known).
        public var assumedDarts: Int
        /// The mean points of one dart.
        public var mean: Double
        /// The 95 % interval of the mean: mean ± 1.96 × the standard error.
        public var interval: ClosedRange<Double>
        /// True when the target has enough darts for a comparison.
        public var passesGate: Bool
        /// The expected points of 3 darts.
        public var threeDartMean: Double { mean * 3 }
    }

    public static let gate = Gate(100)

    /// The targets with darts, the most darts first.
    public var entries: [Entry]
    /// The target with a clearly higher mean than every other target that passes the gate, or `nil`.
    public var best: Segment?

    /// The scoring targets of a player: the triples, the singles and the bull area.
    public static func calculate(playerID: UUID, analyses: [GameAnalysis], usualTarget: Segment? = nil) -> ScoringTargets {
        var points: [Segment: (n: Int, assumed: Int, sum: Double, squares: Double)] = [:]
        // Doubles are finishing targets, not scoring targets.
        func isScoringTarget(_ segment: Segment) -> Bool { !segment.isDouble || segment == .bull }
        func add(_ dart: Segment, at aimed: Segment, assumed: Bool) {
            let value = Double(dart.score)
            var entry = points[aimed] ?? (0, 0, 0, 0)
            entry.n += 1
            if assumed { entry.assumed += 1 }
            entry.sum += value
            entry.squares += value * value
            points[aimed] = entry
        }
        let assumedTarget = usualTarget.flatMap { $0.isHit && isScoringTarget($0) ? $0 : nil }
        for analysis in analyses {
            guard let player = analysis.player(playerID) else { continue }
            for dart in player.targetedDarts where dart.level == .known {
                guard let aimed = dart.target.segment, isScoringTarget(aimed) else { continue }
                add(dart.segment, at: aimed, assumed: false)
            }
            guard let assumedTarget else { continue }
            for visit in player.x01Visits where visit.phase == .scoring && visit.isComplete {
                for dart in visit.darts.segments { add(dart, at: assumedTarget, assumed: true) }
            }
        }
        let entries = points.map { target, p in
            let n = Double(p.n)
            let mean = p.sum / n
            let variance = p.n > 1 ? max(0, (p.squares - n * mean * mean) / (n - 1)) : 0
            let margin = 1.96 * (variance / n).squareRoot()
            return Entry(target: target, darts: p.n, assumedDarts: p.assumed, mean: mean,
                         interval: (mean - margin)...(mean + margin), passesGate: gate.passes(p.n))
        }
        .sorted { ($0.darts, $0.target.score) > ($1.darts, $1.target.score) }

        let compared = entries.filter(\.passesGate).sorted { $0.mean > $1.mean }
        var best: Segment?
        if compared.count >= 2, let others = compared.dropFirst().map(\.interval.upperBound).max(),
           compared[0].interval.lowerBound > others {
            best = compared[0].target
        }
        return ScoringTargets(entries: entries, best: best)
    }
}

/// E2: where the personal checkout routes differ from the standard routes, with the finish probability of each
/// (`E2-PFIN`). The comparison uses Double Out and 3 darts, and all completed games of the player.
public struct CheckoutComparison: Hashable, Sendable {
    public struct Entry: Hashable, Sendable {
        public var remaining: Int
        public var standard: [Segment]
        public var personal: [Segment]
        /// The probability to finish in the visit with the first dart of each route, then the best aim.
        public var standardProbability: Double
        public var personalProbability: Double
    }

    public var entries: [Entry]
    public var model: SegmentModel

    /// The scores 2–170 with 3 darts where the personal route replaces the standard route.
    public static func calculate(playerID: UUID, analyses: [GameAnalysis], outRule: OutRule = .double) -> CheckoutComparison {
        let model = SegmentModel.learned(playerID: playerID, analyses: analyses)
        let finish = FinishPlanner(outRule: outRule, model: model)
        let planner = CheckoutPlanner(outRule: outRule, profile: nil, finish: finish)
        var entries: [Entry] = []
        for remaining in 2...CheckoutCalculator.maximumFinish {
            guard let standard = CheckoutCalculator.route(remaining: remaining, dartsLeft: 3, outRule: outRule),
                  let personal = planner.personalRoute(finish, remaining: remaining, dartsLeft: 3, standard: standard)
            else { continue }
            entries.append(Entry(
                remaining: remaining, standard: standard, personal: personal,
                standardProbability: finish.value(aiming: standard[0], remaining: remaining, dartsLeft: 3, includeLeave: false),
                personalProbability: finish.value(aiming: personal[0], remaining: remaining, dartsLeft: 3, includeLeave: false)))
        }
        return CheckoutComparison(entries: entries, model: model)
    }
}
