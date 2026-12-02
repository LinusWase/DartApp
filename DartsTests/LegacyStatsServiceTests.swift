import DartsCore
import Foundation
import SwiftData
import Testing
@testable import Darts

@MainActor
@Suite struct LegacyStatsServiceTests {
    let container: ModelContainer
    let context: ModelContext
    let anna: Player

    init() throws {
        container = try ModelContainer.makeDarts(inMemory: true)
        context = container.mainContext
        anna = Player(name: "Anna", colorName: "green")
        context.insert(anna)
        try context.save()
    }

    static func stats(matches: Int = 10, won: Int = 4, average: Double = 40) -> LegacyStats {
        LegacyStats(matches: .init(played: matches, won: won), legs: .init(played: 30, won: 12),
                    darts: .init(total: 900, averagePerMatch: 90, doublePercent: 3, triplePercent: 8),
                    averages: .init(threeDart: average, first9: 45),
                    visits: .init(highest: 140, range60to99: 20, range100to139: 3, range140to179: 1, count180: 0),
                    checkout: .init(highest: 96, bestLegDarts: 15, percent: 12),
                    segments: .init(isEstimated: true, counts: ["miss": 100, "S20": 773, "T20": 27]))
    }

    static func file(_ players: [(String, LegacyStats)]) -> LegacyStatsFile {
        LegacyStatsFile(source: "Old app", capturedAt: "2026-12-02",
                        players: players.map { LegacyStatsPlayer(name: $0.0, stats: $0.1) })
    }

    @Test func readsAndValidatesTheFile() throws {
        let data = try JSONEncoder().encode(Self.file([("Anna", Self.stats())]))
        let (file, warnings) = try LegacyStatsService.read(data)
        #expect(file.players.count == 1 && warnings.isEmpty)
        #expect(throws: LegacyStatsService.ImportError.self) { try LegacyStatsService.read(Data("{}".utf8)) }
        var bad = Self.file([("Anna", Self.stats(matches: 1, won: 2))])
        #expect(throws: LegacyStatsService.ImportError.self) { try LegacyStatsService.read(try JSONEncoder().encode(bad)) }
        bad.kind = "backup"
        #expect(throws: LegacyStatsService.ImportError.self) { try LegacyStatsService.read(try JSONEncoder().encode(bad)) }
    }

    @Test func matchesNamesCaseInsensitive() {
        let file = Self.file([("ANNA ", Self.stats()), ("Erik", Self.stats())])
        let targets = LegacyStatsService.suggestedTargets(for: file, players: [(anna.id, "Anna")])
        #expect(targets == [.existing(anna.id), .newPlayer])
    }

    @Test func importCreatesPlayersAndIsIdempotent() throws {
        let file = Self.file([("Anna", Self.stats()), ("Erik", Self.stats(matches: 5, won: 1))])
        try LegacyStatsService.importFile(file, targets: [.existing(anna.id), .newPlayer], context: context)
        let fresh = ModelContext(container)
        #expect(try fresh.fetchCount(FetchDescriptor<LegacyPlayerStats>()) == 2)
        let erik = try #require(try fresh.fetch(FetchDescriptor<Player>()).first { $0.name == "Erik" })

        // Import a new capture again: the records are replaced, not added.
        let newer = Self.file([("Anna", Self.stats(matches: 12, won: 5, average: 41)), ("Erik", Self.stats())])
        try LegacyStatsService.importFile(newer, targets: [.existing(anna.id), .existing(erik.id)], context: context)
        let records = try ModelContext(container).fetch(FetchDescriptor<LegacyPlayerStats>())
        #expect(records.count == 2)
        let annaRecord = try #require(records.first { $0.playerID == anna.id })
        #expect(annaRecord.matchesPlayed == 12 && annaRecord.threeDartAverage == 41)
        #expect(annaRecord.stats == Self.stats(matches: 12, won: 5, average: 41))
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<Player>()) == 2, "No second Erik")
    }

    @Test func twoEntriesToOnePlayerFailWithoutChanges() throws {
        let file = Self.file([("Anna", Self.stats()), ("Anna 2", Self.stats())])
        #expect(throws: LegacyStatsService.ImportError.self) {
            try LegacyStatsService.importFile(file, targets: [.existing(anna.id), .existing(anna.id)], context: context)
        }
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<LegacyPlayerStats>()) == 0)
    }

    @Test func removeOneOrAll() throws {
        let file = Self.file([("Anna", Self.stats()), ("Erik", Self.stats())])
        try LegacyStatsService.importFile(file, targets: [.existing(anna.id), .newPlayer], context: context)
        try LegacyStatsService.remove(playerID: anna.id, context: context)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<LegacyPlayerStats>()) == 1)
        try LegacyStatsService.remove(playerID: nil, context: context)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<LegacyPlayerStats>()) == 0)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<Player>()) == 2, "Players stay")
    }

    @Test func backupRoundTripWithLegacyStats() throws {
        try LegacyStatsService.importFile(Self.file([("Anna", Self.stats())]), targets: [.existing(anna.id)],
                                          context: context)
        let backup = try BackupService.makeBackup(context: context)
        #expect(backup.legacyStats?.count == 1)
        let target = try ModelContainer.makeDarts(inMemory: true)
        let result = try BackupService.importBackup(try BackupService.read(try backup.encoded()), mode: .replaceAll,
                                                    context: target.mainContext)
        #expect(result.legacyAdded == 1)
        var again = try BackupService.makeBackup(context: ModelContext(target))
        again.exportedAt = backup.exportedAt
        #expect(again == backup)
        // Replace All with a backup from before the feature (no legacyStats key) keeps the records.
        var older = backup
        older.legacyStats = nil
        try BackupService.importBackup(older, mode: .replaceAll, context: target.mainContext)
        #expect(try ModelContext(target).fetchCount(FetchDescriptor<LegacyPlayerStats>()) == 1)
        // Replace All with an empty list removes them.
        var none = backup
        none.legacyStats = []
        try BackupService.importBackup(none, mode: .replaceAll, context: target.mainContext)
        #expect(try ModelContext(target).fetchCount(FetchDescriptor<LegacyPlayerStats>()) == 0)
        try BackupService.importBackup(backup, mode: .replaceAll, context: target.mainContext)
        #expect(try BackupService.preview(backup, mode: .merge, context: target.mainContext).legacyAdded == 0)
        // Merge again: no second record for the player.
        let merge = try BackupService.importBackup(backup, mode: .merge, context: target.mainContext)
        #expect(merge.legacyAdded == 0)
        #expect(try ModelContext(target).fetchCount(FetchDescriptor<LegacyPlayerStats>()) == 1)
    }

    @Test func statisticsIncludeLegacyOnlyWhereAllowed() async throws {
        try LegacyStatsService.importFile(Self.file([("Anna", Self.stats())]), targets: [.existing(anna.id)],
                                          context: context)
        let session = try GameSession<X01State>.start(config: X01Config(startScore: 40),
                                                      playerIDs: [anna.id, UUID()], context: context)
        session.throwDart(.double(20))
        let store = StatsStore()
        await store.refreshIfNeeded(container: container)
        #expect(store.legacy[anna.id] == Self.stats())

        let all = StatsReport.calculate(store.analyses, filter: StatsFilter(gameType: .x01Combined, playerIDs: [anna.id]),
                                        granularity: .game, legacy: store.legacy)
        #expect(all.includesLegacy)
        #expect(all.players[0].gamesPlayed == 11 && all.players[0].wins == 5)
        let only501 = StatsReport.calculate(store.analyses, filter: StatsFilter(gameType: .x01(startScore: 40), playerIDs: [anna.id]),
                                            granularity: .game, legacy: store.legacy)
        #expect(!only501.includesLegacy && only501.players[0].gamesPlayed == 1)
        #expect(only501.selectedHaveLegacy)
        let toggledOff = StatsReport.calculate(store.analyses, filter: StatsFilter(gameType: .x01Combined, playerIDs: [anna.id]),
                                               granularity: .game, legacy: [:])
        #expect(!toggledOff.includesLegacy && toggledOff.players[0].gamesPlayed == 1)

        // Removing the stats changes the store at the next refresh.
        try LegacyStatsService.remove(playerID: nil, context: context)
        let version = store.version
        await store.refreshIfNeeded(container: container)
        #expect(store.legacy.isEmpty && store.version == version + 1)
    }
}
