import Foundation

/// The advanced statistics of one player (A8, `docs/STATS_DEFINITIONS.md` §3.3). The X01 parts use only
/// X01 games; first-dart accuracy uses the K darts of all modes in `analyses`. No legacy data.
public struct AdvancedStats: Hashable, Sendable {
    /// `A8-FDA`: first darts of visits with a known target that hit the target number.
    public var firstDartAccuracy = Proportion()
    /// `A8-COEFF`: checkout opportunities (Double Out and Master Out) finished in that visit.
    public var checkoutEfficiency = Proportion()
    /// `A8-PRESS`: points of the complete scoring visits that start while another player is on a finish,
    /// and of the other complete scoring visits. Busts count 0. `nil` without visits.
    public var underPressure: MeanEstimate?
    public var withoutPressure: MeanEstimate?
    /// `A8-FIN`: finish stages converted within 3 own visits.
    public var finishConversion = Proportion()
    /// `A8-BOUNCE`: bad visits followed by a visit at or above the median in the same leg.
    public var bounceBack = Proportion()
    /// `A8-R100` / `A8-R140` / `A8-R180`: complete visits (busts in the denominator, also a bust of 1 or 2 darts).
    public var completeVisits = 0
    public var visits100 = 0
    public var visits140 = 0
    public var visits180 = 0
    /// `A8-LEGC`: the darts of the won legs, for each start score, in start score order.
    public var legConsistency: [LegConsistency] = []

    public struct LegConsistency: Hashable, Sendable {
        public var startScore: Int
        public var darts: MeanEstimate
    }

    /// The gates of §3.3.
    public static let checkoutEfficiencyGate = Gate(20)
    public static let finishConversionGate = Gate(20)
    public static let bounceBackGate = Gate(30)
    public static let legConsistencyGate = Gate(10)

    /// `A8-PRESS` as a claim: `nil` below the gate (`G-VIS` for both groups), else the difference of the
    /// visits under pressure against the others.
    public var pressureDifference: Difference? {
        guard let underPressure, let withoutPressure, Gate.visits.passes(underPressure.count),
              Gate.visits.passes(withoutPressure.count) else { return nil }
        return Difference(underPressure, withoutPressure)
    }

    /// `self`, or `nil` without X01 visits and without darts at a known target.
    public var nonEmpty: AdvancedStats? { completeVisits == 0 && firstDartAccuracy.attempts == 0 ? nil : self }

    /// The 100+, 140+ and 180 rates in percent, or `nil` without complete visits.
    public var rate100: Double? { rate(visits100) }
    public var rate140: Double? { rate(visits140) }
    public var rate180: Double? { rate(visits180) }

    private func rate(_ count: Int) -> Double? {
        completeVisits == 0 ? nil : Double(count) / Double(completeVisits) * 100
    }

    public init(playerID: UUID, analyses: [GameAnalysis]) {
        var pressure: [Double] = [], calm: [Double] = []
        var legDarts: [Int: [Double]] = [:]
        // The scoring visits of each leg in order, for the bounce-back rate (complete, not bust).
        var scoringLegs: [[Int]] = []

        for game in analyses {
            guard let player = game.player(playerID) else { continue }
            // Training visits do not follow the targets, so their first darts are left out.
            for dart in player.targetedDarts where !game.isTraining && dart.level == .known && dart.dartInVisit == 0 {
                firstDartAccuracy.record(hit: dart.target.isNumberHit(by: dart.segment))
            }
            guard game.modeID == X01State.modeID, let x01 = player.x01 else { continue }
            let checkoutGame = game.x01OutRule.map { $0 != .straight } ?? false
            if let start = game.x01StartScore(of: playerID) {
                legDarts[start, default: []] += x01.wonLegDarts.map(Double.init)
            }

            var legs: [[X01VisitSummary]] = []
            for visit in player.x01Visits {
                if let last = legs.last?.last, last.setIndex == visit.setIndex, last.legIndex == visit.legIndex {
                    legs[legs.count - 1].append(visit)
                } else {
                    legs.append([visit])
                }
                // A bust of 1 or 2 darts ends the visit: it counts as a complete visit with 0 points.
                if visit.isComplete || visit.isBust {
                    completeVisits += 1
                    let points = visit.isBust ? 0 : visit.points
                    if points >= 100 { visits100 += 1 }
                    if points >= 140 { visits140 += 1 }
                    if points == 180 { visits180 += 1 }
                    if visit.isComplete, visit.phase == .scoring {
                        if visit.opponentOnFinish { pressure.append(Double(points)) } else { calm.append(Double(points)) }
                    }
                }
                if checkoutGame, visit.phase == .finish { checkoutEfficiency.record(hit: visit.isCheckout) }
            }
            for leg in legs {
                // A finish stage starts at the first visit of the leg in the finish phase.
                if let start = leg.firstIndex(where: { $0.phase == .finish }) {
                    let stage = leg[start...].prefix(3)
                    if stage.contains(where: \.isCheckout) {
                        finishConversion.record(hit: true)
                    } else if stage.count == 3 {
                        finishConversion.record(hit: false)
                    } // else: the leg ended before 3 own visits without a finish of the player: excluded.
                }
                scoringLegs.append(leg.filter { $0.phase == .scoring && $0.isComplete && !$0.isBust }.map(\.points))
            }
        }
        underPressure = MeanEstimate(pressure)
        withoutPressure = MeanEstimate(calm)
        legConsistency = legDarts.keys.sorted().compactMap { start in
            MeanEstimate(legDarts[start]!).map { LegConsistency(startScore: start, darts: $0) }
        }

        // Bounce-back: a bad visit is below the player's own 20th percentile; the next scoring visit of the
        // same leg bounces back when it is at or above the median.
        let all = scoringLegs.flatMap { $0 }.sorted()
        if !all.isEmpty {
            let low = Consistency.percentile(all, 0.20), median = Consistency.percentile(all, 0.50)
            for leg in scoringLegs {
                for (index, points) in leg.enumerated().dropLast() where points < low {
                    bounceBack.record(hit: leg[index + 1] >= median)
                }
            }
        }
    }
}
