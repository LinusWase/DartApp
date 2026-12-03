import Foundation

/// What a player likes to throw, for personal checkout routes (X01).
///
/// - `scoringNumber`: the number that the player aims at to score and to set up a finish (20 for most players).
/// - `doubleRates`: the estimated hit rate (0...1) of each finishing double. Index 1...20 for D1...D20, 25 for the bull.
/// - `averageRate`: the average hit rate of all doubles of the player. A double at the average has no effect.
public struct CheckoutProfile: Hashable, Sendable {
    public var scoringNumber: Int
    public var doubleRates: [Double]
    public var averageRate: Double

    /// The hit rate that the app uses for a double without data.
    public static let defaultDoubleRate = 0.25

    public init(scoringNumber: Int = 20, doubleRates: [Double]? = nil, averageRate: Double = defaultDoubleRate) {
        precondition((1...20).contains(scoringNumber), "The scoring number is 1...20")
        self.scoringNumber = scoringNumber
        self.doubleRates = doubleRates ?? Array(repeating: averageRate, count: 26)
        self.averageRate = averageRate
        precondition(self.doubleRates.count == 26, "The double rates have 26 entries")
    }

    /// The minimum number of triples in the scoring phase before the app uses the learned scoring number.
    public static let minimumScoringTriples = 30
    /// The minimum number of darts at a finish before the app uses the learned double rates.
    public static let minimumDoubleAttempts = 20
    /// The weight of the average hit rate in the estimate of one double (in darts).
    /// A double with few darts stays near the average of all doubles of the player.
    public static let doubleRatePriorWeight = 15.0

    /// A profile from the X01 counters of a player, or `nil` when the counters have too little data.
    /// `sample` gives the counts for the minimums when `counters` are weighted (for example recent games
    /// two times). Without it, the minimums use `counters`.
    ///
    /// - Scoring number: the number with the most triples in the scoring phase (`X01Counters.scoringTriples`).
    ///   On equal counts, 20 wins, then the higher number.
    /// - Double rates: (hits + w × average) ÷ (darts + w) for each double, with `w = doubleRatePriorWeight`
    ///   and the average hit rate of all doubles of the player.
    public static func learned(from counters: X01Counters, sample: X01Counters? = nil) -> CheckoutProfile? {
        var profile = CheckoutProfile()
        var learnedSomething = false
        let sample = sample ?? counters

        let triples = counters.scoringTriples
        if sample.scoringTriples.reduce(0, +) >= minimumScoringTriples {
            let best = (1...20).max { a, b in
                (triples[a], a == 20 ? 1 : 0, a) < (triples[b], b == 20 ? 1 : 0, b)
            } ?? 20
            profile.scoringNumber = best
            learnedSomething = true
        }

        let attempts = counters.doubleAttempts.reduce(0, +)
        if sample.doubleAttempts.reduce(0, +) >= minimumDoubleAttempts {
            let average = Double(counters.doubleHits.reduce(0, +)) / Double(attempts)
            profile.averageRate = average
            let w = doubleRatePriorWeight
            for n in Array(1...20) + [25] {
                profile.doubleRates[n] = (Double(counters.doubleHits[n]) + w * average)
                    / (Double(counters.doubleAttempts[n]) + w)
            }
            learnedSomething = true
        }
        return learnedSomething ? profile : nil
    }

    /// A profile that the player chose: a scoring number and optionally a favourite double (1...20, or 25 for the bull).
    public static func chosen(scoringNumber: Int, favouriteDouble: Int?) -> CheckoutProfile {
        var profile = CheckoutProfile(scoringNumber: scoringNumber)
        if let favourite = favouriteDouble, (1...20).contains(favourite) || favourite == 25 {
            profile.doubleRates[favourite] = profile.averageRate + favouriteDoubleBonus
        }
        return profile
    }

    /// How much better than the average a chosen favourite double counts. It is enough that a route
    /// takes one more setup dart to finish on the favourite double.
    static let favouriteDoubleBonus = 0.4
}

/// Checkout routes for one player and one out rule.
///
/// Without a profile, the planner gives the standard routes of `CheckoutCalculator`.
/// With a profile, a cost search finds the route that suits the player. The search uses the standard
/// route unless the personal route is clearly better (`margin`). So a profile without strong preferences
/// gives the standard routes.
///
/// Costs (lower is better). The base is the cost of the standard search (`CheckoutCalculator`), plus
/// the personal parts:
/// - Each dart costs `dartCost`. With the standard costs only, fewer darts always win.
/// - A finishing double adds (average rate − its rate) × 100: a double that the player hits better
///   than the average costs less. With the standard D-order and a dart of 20, a double must be about
///   26 points better before a route takes one more setup dart for it.
/// - A setup single or triple on the scoring number costs `scoringBonus` less (only when it is not 20).
/// - Double Out with exactly 3 darts left: 50 and 101 keep their standard setups (`DoubleOutChart.threeDartSetups`).
///
/// With a `FinishPlanner` (E2, the style "Learned"), the probability model comes first: its route replaces the
/// standard route only when its value is higher by `probabilityMargin` and the player has
/// `SegmentModel.minimumDarts` darts at each segment of the route. Else the profile costs decide as before.
public struct CheckoutPlanner: Hashable, Sendable {
    public let outRule: OutRule
    public let profile: CheckoutProfile?
    /// The personal finish probability model, only for the style "Learned".
    public let finish: FinishPlanner?
    /// `[dartsLeft - 1][remaining]`, only with a profile.
    private let tables: [[[Segment]?]]
    private let personalRoutes: [[[Segment]?]]

    static let dartCost = 20
    static let margin = 10
    static let scoringBonus = 5
    /// The value difference (probability, 3 percentage points) before a personal route of the model replaces
    /// the standard route.
    public static let probabilityMargin = 0.03

    public init(outRule: OutRule, profile: CheckoutProfile?, finish: FinishPlanner? = nil) {
        self.outRule = outRule
        self.profile = profile
        self.finish = finish
        tables = profile.map { Self.makeTables(outRule: outRule, profile: $0) } ?? []
        personalRoutes = finish.map { Self.makePersonalRoutes(finish: $0, outRule: outRule) } ?? []
    }

    /// The model routes that pass the gate and the margin, `[dartsLeft - 1][remaining]`. Empty when no segment of
    /// the model has `SegmentModel.minimumDarts` darts: then no route can pass the gate. The planner makes the table
    /// one time (off the main thread), so that `route` is a lookup.
    static func makePersonalRoutes(finish: FinishPlanner, outRule: OutRule) -> [[[Segment]?]] {
        guard finish.model.spreads.values.contains(where: { $0.darts >= SegmentModel.minimumDarts }) else { return [] }
        return (1...3).map { d in
            (0...CheckoutCalculator.maximumScore).map { r in
                r == 0 ? nil : personalRoute(finish, outRule: outRule, remaining: r, dartsLeft: d,
                                             standard: CheckoutCalculator.route(remaining: r, dartsLeft: d, outRule: outRule))
            }
        }
    }

    /// The route to finish `remaining` with at most `dartsLeft` darts, or `nil` if no route exists.
    public func route(remaining: Int, dartsLeft: Int) -> [Segment]? {
        let standard = CheckoutCalculator.route(remaining: remaining, dartsLeft: dartsLeft, outRule: outRule)
        // The model first; without a clear personal route the profile costs decide as before.
        if !personalRoutes.isEmpty, (1...3).contains(dartsLeft), (1...CheckoutCalculator.maximumScore).contains(remaining),
           let personal = personalRoutes[dartsLeft - 1][remaining] {
            return personal
        }
        guard let profile, (1...3).contains(dartsLeft), (1...CheckoutCalculator.maximumScore).contains(remaining),
              !(outRule == .double && dartsLeft == 3 && DoubleOutChart.threeDartSetups[remaining] != nil),
              let personal = tables[dartsLeft - 1][remaining] else { return standard }
        guard let standard else { return personal }
        let personalCost = Self.cost(of: personal, outRule: outRule, profile: profile)
        let standardCost = Self.cost(of: standard, outRule: outRule, profile: profile)
        return personalCost + Self.margin < standardCost ? personal : standard
    }

    /// The route of the model when it passes the data gate and the margin, else `nil`.
    /// The standard 3-dart setups of 50 and 101 (Double Out) stay.
    func personalRoute(_ finish: FinishPlanner, remaining: Int, dartsLeft: Int, standard: [Segment]?) -> [Segment]? {
        Self.personalRoute(finish, outRule: outRule, remaining: remaining, dartsLeft: dartsLeft, standard: standard)
    }

    static func personalRoute(_ finish: FinishPlanner, outRule: OutRule, remaining: Int, dartsLeft: Int,
                              standard: [Segment]?) -> [Segment]? {
        guard !(outRule == .double && dartsLeft == 3 && DoubleOutChart.threeDartSetups[remaining] != nil),
              let personal = finish.route(remaining: remaining, dartsLeft: dartsLeft), personal != standard,
              personal.allSatisfy({ finish.model.darts(at: $0) >= SegmentModel.minimumDarts }) else { return nil }
        guard let standard, let first = standard.first else { return personal }
        // The margin uses the finish probability of the visit: the number that the Strategy screen shows.
        // The leave value only orders the routes of the dynamic program.
        let mine = finish.value(aiming: personal[0], remaining: remaining, dartsLeft: dartsLeft, includeLeave: false)
        let theirs = finish.value(aiming: first, remaining: remaining, dartsLeft: dartsLeft, includeLeave: false)
        return mine >= theirs + probabilityMargin ? personal : nil
    }

    // MARK: - Costs

    static func setupCost(_ segment: Segment, profile: CheckoutProfile) -> Int {
        let base = CheckoutCalculator.setupCost(segment)
        guard base != Int.max else { return 1_000 }
        switch segment {
        case .single(let n), .triple(let n):
            return profile.scoringNumber != 20 && n == profile.scoringNumber ? base - scoringBonus : base
        default:
            return base
        }
    }

    static func finishCost(_ segment: Segment, outRule: OutRule, profile: CheckoutProfile) -> Int {
        if outRule == .straight { return setupCost(segment, profile: profile) }
        let base = CheckoutCalculator.finishCost(segment, outRule: outRule)
        guard segment.isDouble else { return base }
        let index = segment == .bull ? 25 : segment.number ?? 0
        return base + Int(((profile.averageRate - profile.doubleRates[index]) * 100).rounded())
    }

    /// The cost of a whole route: the darts, the setup darts and the last dart.
    static func cost(of route: [Segment], outRule: OutRule, profile: CheckoutProfile) -> Int {
        guard let last = route.last else { return Int.max }
        return route.count * dartCost + route.dropLast().reduce(0) { $0 + setupCost($1, profile: profile) }
            + finishCost(last, outRule: outRule, profile: profile)
    }

    // MARK: - Search

    private static let setupSegments: [Segment] =
        (1...20).reversed().map { .triple($0) } + (1...20).reversed().map { .single($0) }
        + [.outerBull, .bull] + (1...20).reversed().map { .double($0) }

    /// Table `[dartsLeft - 1][remaining]`: the cheapest route with at most `dartsLeft` darts.
    private static func makeTables(outRule: OutRule, profile: CheckoutProfile) -> [[[Segment]?]] {
        let maximum = CheckoutCalculator.maximumScore
        let finishers = setupSegments.filter { outRule.finishes(with: $0) }
        var best = [[Segment]?](repeating: nil, count: maximum + 1)
        var bestCost = [Int](repeating: Int.max, count: maximum + 1)

        func consider(_ route: [Segment]) {
            let total = route.reduce(0) { $0 + $1.score }
            guard total <= maximum else { return }
            let cost = cost(of: route, outRule: outRule, profile: profile)
            if cost < bestCost[total] {
                best[total] = route
                bestCost[total] = cost
            }
        }

        var tables: [[[Segment]?]] = []
        for f in finishers { consider([f]) }
        tables.append(best)
        for a in setupSegments { for f in finishers { consider([a, f]) } }
        tables.append(best)
        for (i, a) in setupSegments.enumerated() {
            for b in setupSegments[i...] {
                // The higher setup dart comes first.
                let setup = a.score >= b.score ? [a, b] : [b, a]
                for f in finishers { consider(setup + [f]) }
            }
        }
        tables.append(best)
        return tables
    }
}

extension CheckoutProfile {
    /// Games of the last this many days count two times in the learned profile.
    public static let recentDays = 90

    /// The learned profile of a player (SPEC §6.1, `docs/STATS_DEFINITIONS.md` §3.4), or `nil` with too little
    /// data. It adds the counters of all completed games in `analyses` and gives them to `learned(from:sample:)`.
    ///
    /// - The X01 counters of the X01 games (scoring triples, darts at a finish).
    /// - The darts with a known double ring (K level: Klockan "Doubles only", training) count in the double rates.
    /// - Games of the last `recentDays` days count two times. The minimums count each dart one time.
    /// - A usual scoring target with a number from 1 to 20 (A level) is the scoring number, also without other data.
    public static func learned(playerID: UUID, analyses: [GameAnalysis], now: Date,
                               usualScoringTarget: Segment? = nil) -> CheckoutProfile? {
        let recent = now.addingTimeInterval(-Double(recentDays) * 86_400)
        var weighted = X01Counters()
        var sample = X01Counters()
        for analysis in analyses {
            guard let player = analysis.player(playerID) else { continue }
            var counters = analysis.modeID == X01State.modeID ? player.x01 ?? X01Counters() : X01Counters()
            for dart in player.knownDoubleDarts {
                counters.doubleAttempts[dart.target.number] += 1
                if dart.isHit { counters.doubleHits[dart.target.number] += 1 }
            }
            sample.add(counters)
            weighted.add(counters)
            if analysis.date >= recent { weighted.add(counters) }
        }
        var profile = learned(from: weighted, sample: sample)
        if let number = usualScoringTarget?.number, (1...20).contains(number) {
            profile = profile ?? CheckoutProfile()
            profile?.scoringNumber = number
        }
        return profile
    }
}
