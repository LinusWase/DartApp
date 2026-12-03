import Foundation
import Testing
@testable import DartsCore

/// E1 (expected points per dart at a scoring target) and the E2 comparison of checkout routes.
@Suite struct StrategyTests {
    let anna = UUID()

    /// Target practice drills with `darts` darts at `target` (30 darts in each drill, the limit is 90),
    /// which land as given in `pattern` (repeated).
    func drills(_ target: Segment, darts: Int, pattern: [Segment]) -> [GameAnalysis] {
        let segments = (0..<darts).map { pattern[$0 % pattern.count] }
        return stride(from: 0, to: darts, by: 30).map { start in
            let chunk = Array(segments[start..<min(start + 30, darts)])
            let config = DrillConfig(kind: .targetPractice, targets: [target], dartsPerTarget: chunk.count)
            let input = StatsGameInput(id: UUID(), modeID: DrillState.modeID, configData: try! JSONEncoder().encode(config),
                                       playerIDs: [anna], date: .now, darts: chunk)
            return GameAnalysis.analyze(input)!
        }
    }

    @Test func clearlyHigherTarget() {
        // T19: one triple in 2 darts, else 19 (mean 38). T20: one triple in 10, else 1 (mean 6.9).
        let t19 = drills(.triple(19), darts: 120, pattern: [.triple(19), .single(19)])
        let t20 = drills(.triple(20), darts: 120, pattern: [.triple(20)] + Array(repeating: .single(1), count: 9))
        let result = ScoringTargets.calculate(playerID: anna, analyses: t19 + t20)
        let entry19 = result.entries.first { $0.target == .triple(19) }!
        #expect(entry19.darts == 120 && entry19.passesGate && entry19.assumedDarts == 0)
        #expect(abs(entry19.mean - 38) < 1e-9)
        #expect(entry19.interval.contains(38))
        #expect(result.best == .triple(19))
    }

    @Test func belowTheGateNoClaim() {
        let t19 = drills(.triple(19), darts: 60, pattern: [.triple(19)])
        let t20 = drills(.triple(20), darts: 60, pattern: [.single(1)])
        let result = ScoringTargets.calculate(playerID: anna, analyses: t19 + t20)
        #expect(result.entries.count == 2 && result.entries.allSatisfy { !$0.passesGate })
        #expect(result.best == nil)
    }

    @Test func overlappingIntervalsNoClaim() {
        let a = drills(.triple(19), darts: 100, pattern: [.triple(19), .single(19), .single(7), .single(3)])
        let b = drills(.triple(20), darts: 100, pattern: [.triple(20), .single(20), .single(1), .single(5)])
        let result = ScoringTargets.calculate(playerID: anna, analyses: a + b)
        #expect(result.best == nil)
    }

    @Test func doublesAreNoScoringTargets() {
        let d16 = drills(.double(16), darts: 120, pattern: [.double(16)])
        #expect(ScoringTargets.calculate(playerID: anna, analyses: d16).entries.isEmpty)
    }

    @Test func comparisonWithoutDataIsEmpty() {
        #expect(CheckoutComparison.calculate(playerID: anna, analyses: []).entries.isEmpty)
    }

    @Test func comparisonForAStrongDouble() {
        // Many darts at D16 (60 % hits) and D20 (5 %), and at the setup singles.
        var games = drills(.double(16), darts: 210, pattern: [.double(16), .double(16), .double(16), .single(16), .miss])
        games += drills(.double(20), darts: 210, pattern: Array(repeating: .miss, count: 19) + [.double(20)])
        for n in [4, 8, 12, 20] { games += drills(.single(n), darts: 90, pattern: [.single(n)]) }
        let comparison = CheckoutComparison.calculate(playerID: anna, analyses: games)
        let forty = comparison.entries.first { $0.remaining == 40 }
        #expect(forty?.standard == [.double(20)])
        #expect(forty?.personal.last == .double(16))
        #expect((forty?.personalProbability ?? 0) > (forty?.standardProbability ?? 1))
        #expect(comparison.entries.allSatisfy { $0.personal != $0.standard })
        // The shown probabilities are the numbers that decide: each personal route is clearly better.
        #expect(comparison.entries.allSatisfy {
            $0.personalProbability >= $0.standardProbability + CheckoutPlanner.probabilityMargin - 1e-9
        })
    }

    @Test func bestMustBeClearOfEveryOtherTarget() {
        // T20: mean 40 with 400 darts (range about 38.0–42.0). T19 at D19 each time: mean 38, no spread.
        // T18: mean 36 with a wide range up to about 41: it overlaps T20, so no target is clearly best.
        let t20 = drills(.triple(20), darts: 420, pattern: [.triple(20), .single(20)])
        let t19 = drills(.triple(19), darts: 120, pattern: [.double(19)])
        let t18 = drills(.triple(18), darts: 120, pattern: [.triple(18), .triple(18), .miss])
        let result = ScoringTargets.calculate(playerID: anna, analyses: t20 + t19 + t18)
        #expect(result.entries.allSatisfy { $0.passesGate })
        #expect(result.best == nil)
        #expect(ScoringTargets.calculate(playerID: anna, analyses: t20 + t19).best == .triple(20))
    }

    @Test func assumedDartsAtTheUsualTarget() {
        // Two complete scoring visits in X01 (T20 20 1): 6 assumed darts at T20.
        let config = X01Config(startScore: 501)
        let input = StatsGameInput(id: UUID(), modeID: X01State.modeID, configData: try! JSONEncoder().encode(config),
                                   playerIDs: [anna], date: .now,
                                   darts: [.triple(20), .single(20), .single(1), .triple(20), .single(20), .single(1)])
        let game = GameAnalysis.analyze(input)!
        #expect(ScoringTargets.calculate(playerID: anna, analyses: [game]).entries.isEmpty, "No usual target")
        let result = ScoringTargets.calculate(playerID: anna, analyses: [game], usualTarget: .triple(20))
        #expect(result.entries.count == 1)
        let entry = result.entries[0]
        #expect(entry.target == .triple(20) && entry.darts == 6 && entry.assumedDarts == 6)
        #expect(abs(entry.mean - 27) < 1e-9)
        #expect(ScoringTargets.calculate(playerID: anna, analyses: [game], usualTarget: .double(20)).entries.isEmpty,
                "A double is no scoring target")
    }

    @Test func noDataGivesNoEntries() {
        let result = ScoringTargets.calculate(playerID: anna, analyses: [], usualTarget: .triple(20))
        #expect(result.entries.isEmpty && result.best == nil)
    }
}
