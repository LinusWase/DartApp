import Foundation
import Testing
@testable import DartsCore

/// Performance with about 2 years of daily office games (SPEC §12, phase 6).
/// For real numbers, run in release: `swift test -c release -Xswiftc -enable-testing --filter PerformanceTests`.
@Suite struct PerformanceTests {
    static let start = Date(timeIntervalSinceReferenceDate: 780_000_000)

    @Test func sampleGamesAreValidAndRealistic() throws {
        let games = SampleGames.generate(days: 10, gamesPerDay: 8, start: Self.start)
        #expect(games.count >= 70)
        for game in games {
            let ids = game.playerIndices.map { _ in UUID() }
            let input = StatsGameInput(id: UUID(), modeID: game.modeID, configData: game.configData, playerIDs: ids,
                                       date: game.date, darts: game.darts)
            let analysis = try #require(GameAnalysis.analyze(input))
            #expect(analysis.players.contains { $0.place == 1 }, "Each game has a winner")
        }
        let x01 = games.filter { $0.modeID == "x01" }
        let darts = x01.reduce(0) { $0 + $1.darts.count }
        #expect(darts / max(1, x01.count) < 400, "X01 games end in a realistic number of darts")
    }

    @Test func twoYearsOfGames() {
        let clock = ContinuousClock()
        var games: [SampleGame] = []
        let generation = clock.measure {
            games = SampleGames.generate(days: 500, gamesPerDay: 8, start: Self.start)
        }
        let playerIDs = (0..<8).map { _ in UUID() }
        let inputs = games.map {
            StatsGameInput(id: UUID(), modeID: $0.modeID, configData: $0.configData,
                           playerIDs: $0.playerIndices.map { playerIDs[$0] }, date: $0.date, darts: $0.darts)
        }
        let darts = inputs.reduce(0) { $0 + $1.darts.count }

        var analyses: [GameAnalysis] = []
        let analysis = clock.measure { analyses = StatsEngine.analyze(inputs) }
        var report: [PlayerStats] = []
        let filter = StatsFilter(gameType: .x01Combined, playerIDs: Array(playerIDs.prefix(4)))
        let stats = clock.measure { report = StatsEngine.playerStats(analyses, filter: filter) }
        var timeline: [StatsEngine.TimelinePoint] = []
        let chart = clock.measure { timeline = StatsEngine.timeline(analyses, filter: filter, granularity: .game) }
        var combos: CombinationStats?
        let combinations = clock.measure {
            combos = CombinationStats.calculate(playerID: playerIDs[0], analyses: analyses, exactOrder: false)
        }

        // Phase 5: the planners of a learned player at the start of an X01 game, and the Strategy screen.
        var planner: CheckoutPlanner?
        let checkout = clock.measure {
            let model = SegmentModel.learned(playerID: playerIDs[0], analyses: analyses)
            planner = CheckoutPlanner(outRule: .double, profile: nil,
                                      finish: FinishPlanner(outRule: .double, model: model))
        }
        let strategy = clock.measure {
            _ = ScoringTargets.calculate(playerID: playerIDs[0], analyses: analyses)
            _ = CheckoutComparison.calculate(playerID: playerIDs[0], analyses: analyses)
        }
        var achievements = 0
        let records = clock.measure {
            achievements = PersonalRecords.detect(playerID: playerIDs[0], analyses: analyses).events
                .filter(\.kind.isFirstTime).count
        }

        print("""
        PERF games=\(inputs.count) darts=\(darts)
        PERF checkoutPlanner=\(checkout) strategy=\(strategy) records=\(records) achievements=\(achievements)
        PERF generate=\(generation) analyze=\(analysis) playerStats=\(stats) timeline=\(chart) combinations=\(combinations)
        PERF timelinePoints=\(timeline.count) combinations=\(combos?.ranked.count ?? 0) visits=\(combos?.visitCount ?? 0)
        """)
        #expect(inputs.count > 3500)
        #expect(report.allSatisfy { $0.gamesPlayed > 0 })
        #expect(planner?.route(remaining: 40, dartsLeft: 3) != nil)
    }
}

/// The sample personas must show their tendencies in the analysed data (`SamplePlayerProfile.personas`).
@Suite struct SamplePersonaTests {
    static let analyses: [GameAnalysis] = {
        let games = SampleGames.generate(days: 130, gamesPerDay: 6, playerCount: 5,
                                         start: Date(timeIntervalSinceReferenceDate: 790_000_000),
                                         profiles: SamplePlayerProfile.personas)
        return StatsEngine.analyze(games.map {
            StatsGameInput(id: UUID(), modeID: $0.modeID, configData: $0.configData,
                           playerIDs: $0.playerIndices.map { ids[$0] }, date: $0.date, darts: $0.darts)
        })
    }()
    static let ids = (0..<5).map { _ in UUID() }

    private func x01(_ player: Int) -> PlayerStats {
        StatsEngine.playerStats(Self.analyses, filter: StatsFilter(gameType: .x01Combined, playerIDs: [Self.ids[player]]))[0]
    }

    private func scoringVisits(_ player: Int) -> [X01VisitSummary] {
        Self.analyses.compactMap { $0.player(Self.ids[player]) }.flatMap(\.x01Visits)
            .filter { $0.phase == .scoring && $0.isComplete && !$0.isBust }
    }

    @Test func erikIsStrongOnD16AndSaraWeakOnD10() throws {
        let erik = x01(1), sara = x01(2)
        let erikD16 = Proportion(successes: erik.x01.doubleHits[16], attempts: erik.x01.doubleAttempts[16])
        let saraD10 = Proportion(successes: sara.x01.doubleHits[10], attempts: sara.x01.doubleAttempts[10])
        let saraOthers = (1...20).filter { $0 != 10 }.reduce(Proportion()) {
            $0 + Proportion(successes: sara.x01.doubleHits[$1], attempts: sara.x01.doubleAttempts[$1])
        }
        let erikOthers = (1...20).filter { $0 != 16 }.reduce(Proportion()) {
            $0 + Proportion(successes: erik.x01.doubleHits[$1], attempts: erik.x01.doubleAttempts[$1])
        }
        #expect(erikD16.attempts >= 50 && saraD10.attempts >= 20)
        #expect(Difference(erikD16, erikOthers) == .higher)
        #expect(Difference(saraD10, saraOthers) == .lower)
    }

    @Test func saraScoresOn19() {
        let triples = x01(2).x01.scoringTriples
        #expect(triples[19] > triples[20] * 3)
        let anna = x01(0).x01.scoringTriples
        #expect(anna[20] > anna[19] * 3)
    }

    @Test func annaDriftsToOne() {
        let darts = scoringVisits(0).flatMap(\.darts.segments)
        let ones = darts.filter { $0.number == 1 }.count
        let fives = darts.filter { $0.number == 5 }.count
        #expect(ones > fives * 3, "ones \(ones), fives \(fives)")
    }

    @Test func johanIsSteadierThanAnna() throws {
        let anna = try #require(MeanEstimate(scoringVisits(0).map { Double($0.points) }))
        let johan = try #require(MeanEstimate(scoringVisits(3).map { Double($0.points) }))
        #expect(johan.standardDeviation / johan.mean < anna.standardDeviation / anna.mean)
    }

    @Test func zonesAndConsistencyFindTheTendencies() throws {
        func zones(_ player: Int) -> HotColdZones {
            HotColdZones(playerID: Self.ids[player], analyses: Self.analyses.filter { $0.modeID == X01State.modeID })
        }
        #expect(zones(1).doubles.contains { $0.label == "D16" && $0.kind == .strong })
        #expect(zones(2).doubles.contains { $0.label == "D10" && $0.kind == .weak })
        #expect(zones(2).scoringNumbers.first?.number == 19)
        #expect(zones(0).scoringNumbers.first?.number == 20)
        let anna = Consistency(visits: Self.analyses.compactMap { $0.player(Self.ids[0]) }.flatMap(\.x01Visits))
        let johan = Consistency(visits: Self.analyses.compactMap { $0.player(Self.ids[3]) }.flatMap(\.x01Visits))
        let annaCV = try #require(anna.coefficientOfVariation), johanCV = try #require(johan.coefficientOfVariation)
        #expect(johanCV < annaCV)
    }

    @Test func theGeneratorIsDeterministic() {
        let start = Date(timeIntervalSinceReferenceDate: 790_000_000)
        let a = SampleGames.generate(days: 5, gamesPerDay: 4, start: start)
        let b = SampleGames.generate(days: 5, gamesPerDay: 4, start: start)
        #expect(a.map(\.darts) == b.map(\.darts))
    }
}
