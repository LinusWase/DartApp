import DartsCore
import Foundation
import SwiftData
import Testing
@testable import Darts

/// The statistics load only completed games, in a background context.
@MainActor
@Suite struct StatsLoaderTests {
    @Test func loadsOnlyCompletedGames() async throws {
        let container = try ModelContainer.makeDarts(inMemory: true)
        let context = container.mainContext
        let players = [Player(name: "A", colorName: "red"), Player(name: "B", colorName: "blue")]
        players.forEach(context.insert)
        try context.save()
        let ids = players.map(\.id)
        let done = try GameSession<X01State>.start(config: X01Config(startScore: 40), playerIDs: ids, context: context)
        done.throwDart(.double(20))
        let open = try GameSession<CricketState>.start(config: CricketConfig(), playerIDs: ids, context: context)
        open.throwDart(.triple(20))

        let store = StatsStore()
        await store.refreshIfNeeded(container: container)
        #expect(store.analyses.count == 1)
        #expect(store.analyses.first?.gameID == done.game.id)
        let version = store.version

        // No change: no new load.
        await store.refreshIfNeeded(container: container)
        #expect(store.version == version)

        // A new completed game: the store loads again.
        let second = try GameSession<X01State>.start(config: X01Config(startScore: 40), playerIDs: ids, context: context)
        second.throwDart(.double(20))
        await store.refreshIfNeeded(container: container)
        #expect(store.version == version + 1)
        #expect(store.analyses.count == 2)

        let report = StatsReport.calculate(store.analyses, filter: StatsFilter(gameType: .x01Combined, playerIDs: [ids[0]]),
                                           granularity: .game)
        #expect(report.players.first?.wins == 2)
        #expect(report.players.first?.threeDartAverage == 120)
        #expect(report.headToHead.first?.wins == 2)
    }

    @Test func periods() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Stockholm"))
        let now = try #require(ISO8601DateFormatter().date(from: "2026-12-02T10:00:00Z"))
        let today = try #require(StatsPeriod.today.range(custom: now...now, now: now, calendar: calendar))
        #expect(today.contains(now))
        #expect(!today.contains(now.addingTimeInterval(-86_400)))
        #expect(StatsPeriod.allTime.range(custom: now...now) == nil)
        let start = now.addingTimeInterval(-3 * 86_400)
        let custom = try #require(StatsPeriod.custom.range(custom: start...now, now: now, calendar: calendar))
        #expect(custom.contains(now.addingTimeInterval(3_600)), "The end day is included")
    }
}

/// The incremental loading of the statistics store.
@MainActor
@Suite struct StatsStoreIncrementalTests {
    let container: ModelContainer
    let context: ModelContext
    let ids: [UUID]

    init() throws {
        container = try ModelContainer.makeDarts(inMemory: true)
        context = container.mainContext
        let players = [Player(name: "A", colorName: "red"), Player(name: "B", colorName: "blue")]
        players.forEach(context.insert)
        try context.save()
        ids = players.map(\.id)
    }

    func win() throws -> GameSession<X01State> {
        let session = try GameSession<X01State>.start(config: X01Config(startScore: 40), playerIDs: ids, context: context)
        session.throwDart(.double(20))
        return session
    }

    @Test func removedAndReopenedGamesDropOut() async throws {
        let first = try win()
        let second = try win()
        let store = StatsStore()
        await store.refreshIfNeeded(container: container)
        #expect(store.analyses.count == 2)

        // Undo reopens the game: it is not completed any more.
        first.undo()
        await store.refreshIfNeeded(container: container)
        #expect(store.analyses.map(\.gameID) == [second.game.id])

        // Complete it again with other darts: the new version loads.
        first.throwDart(.single(20)); first.throwDart(.double(10))
        await store.refreshIfNeeded(container: container)
        #expect(store.analyses.count == 2)
        let again = try #require(store.analyses.first { $0.gameID == first.game.id })
        #expect(again.players[0].darts == 2)

        // A deleted game drops out.
        #expect(second.discard())
        await store.refreshIfNeeded(container: container)
        #expect(store.analyses.map(\.gameID) == [first.game.id])
    }

    @Test func replaceAllWithFewerGamesRemovesTheOldOnes() async throws {
        let backup = try BackupService.makeBackup(context: context) // no games yet
        _ = try win()
        _ = try win()
        let store = StatsStore()
        await store.refreshIfNeeded(container: container)
        #expect(store.analyses.count == 2)

        var withPlayers = backup
        withPlayers.games = []
        try BackupService.importBackup(withPlayers, mode: .replaceAll, context: ModelContext(container))
        store.invalidate()
        await store.refreshIfNeeded(container: container)
        #expect(store.analyses.isEmpty, "The games that Replace All deleted must not count")
    }
}
