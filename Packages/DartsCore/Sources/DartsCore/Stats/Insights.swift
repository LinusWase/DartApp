import Foundation

/// One insight (A3, A9, `docs/STATS_DEFINITIONS.md` §3.4): a claim that passed its gate. The app makes the
/// text from `kind`; the numbers, the sample and the confidence come from here.
public struct Insight: Hashable, Sendable, Identifiable {
    /// The candidates of §3.4. The order of the cases is the order of the tables (ties in the ranking).
    public enum Kind: String, Hashable, Sendable, CaseIterable {
        /// `SI-BESTAVG`, `SI-BESTCO`, `SI-BESTCOEFF`: the best value in 30 days (session only).
        case bestAverage, bestCheckout, bestCheckoutEfficiency
        /// `SI-DBLUP`, `SI-AVGUP` (session only).
        case doublesUp, scoringUp
        /// `SI-DBLDOWN`, `SI-AVGDOWN` (session only).
        case doublesDown, scoringDown
        /// `WK-DBL`, `WK-CO`, `WK-F9`, `WK-4060`, `WK-FDA`, `WK-CONS`, `WK-FINDROP`.
        case weakDouble, checkoutDrop, slowStart, weakFinish41to60, firstDart, inconsistent, finishDrop

        public var isWeakness: Bool {
            switch self {
            case .weakDouble, .checkoutDrop, .slowStart, .weakFinish41to60, .firstDart, .inconsistent, .finishDrop: true
            default: false
            }
        }

        /// True for the kinds that tell about a drop or a weakness.
        public var isNegative: Bool { isWeakness || self == .doublesDown || self == .scoringDown }
    }

    public var kind: Kind
    /// The double of `weakDouble` ("D16", "Bull"), else `nil`.
    public var subject: String?
    /// The value of the player, in the unit of the kind:
    /// - a rate 0...1: `weakDouble`, `checkoutDrop`, `weakFinish41to60`, `finishDrop`, `bestCheckout`,
    ///   `bestCheckoutEfficiency`, `doublesUp`, `doublesDown`
    /// - a 3-dart average: `bestAverage`, `slowStart` (first 9 darts)
    /// - mean points of a visit: `scoringUp`, `scoringDown`
    /// - points per dart: `firstDart` (dart 1)
    /// - the coefficient of variation: `inconsistent`
    public var value: Double
    /// The value to compare with, in the same unit: the other doubles, the earlier period, the later visits,
    /// the 2–40 conversion, darts 2 and 3, the "streaky" limit, or the best other session.
    public var reference: Double
    /// The sample of `value` (attempts, darts, visits, opportunities or stages).
    public var sample: Int
    /// The sample of `reference` (for the `best*` kinds: the count of compared sessions).
    public var referenceSample: Int
    public var gate: Gate
    /// The confidence of the claim (§1.7), or `nil` for a plain description (`best*`, `inconsistent`).
    public var confidence: Confidence?
    /// `WK-*`: darts lost per 10 legs. Else 0.
    public var impact: Double

    public init(kind: Kind, subject: String? = nil, value: Double, reference: Double, sample: Int,
                referenceSample: Int, gate: Gate, confidence: Confidence?, impact: Double) {
        self.kind = kind
        self.subject = subject
        self.value = value
        self.reference = reference
        self.sample = sample
        self.referenceSample = referenceSample
        self.gate = gate
        self.confidence = confidence
        self.impact = impact
    }

    /// The identity of the insight type: the kind and the subject (rotation, lists).
    public var id: String { subject.map { "\(kind.rawValue).\($0)" } ?? kind.rawValue }

    /// How strong the claim is, for the rotation: higher is better for a positive kind, a larger drop or impact
    /// for a negative kind.
    var strength: Double {
        switch kind {
        case .doublesDown, .scoringDown: reference - value
        case .inconsistent: value
        default: kind.isWeakness ? impact : value
        }
    }
}

extension Confidence {
    /// The label of a difference of two means (§3.4): `z = |a − b| ÷ √(SE_a² + SE_b²)`; high from 4, medium from 3,
    /// else low.
    init(_ a: MeanEstimate, _ b: MeanEstimate) {
        let se = (a.standardError * a.standardError + b.standardError * b.standardError).squareRoot()
        let z = se == 0 ? .infinity : abs(a.mean - b.mean) / se
        self = z >= 4 ? .high : z >= 3 ? .medium : .low
    }
}

public enum Insights {
    /// At most this many insights show.
    public static let maximum = 3
    /// `WK-CO` and `WK-FINDROP` of the profile compare with this many days before the period.
    public static let profileBeforeDays = 90
    /// Session insights compare with this many days before the session.
    public static let sessionBeforeDays = 30
    /// The rotation looks at this many sessions before the session.
    public static let rotationSessions = 3

    /// The gates of §3.4 that are not standard gates.
    public static let checkoutDropGate = Gate(20)
    public static let finishDropGate = Gate(20)
    public static let firstDartGate = Gate(50)
    public static let bestCheckoutGate = Gate(10)
    public static let bestCheckoutEfficiencyGate = Gate(5)
    public static let sessionDoublesGate = Gate(10)

    // MARK: Profile (A3)

    /// The insights of the player profile: the `WK-*` candidates of the period, by impact, at most 3.
    /// - Parameters:
    ///   - analyses: all analyses of all players.
    ///   - range: the profile period, or `nil` for all time (then `WK-CO` and `WK-FINDROP` do not apply).
    public static func profile(playerID: UUID, analyses: [GameAnalysis], range: Range<Date>?,
                               calendar: Calendar = .current) -> [Insight] {
        let x01 = analyses.filter { $0.modeID == X01State.modeID && $0.player(playerID) != nil }
        let current = x01.filter { range?.contains($0.date) ?? true }
        let before = range.map { range in
            let start = calendar.date(byAdding: .day, value: -profileBeforeDays, to: range.lowerBound)!
            return x01.filter { (start..<range.lowerBound).contains($0.date) }
        }
        return limit(weaknesses(playerID: playerID, current: current, before: before))
    }

    /// At most 3; `WK-CONS` only when fewer than 3 other candidates pass.
    static func limit(_ weaknesses: [Insight]) -> [Insight] {
        let others = weaknesses.filter { $0.kind != .inconsistent }
        let result = others.count < maximum ? weaknesses : others
        return Array(result.prefix(maximum))
    }

    /// The `WK-*` candidates that pass, by impact (highest first, ties in table order).
    /// - Parameter before: the games of the earlier period for `WK-CO` and `WK-FINDROP`, or `nil`.
    static func weaknesses(playerID: UUID, current: [GameAnalysis], before: [GameAnalysis]?) -> [Insight] {
        let games = current.filter { $0.modeID == X01State.modeID }
        let players = games.compactMap { $0.player(playerID) }
        let counters = players.compactMap(\.x01)
        let legs = counters.reduce(0) { $0 + $1.legsPlayed }
        let points = counters.reduce(0) { $0 + $1.points }, darts = counters.reduce(0) { $0 + $1.darts }
        guard legs >= 1, points > 0, darts > 0 else { return [] }
        let ppd = Double(points) / Double(darts)
        func impact(_ dartsLost: Double) -> Double { dartsLost * 10 / Double(legs) }
        var result: [Insight] = []

        // WK-DBL: the weak double with the largest impact.
        let zones = HotColdZones(playerID: playerID, analyses: games)
        let weakDoubles = zones.doubles.filter { $0.kind == .weak }.compactMap { zone -> Insight? in
            guard let p = zone.proportion.rate, let others = zone.others.rate, others > 0 else { return nil }
            return Insight(kind: .weakDouble, subject: zone.label, value: p, reference: others,
                           sample: zone.proportion.attempts, referenceSample: zone.others.attempts,
                           gate: .strengthWeakness, confidence: zone.proportion.confidence,
                           impact: impact(Double(zone.proportion.attempts) * (1 - p / others)))
        }
        if let worst = weakDoubles.max(by: { $0.impact < $1.impact }) { result.append(worst) }

        // WK-CO and WK-FINDROP: against the earlier period.
        let advanced = AdvancedStats(playerID: playerID, analyses: games)
        let earlier = before.map { AdvancedStats(playerID: playerID, analyses: $0.filter { $0.modeID == X01State.modeID }) }
        func drop(_ kind: Insight.Kind, _ now: Proportion, _ then: Proportion?, gate: Gate) -> Insight? {
            guard let then, gate.passes(now.attempts), gate.passes(then.attempts), Difference(now, then) == .lower,
                  let r = now.rate, let previous = then.rate else { return nil }
            return Insight(kind: kind, value: r, reference: previous, sample: now.attempts,
                           referenceSample: then.attempts, gate: gate, confidence: now.confidence,
                           impact: impact(Double(now.attempts) * (previous - r) * 3))
        }
        if let insight = drop(.checkoutDrop, advanced.checkoutEfficiency, earlier?.checkoutEfficiency,
                              gate: checkoutDropGate) {
            result.append(insight)
        }

        // WK-F9: the first 3 visits of each leg against the later visits of the same legs (complete scoring
        // visits, busts count 0).
        var first: [Double] = [], later: [Double] = []
        // WK-FDA: dart 1 against the mean of darts 2 and 3 of the complete scoring visits.
        var dart1: [Double] = [], darts23: [Double] = []
        var finishing = (low: Proportion(), mid: Proportion())
        for game in games {
            guard let player = game.player(playerID) else { continue }
            let checkoutGame = game.x01OutRule.map { $0 != .straight } ?? false
            var leg: (set: Int, leg: Int)?
            var index = 0
            for visit in player.x01Visits {
                if leg.map({ $0.set != visit.setIndex || $0.leg != visit.legIndex }) ?? true {
                    leg = (visit.setIndex, visit.legIndex)
                    index = 0
                }
                defer { index += 1 }
                if checkoutGame, visit.phase == .finish {
                    if (2...40).contains(visit.startRemaining) { finishing.low.record(hit: visit.isCheckout) }
                    if (41...60).contains(visit.startRemaining) { finishing.mid.record(hit: visit.isCheckout) }
                }
                guard visit.phase == .scoring, visit.isComplete else { continue }
                let points = Double(visit.isBust ? 0 : visit.points)
                if index < 3 { first.append(points) } else { later.append(points) }
                let segments = visit.darts.segments
                dart1.append(Double(segments[0].score))
                darts23.append(Double(segments[1].score + segments[2].score) / 2)
            }
        }
        if let f = MeanEstimate(first), let l = MeanEstimate(later), Gate.visits.passes(f.count),
           Gate.visits.passes(l.count), Difference(f, l) == .lower {
            result.append(Insight(kind: .slowStart, value: f.mean, reference: l.mean, sample: f.count,
                                  referenceSample: l.count, gate: .visits, confidence: Confidence(f, l),
                                  impact: impact(Double(legs) * 9 * (l.mean - f.mean) / 3 / ppd)))
        }

        // WK-4060
        if Gate.strengthWeakness.passes(finishing.mid.attempts), Gate.strengthWeakness.passes(finishing.low.attempts),
           Difference(finishing.mid, finishing.low) == .lower, let mid = finishing.mid.rate,
           let low = finishing.low.rate {
            result.append(Insight(kind: .weakFinish41to60, value: mid, reference: low,
                                  sample: finishing.mid.attempts, referenceSample: finishing.low.attempts,
                                  gate: .strengthWeakness, confidence: finishing.mid.confidence,
                                  impact: impact(Double(finishing.mid.attempts) * (low - mid) * 3)))
        }

        // WK-FDA
        if firstDartGate.passes(dart1.count), let m1 = MeanEstimate(dart1), let m23 = MeanEstimate(darts23),
           Difference(m1, m23) == .lower {
            result.append(Insight(kind: .firstDart, value: m1.mean, reference: m23.mean, sample: m1.count,
                                  referenceSample: m23.count, gate: firstDartGate, confidence: Confidence(m1, m23),
                                  impact: impact(Double(m1.count) * (m23.mean - m1.mean) / ppd)))
        }

        // WK-CONS
        let consistency = Consistency(visits: players.flatMap(\.x01Visits))
        if consistency.label == .streaky, let cv = consistency.coefficientOfVariation {
            result.append(Insight(kind: .inconsistent, value: cv, reference: Consistency.variableLimit,
                                  sample: consistency.visits, referenceSample: 0, gate: Consistency.gate,
                                  confidence: nil, impact: 0))
        }

        // WK-FINDROP
        if let insight = drop(.finishDrop, advanced.finishConversion, earlier?.finishConversion, gate: finishDropGate) {
            result.append(insight)
        }
        // A stable sort: equal impacts keep the table order.
        return result.enumerated().sorted { a, b in
            a.element.impact != b.element.impact ? a.element.impact > b.element.impact : a.offset < b.offset
        }.map(\.element)
    }

    // MARK: Session (A9)

    /// The insights of the session of the player on the day of `day`, at most 3, after the rotation.
    /// - Parameter analyses: all analyses in date order.
    public static func session(playerID: UUID, day: Date, analyses: [GameAnalysis],
                               calendar: Calendar = .current) -> [Insight] {
        let sessions = Sessions.sessions(of: playerID, in: analyses, calendar: calendar)
        let start = calendar.startOfDay(for: day)
        guard let index = sessions.firstIndex(where: { $0.day == start }) else { return [] }
        let candidates = sessionCandidates(playerID: playerID, sessions: sessions, index: index, calendar: calendar)
        // Rotation: a type that passed in one of the previous sessions shows again only with a stronger value.
        let earlier = sessions[max(0, index - rotationSessions)..<index].indices.flatMap {
            sessionCandidates(playerID: playerID, sessions: sessions, index: $0, calendar: calendar)
        }
        let shown = candidates.filter { insight in
            earlier.filter { $0.id == insight.id }.allSatisfy { insight.strength > $0.strength }
        }
        return Array(shown.prefix(maximum))
    }

    /// All candidates of one session that pass their test, in the order of §3.4 (no rotation, no limit).
    static func sessionCandidates(playerID: UUID, sessions: [PlayerSession], index: Int,
                                  calendar: Calendar) -> [Insight] {
        let session = sessions[index]
        let start = calendar.date(byAdding: .day, value: -sessionBeforeDays, to: session.day)!
        let previousSessions = sessions[..<index].filter { $0.day >= start }
        let previous = previousSessions.flatMap(\.games).filter { $0.modeID == X01State.modeID }
        let games = session.games.filter { $0.modeID == X01State.modeID }
        guard !games.isEmpty else { return [] }

        func counters(_ games: [GameAnalysis]) -> X01Counters {
            games.compactMap { $0.player(playerID)?.x01 }.reduce(into: X01Counters()) { total, c in
                total.points += c.points
                total.darts += c.darts
                total.finishDarts += c.finishDarts
                total.checkoutLegs += c.checkoutLegs
                for i in total.doubleHits.indices {
                    total.doubleHits[i] += c.doubleHits[i]
                    total.doubleAttempts[i] += c.doubleAttempts[i]
                }
            }
        }
        var best: [Insight] = [], up: [Insight] = [], down: [Insight] = []

        // SI-BEST*: (value, sample) of a set of games.
        func bestInsight(_ kind: Insight.Kind, gate: Gate, _ value: ([GameAnalysis]) -> (Double?, Int)) {
            let (current, sample) = value(games)
            guard let current, gate.passes(sample) else { return }
            let others = previousSessions.compactMap { other -> Double? in
                let (v, n) = value(other.games.filter { $0.modeID == X01State.modeID })
                return gate.passes(n) ? v : nil
            }
            guard let top = others.max(), current > top else { return }
            best.append(Insight(kind: kind, value: current, reference: top, sample: sample,
                                referenceSample: others.count, gate: gate, confidence: nil, impact: 0))
        }
        bestInsight(.bestAverage, gate: .sessionDarts) { games in
            let c = counters(games)
            return (c.darts == 0 ? nil : Double(c.points) / Double(c.darts) * 3, c.darts)
        }
        bestInsight(.bestCheckout, gate: bestCheckoutGate) { games in
            let c = counters(games)
            return (c.finishDarts == 0 ? nil : Double(c.checkoutLegs) / Double(c.finishDarts), c.finishDarts)
        }
        bestInsight(.bestCheckoutEfficiency, gate: bestCheckoutEfficiencyGate) { games in
            let coeff = AdvancedStats(playerID: playerID, analyses: games).checkoutEfficiency
            return (coeff.rate, coeff.attempts)
        }

        // SI-DBLUP / SI-DBLDOWN
        func doubles(_ games: [GameAnalysis]) -> Proportion {
            let c = counters(games)
            return Proportion(successes: c.doubleHits.reduce(0, +), attempts: c.doubleAttempts.reduce(0, +))
        }
        let sessionDoubles = doubles(games), previousDoubles = doubles(previous)
        if sessionDoublesGate.passes(sessionDoubles.attempts), let r = sessionDoubles.rate,
           let p = previousDoubles.rate {
            let difference = Difference(sessionDoubles, previousDoubles)
            if difference != .unclear {
                let insight = Insight(kind: difference == .higher ? .doublesUp : .doublesDown, value: r, reference: p,
                                      sample: sessionDoubles.attempts, referenceSample: previousDoubles.attempts,
                                      gate: sessionDoublesGate, confidence: sessionDoubles.confidence, impact: 0)
                if difference == .higher { up.append(insight) } else { down.append(insight) }
            }
        }

        // SI-AVGUP / SI-AVGDOWN: the complete scoring visits, busts count 0.
        func scoring(_ games: [GameAnalysis]) -> MeanEstimate? {
            MeanEstimate(games.compactMap { $0.player(playerID) }.flatMap(\.x01Visits)
                .filter { $0.phase == .scoring && $0.isComplete }.map { Double($0.isBust ? 0 : $0.points) })
        }
        if let now = scoring(games), let then = scoring(previous), Gate.visits.passes(now.count),
           Gate.visits.passes(then.count) {
            let difference = Difference(now, then)
            if difference != .unclear {
                let insight = Insight(kind: difference == .higher ? .scoringUp : .scoringDown, value: now.mean,
                                      reference: then.mean, sample: now.count, referenceSample: then.count,
                                      gate: .visits, confidence: Confidence(now, then), impact: 0)
                if difference == .higher { up.append(insight) } else { down.append(insight) }
            }
        }

        let weak = limit(weaknesses(playerID: playerID, current: games, before: previous))
        return best + up + down + weak
    }
}
