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

        print("""
        PERF games=\(inputs.count) darts=\(darts)
        PERF generate=\(generation) analyze=\(analysis) playerStats=\(stats) timeline=\(chart) combinations=\(combinations)
        PERF timelinePoints=\(timeline.count) combinations=\(combos?.ranked.count ?? 0) visits=\(combos?.visitCount ?? 0)
        """)
        #expect(inputs.count > 3500)
        #expect(report.allSatisfy { $0.gamesPlayed > 0 })
    }
}
