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

    @Test func previousPeriods() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Europe/Stockholm"))
        calendar.firstWeekday = 2
        let now = try #require(ISO8601DateFormatter().date(from: "2026-12-02T10:00:00Z"))
        // The previous period is cut to the time that has passed in the current period ("so far").
        let month = try #require(StatsPeriod.thisMonth.range(custom: now...now, now: now, calendar: calendar))
        let lastMonth = try #require(StatsPeriod.thisMonth.previousRange(custom: now...now, now: now, calendar: calendar))
        #expect(calendar.component(.month, from: lastMonth.lowerBound) == 11)
        #expect(calendar.component(.day, from: lastMonth.lowerBound) == 1)
        #expect(lastMonth.upperBound.timeIntervalSince(lastMonth.lowerBound) == now.timeIntervalSince(month.lowerBound))
        let week = try #require(StatsPeriod.thisWeek.range(custom: now...now, now: now, calendar: calendar))
        let lastWeek = try #require(StatsPeriod.thisWeek.previousRange(custom: now...now, now: now, calendar: calendar))
        #expect(lastWeek.lowerBound == week.lowerBound.addingTimeInterval(-7 * 86_400))
        #expect(lastWeek.upperBound.timeIntervalSince(lastWeek.lowerBound) == now.timeIntervalSince(week.lowerBound))
        #expect(StatsPeriod.allTime.previousRange(custom: now...now) == nil)
        let start = now.addingTimeInterval(-2 * 86_400)
        let custom = try #require(StatsPeriod.custom.range(custom: start...now, now: now, calendar: calendar))
        let before = try #require(StatsPeriod.custom.previousRange(custom: start...now, now: now, calendar: calendar))
        #expect(before.upperBound == custom.lowerBound)
        #expect(before.upperBound.timeIntervalSince(before.lowerBound) == custom.upperBound.timeIntervalSince(custom.lowerBound))
    }

    /// The report key of the stats screens contains the previous filter. With the same `now` it must not change,
    /// else each redraw starts a new report and the screen does not stop (the freeze in Stats and the profile).
    @Test func filterKeyIsStableForOneNow() throws {
        let now = try #require(ISO8601DateFormatter().date(from: "2026-12-02T10:00:00Z"))
        let later = now.addingTimeInterval(0.5)
        let players = [UUID()]
        for period in [StatsPeriod.today, .thisWeek, .thisMonth, .thisYear] {
            var values = StatsFilterValues()
            values.period = period
            #expect(values.filter(playerIDs: players, now: now) == values.filter(playerIDs: players, now: now))
            #expect(values.previousFilter(playerIDs: players, now: now)
                    == values.previousFilter(playerIDs: players, now: now))
            // The previous period ends at "the same point so far": it moves with `now`, so the views fix `now`.
            #expect(values.previousFilter(playerIDs: players, now: now)
                    != values.previousFilter(playerIDs: players, now: later))
        }
    }

    @Test func rememberedFilterRoundTrip() {
        for type in [StatsGameType.all, .x01Combined, .x01(startScore: 301), .cricket, .shanghai, .klockan, .treben, .colours, .showdown, .checkoutClash, .cartographer, .heist, .doubleOrNothing] {
            var values = StatsFilterValues()
            values.gameType = type
            values.period = .thisMonth
            values.includeLegacy = false
            var restored = StatsFilterValues()
            restored.restore(values.storageValue)
            #expect(restored.gameType == type)
            #expect(restored.period == .thisMonth)
            #expect(restored.includeLegacy == false)
        }
        var broken = StatsFilterValues()
        broken.restore("nonsense")
        #expect(broken.gameType == .all, "An unknown value keeps the defaults")
    }

    @Test func reportHasThePreviousPeriod() {
        let id = UUID()
        let now = Date.now
        func game(daysAgo: Double) -> GameAnalysis {
            GameAnalysis.analyze(StatsGameInput(id: UUID(), modeID: X01State.modeID,
                                                configData: try! JSONEncoder().encode(X01Config(startScore: 101)),
                                                playerIDs: [id], date: now.addingTimeInterval(-daysAgo * 86_400),
                                                darts: [.triple(20), .single(1), .double(20)]))!
        }
        let current = StatsFilter(gameType: .x01Combined, period: now.addingTimeInterval(-7 * 86_400)..<now.addingTimeInterval(1),
                                  playerIDs: [id])
        let previous = StatsFilter(gameType: .x01Combined,
                                   period: now.addingTimeInterval(-14 * 86_400)..<now.addingTimeInterval(-7 * 86_400),
                                   playerIDs: [id])
        let report = StatsReport.calculate([game(daysAgo: 1), game(daysAgo: 10), game(daysAgo: 11)], filter: current,
                                           granularity: .game, previous: previous)
        #expect(report.players.first?.gamesPlayed == 1)
        #expect(report.previousPlayers.first?.gamesPlayed == 2)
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

    @Test func storedSuggestionsReachTheAnalysis() async throws {
        // 41 alone: the screen showed 1 (route 1 D20), the player hit 5. At 36 the screen showed D18 (a one-dart finish).
        let session = try GameSession<X01State>.start(config: X01Config(startScore: 41), playerIDs: [ids[0]],
                                                      context: context)
        session.suggestedNextTarget = .single(1)
        session.throwDart(.single(5))
        session.suggestedNextTarget = .double(18)
        session.throwDart(.double(18))
        let store = StatsStore()
        await store.refreshIfNeeded(container: container)
        let player = try #require(store.analyses.first?.players.first)
        #expect(player.targetedDarts.map(\.source) == [.shownRoute, .oneDartFinish])
        #expect(player.targetedDarts.first?.target == Target(number: 1, ring: .single))
        #expect(player.targetedDarts.first?.isHit == false)
    }

    @Test func storedBanksReachTheAnalysis() async throws {
        // Double or Nothing, 1 round: 20 and a bank. The analysis must apply the stored bank.
        let session = try GameSession<DoubleOrNothingState>.start(config: DoubleOrNothingConfig(rounds: 1),
                                                                  playerIDs: [ids[0]], context: context)
        session.throwDart(.single(20))
        session.bank()
        #expect(session.game.status == .completed)
        let store = StatsStore()
        await store.refreshIfNeeded(container: container)
        let player = try #require(store.analyses.first?.players.first)
        #expect(player.doubleOrNothing?.totalScore == 20 && player.doubleOrNothing?.banks == 1)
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

    /// Each record that is not an achievement shows in exactly one group of the Records screen.
    @Test func recordGroupsCoverEachRecordOneTime() {
        let records = RecordKind.allCases.filter { !$0.isFirstTime }
        for kind in records {
            #expect(RecordsView.groups.filter { $0.kinds.contains(kind) }.count == 1, "\(kind)")
        }
        #expect(RecordsView.groups.allSatisfy { $0.kinds.allSatisfy { !$0.isFirstTime } })
    }
}
