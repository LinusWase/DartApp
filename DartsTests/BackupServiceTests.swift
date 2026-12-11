import DartsCore
import Foundation
import SwiftData
import Testing
@testable import Darts

@MainActor
@Suite struct BackupServiceTests {
    /// Makes a store with 3 players (one archived) and 3 games (completed, with sets, in progress).
    static func makeStore() throws -> ModelContainer {
        let container = try ModelContainer.makeDarts(inMemory: true)
        let context = container.mainContext
        let players = [Player(name: "Anna", colorName: "green", usualScoringTargetCode: "T20"), Player(name: "Erik", colorName: "orange", emoji: "🦊", checkoutStyleRaw: "chosen",
                              scoringNumber: 19, favouriteDouble: 25),
                       Player(name: "Old", colorName: "brown", isArchived: true)]
        players.forEach(context.insert)
        try context.save()
        let ids = players.map(\.id)
        let first = try X01GameViewModel.start(config: X01Config(startScore: 101), playerIDs: Array(ids.prefix(2)),
                                               context: context)
        for dart: Segment in [.triple(20), .single(1), .single(20), .miss, .bounceOut, .bull, .double(20)] {
            first.throwDart(dart)
        }
        let second = try X01GameViewModel.start(
            config: X01Config(startScore: 40, inRule: .double, format: MatchFormat(legs: .bestOf(3), sets: .firstTo(2))),
            playerIDs: [ids[1], ids[2], ids[0]], context: context)
        for dart: Segment in [.single(20), .double(20), .double(20), .miss, .miss, .miss] { second.throwDart(dart) }
        let third = try X01GameViewModel.start(config: X01Config(), playerIDs: [ids[0]], context: context)
        third.throwDart(.triple(19))
        let cricket = try GameSession<CricketState>.start(config: CricketConfig(cutThroat: true, roundLimit: 5),
                                                          playerIDs: [ids[0], ids[1]], context: context)
        for _ in 0..<30 { cricket.throwDart(.single(20)) }
        let shanghai = try GameSession<ShanghaiState>.start(config: ShanghaiConfig(), playerIDs: [ids[1]], context: context)
        for dart: Segment in [.single(1), .triple(1), .double(1)] { shanghai.throwDart(dart) }
        let klockan = try GameSession<KlockanState>.start(config: KlockanConfig(variant: .triplesOnly),
                                                          playerIDs: [ids[2], ids[0]], context: context)
        for dart: Segment in [.triple(1), .single(2), .miss, .miss] { klockan.throwDart(dart) }
        return container
    }

    /// Removes `exportedAt`, which differs between two exports.
    static func content(_ file: BackupFile) -> BackupFile {
        var copy = file
        copy.exportedAt = .distantPast
        return copy
    }

    @Test func roundTripIntoEmptyStoreGivesIdenticalData() throws {
        let source = try Self.makeStore()
        let original = try BackupService.makeBackup(context: source.mainContext)
        #expect(original.players.count == 3 && original.games.count == 6)

        let file = try BackupService.read(try original.encoded())
        let target = try ModelContainer.makeDarts(inMemory: true)
        let result = try BackupService.importBackup(file, mode: .merge, context: target.mainContext)
        #expect(result == .init(playersAdded: 3, gamesAdded: 6))

        let fresh = ModelContext(target)
        let again = try BackupService.makeBackup(context: fresh)
        #expect(Self.content(again) == Self.content(original))
        // The imported games load and replay.
        for game in try fresh.fetch(FetchDescriptor<Game>()) {
            _ = try ActiveGame(game: game, context: fresh)
        }
        #expect(original.games.filter { $0.status == "completed" }.count == 2, "Cricket at the round limit and Shanghai")
    }

    @Test func checkoutSettingsRoundTripAndOldFilesGiveLearned() throws {
        // Keep the container: a context of a released container traps in SwiftData.
        let source = try Self.makeStore()
        let original = try BackupService.makeBackup(context: source.mainContext)
        let erik = try #require(original.players.first { $0.name == "Erik" })
        #expect(erik.checkoutStyle == "chosen" && erik.scoringNumber == 19 && erik.favouriteDouble == 25)

        // A file from before the feature has no checkout keys.
        var old = original
        old.players = old.players.map { player in
            var copy = player
            copy.checkoutStyle = nil
            copy.scoringNumber = nil
            copy.favouriteDouble = nil
            return copy
        }
        let target = try ModelContainer.makeDarts(inMemory: true)
        _ = try BackupService.importBackup(try BackupService.read(try old.encoded()), mode: .merge, context: target.mainContext)
        let players = try ModelContext(target).fetch(FetchDescriptor<Player>())
        #expect(players.allSatisfy { $0.checkoutStyle == .learned && $0.scoringNumber == 20 && $0.favouriteDouble == nil })
    }

    @Test func doubleOrNothingBanksRoundTrip() throws {
        let source = try ModelContainer.makeDarts(inMemory: true)
        let context = source.mainContext
        let anna = Player(name: "Anna", colorName: "green")
        context.insert(anna)
        try context.save()
        let session = try GameSession<DoubleOrNothingState>.start(config: DoubleOrNothingConfig(rounds: 2),
                                                                  playerIDs: [anna.id], context: context)
        session.throwDart(.single(20))
        session.throwDart(.double(1))
        session.bank()
        session.throwDart(.single(5))
        let original = try BackupService.makeBackup(context: context)
        #expect(original.games[0].darts.map(\.banked) == [nil, true, nil])

        let target = try ModelContainer.makeDarts(inMemory: true)
        _ = try BackupService.importBackup(try BackupService.read(try original.encoded()), mode: .merge,
                                           context: target.mainContext)
        let fresh = ModelContext(target)
        let imported = try #require(try fresh.fetch(FetchDescriptor<Game>()).first)
        #expect(imported.sortedDarts.map(\.bankedAfter) == [false, true, false])
        let reloaded = try GameSession<DoubleOrNothingState>(game: imported, context: fresh)
        #expect(reloaded.state == session.state && reloaded.state.players[0].total == 40)
    }

    @Test func scoringTargetAndSuggestionsRoundTrip() throws {
        let source = try Self.makeStore()
        let context = source.mainContext
        let game = try #require(try context.fetch(FetchDescriptor<Game>()).first { $0.sortedDarts.count == 7 })
        game.sortedDarts[0].suggestedTargetCode = "T20"
        try context.save()
        let original = try BackupService.makeBackup(context: context)
        #expect(original.players.first { $0.name == "Anna" }?.usualScoringTarget == "T20")
        #expect(original.players.first { $0.name == "Erik" }?.usualScoringTarget == nil)

        let target = try ModelContainer.makeDarts(inMemory: true)
        _ = try BackupService.importBackup(try BackupService.read(try original.encoded()), mode: .merge,
                                           context: target.mainContext)
        let fresh = ModelContext(target)
        let anna = try #require(try fresh.fetch(FetchDescriptor<Player>()).first { $0.name == "Anna" })
        #expect(anna.usualScoringTargetCode == "T20")
        let imported = try #require(try fresh.fetch(FetchDescriptor<Game>()).first { $0.id == game.id })
        #expect(imported.sortedDarts[0].suggestedTargetCode == "T20")
        #expect(imported.sortedDarts.dropFirst().allSatisfy { $0.suggestedTargetCode == nil })
    }

    @Test func mergeSkipsExistingAndAddsNew() throws {
        let store = try Self.makeStore()
        let backup = try BackupService.makeBackup(context: store.mainContext)
        let context = store.mainContext
        let result = try BackupService.importBackup(backup, mode: .merge, context: context)
        #expect(result == .init(playersAdded: 0, gamesAdded: 0, playersSkipped: 3, gamesSkipped: 6))

        // Delete one game, then merge: only that game comes back.
        let game = try #require(try context.fetch(FetchDescriptor<Game>()).first)
        context.delete(game)
        try context.save()
        #expect(try BackupService.preview(backup, mode: .merge, context: context).gamesAdded == 1)
        let second = try BackupService.importBackup(backup, mode: .merge, context: context)
        #expect(second.gamesAdded == 1)
        #expect(Self.content(try BackupService.makeBackup(context: ModelContext(store))) == Self.content(backup))
    }

    @Test func replaceAllWithTheSameIDs() throws {
        let store = try Self.makeStore()
        let context = store.mainContext
        let backup = try BackupService.makeBackup(context: context)
        context.insert(Player(name: "Extra", colorName: "red"))
        try context.save()
        let result = try BackupService.importBackup(backup, mode: .replaceAll, context: context)
        #expect(result.playersAdded == 3 && result.gamesAdded == 6)
        let fresh = ModelContext(store)
        #expect(Self.content(try BackupService.makeBackup(context: fresh)) == Self.content(backup))
        #expect(try fresh.fetchCount(FetchDescriptor<DartThrow>()) == backup.games.reduce(0) { $0 + $1.darts.count })
    }

    @Test func replaceAllWithAnEmptyBackupDeletesEverything() throws {
        let store = try Self.makeStore()
        let empty = BackupFile(exportedAt: .now, appVersion: "test", players: [], games: [])
        try BackupService.importBackup(empty, mode: .replaceAll, context: store.mainContext)
        let fresh = ModelContext(store)
        #expect(try fresh.fetchCount(FetchDescriptor<Player>()) == 0)
        #expect(try fresh.fetchCount(FetchDescriptor<Game>()) == 0)
        #expect(try fresh.fetchCount(FetchDescriptor<DartThrow>()) == 0)
    }

    @Test func invalidFileChangesNothing() throws {
        let store = try Self.makeStore()
        var backup = try BackupService.makeBackup(context: store.mainContext)
        backup.games[0].darts[0].segment = "T21"
        #expect(throws: BackupService.ImportError.self) { try BackupService.read(try backup.encoded()) }
        #expect(throws: BackupService.ImportError.self) { try BackupService.read(Data("not json".utf8)) }
    }

    @Test func dartIDConflictStopsMergeWithoutChanges() throws {
        let store = try Self.makeStore()
        let context = store.mainContext
        var backup = try BackupService.makeBackup(context: context)
        let before = try context.fetchCount(FetchDescriptor<Game>())
        // A new game that reuses the ID of a stored dart.
        var copy = backup.games[0]
        copy.id = UUID()
        backup.games = [copy]
        #expect(throws: BackupService.ImportError.self) {
            try BackupService.importBackup(backup, mode: .merge, context: context)
        }
        #expect(try ModelContext(store).fetchCount(FetchDescriptor<Game>()) == before)
    }

    @Test func exportFileNameUsesTheLocalDate() throws {
        let store = try Self.makeStore()
        // 23:30 UTC on 1 December is 00:30 on 2 December in Stockholm.
        let date = try #require(ISO8601DateFormatter().date(from: "2026-12-01T23:30:00Z"))
        var stockholm = Calendar(identifier: .gregorian)
        stockholm.timeZone = try #require(TimeZone(identifier: "Europe/Stockholm"))
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try #require(TimeZone(identifier: "UTC"))
        #expect(BackupService.fileName(for: date, calendar: stockholm) == "darts-backup-2026-12-02.json")
        #expect(BackupService.fileName(for: date, calendar: utc) == "darts-backup-2026-12-01.json")
        let url = try BackupService.exportFile(context: store.mainContext, now: date, calendar: stockholm)
        #expect(url.lastPathComponent == "darts-backup-2026-12-02.json")
        _ = try BackupService.read(try Data(contentsOf: url))
    }

    @Test func exportRefusesDataThatIsNotAValidBackup() throws {
        let store = try Self.makeStore()
        let dart = try #require(try store.mainContext.fetch(FetchDescriptor<DartThrow>()).first)
        dart.segmentCode = "X99"
        #expect(throws: BackupService.ExportError.self) {
            try BackupService.exportFile(context: store.mainContext, now: .now)
        }
    }

    /// The CSV export writes 4 files into one folder. The content is tested in DartsCore (`CSVExportTests`).
    @Test func csvExportWritesFourFiles() throws {
        let store = try Self.makeStore()
        let date = try #require(ISO8601DateFormatter().date(from: "2026-12-01T12:00:00Z"))
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = try #require(TimeZone(identifier: "UTC"))
        let urls = try BackupService.exportCSV(context: store.mainContext, now: date, calendar: utc)
        #expect(urls.map(\.lastPathComponent) == ["games.csv", "legs.csv", "visits.csv", "darts.csv"])
        #expect(Set(urls.map { $0.deletingLastPathComponent().lastPathComponent }) == ["darts-csv-2026-12-01"])
        #expect(urls.allSatisfy { FileManager.default.fileExists(atPath: $0.path) })
        // A second export replaces the folder.
        _ = try BackupService.exportCSV(context: store.mainContext, now: date, calendar: utc)
    }
}
