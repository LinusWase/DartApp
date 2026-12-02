import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple
private let miss = Segment.miss

private let anna = UUID()
private let erik = UUID()

private func analysis<C: Encodable>(_ config: C, mode modeID: String = "x01", players: [UUID] = [anna],
                                    _ darts: [Segment]) -> GameAnalysis {
    GameAnalysis.analyze(StatsGameInput(id: UUID(), modeID: modeID, configData: try! JSONEncoder().encode(config),
                                        playerIDs: players, date: Date(timeIntervalSince1970: 0), darts: darts))!
}

private func times(_ visit: [Segment], _ count: Int) -> [Segment] { Array(repeating: visit, count: count).flatMap { $0 } }

@Suite struct AdvancedStatsTests {
    @Test func emptyDataHasNoValues() {
        let stats = AdvancedStats(playerID: anna, analyses: [])
        #expect(stats.completeVisits == 0 && stats.rate100 == nil && stats.rate180 == nil)
        #expect(stats.checkoutEfficiency.attempts == 0 && stats.finishConversion.attempts == 0)
        #expect(stats.bounceBack.attempts == 0 && stats.firstDartAccuracy.attempts == 0)
        #expect(stats.underPressure == nil && stats.pressureDifference == nil && stats.legConsistency.isEmpty)
    }

    @Test func visitRatesAreCumulative() {
        // 180, 140, 60, then one dart of an open visit (not complete).
        let game = analysis(X01Config(startScore: 501), [t(20), t(20), t(20), t(20), t(20), s(20), s(20), s(20), s(20), s(1)])
        let stats = AdvancedStats(playerID: anna, analyses: [game])
        #expect(stats.completeVisits == 3 && stats.visits100 == 2 && stats.visits140 == 2 && stats.visits180 == 1)
        #expect(abs((stats.rate180 ?? 0) - 100.0 / 3) < 1e-9)
    }

    @Test func checkoutEfficiencyAndFinishConversion() {
        let config = X01Config(startScore: 41)
        let games = [
            analysis(config, [s(1), d(20)]),                           // 1 opportunity, finished; stage converted
            analysis(config, times([miss, miss, miss], 2) + [s(1), d(20)]), // 3 opportunities, 1 finished; converted in visit 3
            analysis(config, times([miss, miss, miss], 4)),             // 4 opportunities; stage of 3 visits, not converted
            analysis(config, times([miss, miss, miss], 2)),             // 2 opportunities; stage too short: excluded
        ]
        let stats = AdvancedStats(playerID: anna, analyses: games)
        #expect(stats.checkoutEfficiency == Proportion(successes: 2, attempts: 10))
        #expect(stats.finishConversion == Proportion(successes: 2, attempts: 3))

        let straight = analysis(X01Config(startScore: 41, outRule: .straight), [s(1), s(20), s(20)])
        #expect(AdvancedStats(playerID: anna, analyses: [straight]).checkoutEfficiency.attempts == 0,
                "Straight Out has no checkout opportunities")
    }

    @Test func bounceBackUsesThePlayersOwnPercentiles() {
        // Scoring visits of one leg: 60 60 0 60 60 3 60 60 60 60. Sorted: 0 3 60…: P20 = 3, median = 60.
        // The bad visit (0) is followed by 60: a bounce-back.
        let sixty = [s(20), s(20), s(20)], zero = [miss, miss, miss], three = [s(1), s(1), s(1)]
        let good = analysis(X01Config(startScore: 901), times(sixty, 2) + zero + times(sixty, 2) + three + times(sixty, 4))
        #expect(AdvancedStats(playerID: anna, analyses: [good]).bounceBack == Proportion(successes: 1, attempts: 1))
        // 60 60 0 3 60 60 60 60 60 60: the bad visit is followed by 3, below the median.
        let bad = analysis(X01Config(startScore: 901), times(sixty, 2) + zero + three + times(sixty, 6))
        #expect(AdvancedStats(playerID: anna, analyses: [bad]).bounceBack == Proportion(successes: 0, attempts: 1))
    }

    @Test func pressureSplitsTheScoringVisits() {
        // Anna 0, Erik 180, Anna 0, Erik 180 (141 left: on a finish), Anna 180 under pressure.
        let game = analysis(X01Config(startScore: 501), players: [anna, erik],
                            [miss, miss, miss, t(20), t(20), t(20), miss, miss, miss, t(20), t(20), t(20),
                             t(20), t(20), t(20)])
        let stats = AdvancedStats(playerID: anna, analyses: [game])
        #expect(stats.underPressure?.count == 1 && stats.underPressure?.mean == 180)
        #expect(stats.withoutPressure?.count == 2 && stats.withoutPressure?.mean == 0)
        #expect(stats.pressureDifference == nil, "Below the gate of 30 visits in each group")
    }

    @Test func legConsistencyPerStartScore() {
        let games = [analysis(X01Config(startScore: 41), [s(1), d(20)]),
                     analysis(X01Config(startScore: 41), [miss, s(1), d(20)]),
                     analysis(X01Config(startScore: 101), [t(20), s(1), d(20)])]
        let legs = AdvancedStats(playerID: anna, analyses: games).legConsistency
        #expect(legs.map(\.startScore) == [41, 101])
        #expect(legs[0].darts.mean == 2.5 && legs[0].darts.standardDeviation == 0.5 && legs[0].darts.count == 2)
    }

    @Test func firstDartAccuracyUsesKnownTargetsOnly() {
        // Shanghai round 1: 1 (hit), round 2: miss first. X01 darts have no known target.
        let shanghai = analysis(ShanghaiConfig(rounds: 2), mode: "shanghai", [s(1), miss, miss, miss, s(2), s(2)])
        let x01 = analysis(X01Config(startScore: 501), [t(20), t(20), t(20)])
        #expect(AdvancedStats(playerID: anna, analyses: [shanghai, x01]).firstDartAccuracy
                == Proportion(successes: 1, attempts: 2))
    }
}
