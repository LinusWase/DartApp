import DartsCore
import Foundation
import SwiftData
import Testing
@testable import Darts

/// Performance of the app with about 2 years of daily games in an on-disk store.
/// The test takes about a minute, so it runs only with `TEST_RUNNER_RUN_PERFORMANCE_TESTS=1` (see CLAUDE.md).
@MainActor
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["RUN_PERFORMANCE_TESTS"] != nil))
struct PerformanceAppTests {
    /// Inserts the sample games as stored games with darts, positions and timestamps.
    static func insert(_ games: [SampleGame], players: [Player], into context: ModelContext) throws {
        for sample in games {
            let ids = sample.playerIndices.map { players[$0].id }
            let game = Game(modeRaw: sample.modeID, configData: sample.configData, playerIDs: ids,
                            statusRaw: GameStatus.inProgress.rawValue, createdAt: sample.date)
            context.insert(game)
            guard let type = GameModes.type(for: sample.modeID) else { continue }
            try insertDarts(type, sample: sample, game: game, ids: ids)
        }
        try context.save()
    }

    private static func insertDarts<G: DartGame>(_: G.Type, sample: SampleGame, game: Game, ids: [UUID]) throws {
        let context = game.modelContext!
        let config = try JSONDecoder().decode(G.Config.self, from: sample.configData)
        var state = G(config: config, playerCount: ids.count)
        var time = sample.date
        var completedAt: Date?
        for (index, segment) in sample.darts.enumerated() {
            guard let outcome = state.play(segment) else { throw GameDataError.badConfig }
            time = time.addingTimeInterval(4)
            let p = outcome.position
            let dart = DartThrow(playerID: ids[p.playerIndex], sequence: index, setIndex: p.setIndex,
                                 legIndex: p.legIndex, visitIndex: p.visitIndex, dartInVisit: p.dartInVisit,
                                 segmentCode: segment.code, timestamp: time)
            context.insert(dart)
            dart.game = game
            if outcome.event == .gameWon { completedAt = time }
        }
        game.status = .completed
        game.completedAt = completedAt
        game.updatedAt = time
        game.winnerIDs = state.winnerIndices.map { ids[$0] }
    }

    @Test func twoYearsInAStoreOnDisk() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("perf-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let clock = ContinuousClock()
        let games = SampleGames.generate(days: 500, gamesPerDay: 8, start: Date(timeIntervalSinceReferenceDate: 780_000_000))
        let darts = games.reduce(0) { $0 + $1.darts.count }

        let container = try ModelContainer.makeDarts(url: folder.appendingPathComponent("store.sqlite"))
        let context = container.mainContext
        let players = (0..<8).map { Player(name: "Player \($0 + 1)", colorName: "blue") }
        players.forEach(context.insert)
        let insert = try clock.measure { try Self.insert(games, players: players, into: context) }

        // Statistics: load and analyse in the background (this is what the Stats tab waits for).
        let store = StatsStore()
        let load = await clock.measure { await store.refreshIfNeeded(container: container) }
        #expect(store.analyses.count == games.count)
        let report = clock.measure {
            _ = StatsReport.calculate(store.analyses, filter: StatsFilter(gameType: .x01Combined, playerIDs: players.prefix(4).map(\.id)),
                                      granularity: .week)
        }

        // Resume a long game: load and replay its darts (the search for the game is not measured).
        let longest = try #require(games.indices.max { games[$0].darts.count < games[$1].darts.count })
        let longestDate = games[longest].date
        let game = try #require(try context.fetch(FetchDescriptor<Game>(predicate: #Predicate { $0.createdAt == longestDate })).first)
        let resume = try clock.measure { _ = try ActiveGame(game: game, context: ModelContext(container)) }

        // A second load without changes reads only the versions of the games.
        let refresh = await clock.measure { await store.refreshIfNeeded(container: container) }

        // Backup: export and validate, then import into an empty store, all in background contexts.
        var data = Data()
        let export = try clock.measure { data = try BackupService.makeBackup(context: ModelContext(container)).encoded() }
        var file: BackupFile?
        let read = try clock.measure { file = try BackupService.read(data) }
        let target = try ModelContainer.makeDarts(url: folder.appendingPathComponent("import.sqlite"))
        let importTime = try clock.measure {
            try BackupService.importBackup(try #require(file), mode: .replaceAll, context: ModelContext(target))
        }
        // The imported games are in the store (read with the main context of the target container).
        #expect(try target.mainContext.fetchCount(FetchDescriptor<Game>()) == games.count)

        print("""
        PERFAPP games=\(games.count) darts=\(darts) backupBytes=\(data.count)
        PERFAPP insert=\(insert) statsLoad=\(load) statsRefreshUnchanged=\(refresh) report=\(report) resumeLongestGame=\(resume) longestGameDarts=\(games[longest].darts.count)
        PERFAPP exportBackup=\(export) readAndValidate=\(read) importReplaceAll=\(importTime)
        """)
        #expect(try ModelContext(target).fetchCount(FetchDescriptor<DartThrow>()) == darts)
    }
}
