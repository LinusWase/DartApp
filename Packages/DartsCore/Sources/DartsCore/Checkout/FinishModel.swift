import Foundation

/// Where the darts of a player land when the player aims at one segment (E2, PLAN.md §2.7).
///
/// For each aimed segment the model has five outcome classes: a hit, the same number in another ring
/// (for the bull: the other bull ring), the left neighbour, the right neighbour, and a miss (any other segment).
/// The estimate uses the darts with a known ring of the target (levels known and suggested; the analysis has no
/// assumed darts), with equal weight, shrunk to the standard model: p = (count + w × standard) ÷ (darts + w), with `w = priorWeight`.
public struct SegmentModel: Hashable, Sendable {
    /// The probabilities of the five outcome classes of one aimed segment, and the darts of the estimate.
    public struct Spread: Hashable, Sendable {
        public var hit: Double
        public var sameNumber: Double
        public var left: Double
        public var right: Double
        public var miss: Double
        /// The darts at the segment in the data. 0 for the standard model.
        public var darts: Int

        public init(hit: Double, sameNumber: Double, left: Double, right: Double, miss: Double, darts: Int = 0) {
            self.hit = hit
            self.sameNumber = sameNumber
            self.left = left
            self.right = right
            self.miss = miss
            self.darts = darts
        }
    }

    /// The weight of the standard model in each estimate (in darts).
    public static let priorWeight = 15.0
    /// The darts at each segment of a personal route before the route can replace the standard route.
    public static let minimumDarts = 30

    /// The learned spreads, by aimed segment. A segment without data uses `standard(aiming:)`.
    public private(set) var spreads: [Segment: Spread] = [:]

    public init(spreads: [Segment: Spread] = [:]) {
        self.spreads = spreads
    }

    /// The standard model: a typical club player.
    /// - Double: 25 % hit, 30 % the single, 5 % each neighbour single, 35 % outside the board.
    /// - Triple: 15 % hit, 65 % the single, 10 % each neighbour single.
    /// - Single: 86 % hit, 2 % the triple or double, 6 % each neighbour single.
    /// - Bull: 15 % hit, 45 % the outer bull, 40 % a random single. Outer bull: 45 %, 15 % the bull, 40 % a random single.
    public static func standard(aiming segment: Segment) -> Spread {
        switch segment {
        case .double: Spread(hit: 0.25, sameNumber: 0.30, left: 0.05, right: 0.05, miss: 0.35)
        case .triple: Spread(hit: 0.15, sameNumber: 0.65, left: 0.10, right: 0.10, miss: 0)
        case .single: Spread(hit: 0.86, sameNumber: 0.02, left: 0.06, right: 0.06, miss: 0)
        case .bull: Spread(hit: 0.15, sameNumber: 0.45, left: 0, right: 0, miss: 0.40)
        case .outerBull: Spread(hit: 0.45, sameNumber: 0.15, left: 0, right: 0, miss: 0.40)
        case .miss, .bounceOut: Spread(hit: 0, sameNumber: 0, left: 0, right: 0, miss: 1)
        }
    }

    /// The spread of an aimed segment: the learned estimate, else the standard model.
    public func spread(aiming segment: Segment) -> Spread {
        spreads[segment] ?? Self.standard(aiming: segment)
    }

    /// The darts at a segment in the data.
    public func darts(at segment: Segment) -> Int { spreads[segment]?.darts ?? 0 }

    /// The segments that the darts land in, with their probabilities (the sum is 1).
    /// A miss at a double is outside the board (0 points); a miss at the bull is a random single.
    public func outcomes(aiming segment: Segment) -> [(segment: Segment, probability: Double)] {
        let s = spread(aiming: segment)
        func number(_ n: Int, ring: (Int) -> Segment) -> [(Segment, Double)] {
            [(ring(n), s.hit),
             (.single(DartboardLayout.leftNeighbour(of: n)), s.left),
             (.single(DartboardLayout.rightNeighbour(of: n)), s.right)]
        }
        var result: [(segment: Segment, probability: Double)]
        switch segment {
        case .double(let n):
            result = number(n, ring: Segment.double) + [(.single(n), s.sameNumber), (.miss, s.miss)]
        case .triple(let n):
            result = number(n, ring: Segment.triple) + [(.single(n), s.sameNumber), (.miss, s.miss)]
        case .single(let n):
            result = number(n, ring: Segment.single)
                + [(.triple(n), s.sameNumber / 2), (.double(n), s.sameNumber / 2), (.miss, s.miss)]
        case .bull, .outerBull:
            let other: Segment = segment == .bull ? .outerBull : .bull
            result = [(segment, s.hit), (other, s.sameNumber)] + (1...20).map { (.single($0), s.miss / 20) }
        case .miss, .bounceOut:
            result = [(.miss, 1)]
        }
        return result.filter { $0.probability > 0 }
    }

    /// The hits at a segment in the data (not shrunk), for the screens: the hit estimate × (darts + w) − w × standard.
    public func hits(at segment: Segment) -> Int {
        let darts = darts(at: segment)
        guard darts > 0 else { return 0 }
        let w = Self.priorWeight
        return Int((spread(aiming: segment).hit * (Double(darts) + w) - w * Self.standard(aiming: segment).hit).rounded())
    }

    /// The model of a player from the darts with a known ring of the target, in all completed games.
    public static func learned(playerID: UUID, analyses: [GameAnalysis]) -> SegmentModel {
        var counts: [Segment: [Int]] = [:]
        for analysis in analyses {
            guard let player = analysis.player(playerID) else { continue }
            for dart in player.targetedDarts where dart.level != .unknown {
                guard let aimed = dart.target.segment else { continue }
                counts[aimed, default: [0, 0, 0, 0, 0]][outcomeClass(of: dart.segment, aiming: aimed)] += 1
            }
        }
        var model = SegmentModel()
        let w = priorWeight
        for (aimed, c) in counts {
            let n = Double(c.reduce(0, +))
            let prior = standard(aiming: aimed)
            func p(_ count: Int, _ standard: Double) -> Double { (Double(count) + w * standard) / (n + w) }
            model.spreads[aimed] = Spread(hit: p(c[0], prior.hit), sameNumber: p(c[1], prior.sameNumber),
                                          left: p(c[2], prior.left), right: p(c[3], prior.right),
                                          miss: p(c[4], prior.miss), darts: Int(n))
        }
        return model
    }

    /// 0 hit, 1 same number (other ring), 2 left neighbour, 3 right neighbour, 4 miss.
    ///
    /// Known simplification: `outcomes` scores a neighbour as its single and the miss class as 0 points, also when
    /// the dart hit a far segment that scores or a neighbour double or triple. From 40, a hit on 5 leaves 35 in a
    /// game but 40 in the model. The effect on the finish probability is small.
    static func outcomeClass(of segment: Segment, aiming aimed: Segment) -> Int {
        if segment == aimed { return 0 }
        guard let number = segment.number, let target = aimed.number else { return 4 }
        if number == target { return 1 }
        guard target != 25 else { return 4 }
        if number == DartboardLayout.leftNeighbour(of: target) { return 2 }
        if number == DartboardLayout.rightNeighbour(of: target) { return 3 }
        return 4
    }
}

/// The personal finish probability of a player (E2, `E2-PFIN`): a dynamic program over the remaining score
/// and the darts left in the visit, with the `SegmentModel` of the player.
///
/// - `finishProbability`: the probability to finish in this visit with the best aim at each dart.
/// - The value of a dart also counts the leave: a visit that does not finish and does not bust is worth
///   `leaveWeight` × the probability to finish the leave in the next visit. A bust is worth 0.
/// - `route` gives the best first dart and then the hits that follow. Each dart of a route keeps a legal finish
///   possible with the darts that remain, so the route is always legal and never busts when the darts hit.
public struct FinishPlanner: Hashable, Sendable {
    public let outRule: OutRule
    public let model: SegmentModel
    /// `[dartsLeft][remaining]`: the finish probability in this visit (no leave value).
    private let finish: [[Double]]
    /// `[dartsLeft][remaining]`: the value with the leave.
    private let value: [[Double]]
    /// `[dartsLeft][remaining]`: true when a legal route exists.
    private let feasible: [[Bool]]

    /// The weight of the next visit in the value of a leave.
    public static let leaveWeight = 0.5
    static let maximum = CheckoutCalculator.maximumScore

    /// The segments that a player can aim at.
    static let aims: [Segment] = (1...20).flatMap { [Segment.triple($0), .single($0), .double($0)] } + [.outerBull, .bull]

    public init(outRule: OutRule, model: SegmentModel) {
        self.outRule = outRule
        self.model = model
        let outcomes = Self.aims.map { model.outcomes(aiming: $0) }
        let lowest = outRule == .straight ? 1 : 2

        var feasible = [[Bool]](repeating: [Bool](repeating: false, count: Self.maximum + 1), count: 4)
        for d in 1...3 {
            for r in 1...Self.maximum {
                feasible[d][r] = Self.aims.contains { a in
                    let rest = r - a.score
                    return (rest == 0 && outRule.finishes(with: a)) || (rest >= lowest && feasible[d - 1][rest])
                }
            }
        }

        func table(leave: (Int) -> Double) -> [[Double]] {
            var v = [[Double]](repeating: [Double](repeating: 0, count: Self.maximum + 1), count: 4)
            for r in 1...Self.maximum { v[0][r] = leave(r) }
            for d in 1...3 {
                for r in 1...Self.maximum {
                    var best = 0.0
                    for list in outcomes {
                        var q = 0.0
                        for (segment, probability) in list {
                            let rest = r - segment.score
                            if rest == 0 {
                                if outRule.finishes(with: segment) { q += probability }
                            } else if rest >= lowest {
                                q += probability * v[d - 1][rest]
                            }
                        }
                        best = max(best, q)
                    }
                    v[d][r] = best
                }
            }
            return v
        }
        let finish = table { _ in 0 }
        self.finish = finish
        self.value = table { Self.leaveWeight * finish[3][$0] }
        self.feasible = feasible
    }

    /// The probability to finish `remaining` in this visit with `dartsLeft` darts and the best aim at each dart.
    public func finishProbability(remaining: Int, dartsLeft: Int) -> Double {
        guard (1...3).contains(dartsLeft), (1...Self.maximum).contains(remaining) else { return 0 }
        return finish[dartsLeft][remaining]
    }

    /// The value of aiming at `segment` (finish probability and leave), or the finish probability alone.
    public func value(aiming segment: Segment, remaining: Int, dartsLeft: Int, includeLeave: Bool = true) -> Double {
        guard (1...3).contains(dartsLeft), (1...Self.maximum).contains(remaining) else { return 0 }
        let table = includeLeave ? value : finish
        let lowest = outRule == .straight ? 1 : 2
        var q = 0.0
        for (hit, probability) in model.outcomes(aiming: segment) {
            let rest = remaining - hit.score
            if rest == 0 {
                if outRule.finishes(with: hit) { q += probability }
            } else if rest >= lowest {
                q += probability * table[dartsLeft - 1][rest]
            }
        }
        return q
    }

    /// The best legal route to finish `remaining` with at most `dartsLeft` darts, or `nil` if none exists.
    /// Each dart has the highest value among the darts that keep a legal finish possible.
    public func route(remaining: Int, dartsLeft: Int) -> [Segment]? {
        guard (1...3).contains(dartsLeft), (1...Self.maximum).contains(remaining), feasible[dartsLeft][remaining] else {
            return nil
        }
        let lowest = outRule == .straight ? 1 : 2
        var route: [Segment] = []
        var r = remaining
        var d = dartsLeft
        while r > 0, d > 0 {
            let legal = Self.aims.filter { a in
                let rest = r - a.score
                return (rest == 0 && outRule.finishes(with: a)) || (rest >= lowest && feasible[d - 1][rest])
            }
            // The highest value; on equal values the fewest darts (a finish), then the first aim.
            guard let aim = legal.max(by: { a, b in
                let va = value(aiming: a, remaining: r, dartsLeft: d), vb = value(aiming: b, remaining: r, dartsLeft: d)
                if abs(va - vb) > 1e-12 { return va < vb }
                return (r - a.score == 0 ? 1 : 0) < (r - b.score == 0 ? 1 : 0)
            }) else { return nil }
            route.append(aim)
            r -= aim.score
            d -= 1
        }
        return r == 0 ? route : nil
    }
}
