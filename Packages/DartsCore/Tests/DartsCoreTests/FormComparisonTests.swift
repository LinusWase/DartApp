import Foundation
import Testing
@testable import DartsCore

/// The form of the game in progress against the all-time value (scoreboard colours).
@Suite struct FormComparisonTests {
    private let anna = UUID()
    private let erik = UUID()
    private let enough = FormBaseline(value: 30, darts: 300)

    private func trend(_ current: Double, gameDarts: Int = 90, baseline: FormBaseline? = nil) -> FormTrend? {
        FormComparison.trend(current: current, gameDarts: gameDarts, baseline: baseline ?? enough,
                             threshold: FormComparison.x01Threshold, gameGate: FormComparison.x01GameGate)
    }

    @Test func constants() {
        #expect(FormComparison.x01Threshold == 1.0)
        #expect(FormComparison.cricketThreshold == 0.1)
        #expect(FormComparison.x01GameGate.minimum == 90)
        #expect(FormComparison.cricketGameGate.minimum == 30)
        #expect(FormComparison.allTimeGate.minimum == 300)
    }

    @Test func thresholds() {
        #expect(trend(31) == .above)
        #expect(trend(40) == .above)
        #expect(trend(30.5) == .level)
        #expect(trend(30) == .level)
        #expect(trend(29.5) == .level)
        #expect(trend(29) == .below)
        #expect(trend(12) == .below)
    }

    @Test func notEnoughData() {
        #expect(trend(40, gameDarts: 89) == nil)
        #expect(trend(40, baseline: FormBaseline(value: 30, darts: 299)) == nil)
        #expect(FormComparison.trend(current: nil, gameDarts: 120, baseline: enough, threshold: 1,
                                     gameGate: FormComparison.x01GameGate) == nil)
        #expect(FormComparison.trend(current: 40, gameDarts: 120, baseline: nil, threshold: 1,
                                     gameGate: FormComparison.x01GameGate) == nil)
    }

    @Test func cricketThreshold() {
        let baseline = FormBaseline(value: 2.0, darts: 300)
        func cricket(_ mpr: Double, darts: Int = 30) -> FormTrend? {
            FormComparison.trend(current: mpr, gameDarts: darts, baseline: baseline,
                                 threshold: FormComparison.cricketThreshold, gameGate: FormComparison.cricketGameGate)
        }
        #expect(cricket(2.125) == .above)
        #expect(cricket(2.125, darts: 29) == nil)
        #expect(cricket(2.0625) == .level)
        #expect(cricket(1.875) == .below)
    }

    private func analysis<C: Encodable>(_ mode: String, _ config: C, _ darts: [Segment]) -> GameAnalysis {
        GameAnalysis.analyze(StatsGameInput(id: UUID(), modeID: mode, configData: try! JSONEncoder().encode(config),
                                            playerIDs: [anna, erik], date: Date(timeIntervalSinceReferenceDate: 800_000_000),
                                            darts: darts))!
    }

    @Test func x01BaselineUsesAllX01GamesAndTheOldAppStats() throws {
        // Anna: 60 + 60, Erik: 3 + 3 (2 visits each, 501 and 301; nobody finishes).
        let visit60: [Segment] = [.single(20), .single(20), .single(20)]
        let visit3: [Segment] = [.single(1), .single(1), .single(1)]
        let x01 = [analysis("x01", X01Config(startScore: 501), visit60 + visit3 + visit60 + visit3),
                   analysis("x01", X01Config(startScore: 301), visit60 + visit3 + visit60 + visit3)]
        // Cricket darts never count in the X01 average.
        let cricket = analysis("cricket", CricketConfig(), [.triple(20), .triple(20), .triple(20)])
        let baselines = FormComparison.x01Baselines(x01 + [cricket], legacy: [:], playerIDs: [anna, erik])
        #expect(baselines[anna] == FormBaseline(value: 60, darts: 12))
        #expect(baselines[erik] == FormBaseline(value: 3, darts: 12))

        // The old-app stats (900 darts at 40) add to the X01 numbers.
        let withLegacy = FormComparison.x01Baselines(x01, legacy: [anna: LegacyStatsTests.sample], playerIDs: [anna])
        let annaBaseline = try #require(withLegacy[anna])
        #expect(annaBaseline.darts == 912)
        #expect(abs(annaBaseline.value - (Double(240 + 12_000) / 912 * 3)) < 0.0001)
    }

    @Test func trainingGamesAreNotInTheX01Baseline() {
        let single: (String, Data) -> GameAnalysis = { mode, config in
            GameAnalysis.analyze(StatsGameInput(id: UUID(), modeID: mode, configData: config, playerIDs: [anna],
                                                date: Date(timeIntervalSinceReferenceDate: 800_000_000),
                                                darts: [.triple(20), .triple(20), .triple(20)]))!
        }
        let trainer = single(CheckoutTrainerState.modeID,
                             try! JSONEncoder().encode(CheckoutTrainerConfig(numbers: [170, 170], dartLimit: 9)))
        let drill = single(ScoringDrillState.modeID, try! JSONEncoder().encode(ScoringDrillConfig(targetAverage: 60)))
        #expect(FormComparison.x01Baselines([trainer, drill], legacy: [:], playerIDs: [anna]).isEmpty)
    }

    @Test func cricketPlayerMPR() {
        let state = CricketState.replay(config: CricketConfig(), playerCount: 2,
                                        darts: [.triple(20), .single(20), .miss, .double(19)])
        #expect(state.players[0].marksPerRound == 4)
        #expect(state.players[1].marksPerRound == 6)
        #expect(CricketState(config: CricketConfig(), playerCount: 2).players[0].marksPerRound == nil)
    }

    @Test func noBaselineWithoutDarts() {
        #expect(FormComparison.x01Baselines([], legacy: [:], playerIDs: [anna]).isEmpty)
        #expect(FormComparison.cricketBaselines([], playerIDs: [anna]).isEmpty)
    }

    @Test func cricketBaseline() {
        // Anna: T20 T20 T20 (9 marks in 3 darts), Erik: 3 misses.
        let game = analysis("cricket", CricketConfig(), [.triple(20), .triple(20), .triple(20), .miss, .miss, .miss])
        let baselines = FormComparison.cricketBaselines([game], playerIDs: [anna, erik])
        #expect(baselines[anna] == FormBaseline(value: 9, darts: 3))
        #expect(baselines[erik] == FormBaseline(value: 0, darts: 3))
    }
}
