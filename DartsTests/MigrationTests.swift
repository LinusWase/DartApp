import Foundation
import SwiftData
import Testing
@testable import Darts

/// The migration plan of the app of version 1.
private enum Version1Plan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

/// Stores of older schema versions open with the current version and keep all data.
@MainActor
@Suite struct MigrationTests {
    @Test func version1StoreMigratesToVersion2() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("migration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("store.sqlite")

        // Write data with the frozen version 1 schema, as the app of version 1 did
        // (its migration plan had only version 1, and no CloudKit).
        let playerID = UUID()
        let gameID = UUID()
        let completed = Date(timeIntervalSinceReferenceDate: 800_000_000)
        do {
            let schema = Schema(versionedSchema: SchemaV1.self)
            let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, migrationPlan: Version1Plan.self, configurations: [configuration])
            let context = container.mainContext
            context.insert(SchemaV1.Player(id: playerID, name: "Anna", colorName: "green", emoji: "🎯", isArchived: true))
            let game = SchemaV1.Game(id: gameID, modeRaw: "x01", configData: Data("{}".utf8), playerIDs: [playerID],
                                     statusRaw: "completed", isImported: true)
            game.completedAt = completed
            game.winnerIDs = [playerID]
            context.insert(game)
            let dart = SchemaV1.DartThrow(playerID: playerID, sequence: 0, setIndex: 0, legIndex: 0, visitIndex: 0,
                                          dartInVisit: 0, segmentCode: "T20")
            context.insert(dart)
            dart.game = game
            try context.save()
        }

        // Open with the app container (version 2 and the migration plan).
        let container = try ModelContainer.makeDarts(url: url)
        let context = ModelContext(container)
        let players = try context.fetch(FetchDescriptor<Player>())
        #expect(players.map(\.id) == [playerID])
        #expect(players.first?.emoji == "🎯" && players.first?.isArchived == true)
        let game = try #require(try context.fetch(FetchDescriptor<Game>()).first)
        #expect(game.id == gameID && game.darts.map(\.segmentCode) == ["T20"])
        #expect(game.statusRaw == "completed" && game.completedAt == completed && game.winnerIDs == [playerID])
        #expect(game.isImported && game.playerIDs == [playerID])
        #expect(try context.fetchCount(FetchDescriptor<LegacyPlayerStats>()) == 0)

        // The new model works in the migrated store.
        context.insert(LegacyPlayerStats(playerID: playerID, legacyName: "Anna", source: "Test", capturedAt: "2026-12-02",
                                         matchesPlayed: 1, matchesWon: 1, legsPlayed: 1, legsWon: 1, dartsTotal: 3,
                                         dartsAveragePerMatch: 3, doublePercent: 0, triplePercent: 0,
                                         threeDartAverage: 60, first9Average: 60, highestVisit: 60, visits60to99: 1,
                                         visits100to139: 0, visits140to179: 0, visits180: 0, highestCheckout: 0,
                                         bestLegDarts: nil, checkoutPercent: 0, segmentsEstimated: false,
                                         segmentCounts: ["S20": 3]))
        try context.save()
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<LegacyPlayerStats>()) == 1)
        // Version 3: the checkout settings have their defaults.
        #expect(players.first?.checkoutStyle == .learned && players.first?.scoringNumber == 20)
        #expect(players.first?.favouriteDouble == nil)
    }

    @Test func version2StoreMigratesToVersion3() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("migration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("store.sqlite")

        // Write data with the frozen version 2 schema, as the app of version 2 did.
        let playerID = UUID()
        do {
            let schema = Schema(versionedSchema: SchemaV2.self)
            let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, migrationPlan: Version2Plan.self, configurations: [configuration])
            let context = container.mainContext
            context.insert(SchemaV2.Player(id: playerID, name: "Sara", colorName: "teal"))
            context.insert(SchemaV2.Game(modeRaw: "x01", configData: Data("{}".utf8), playerIDs: [playerID],
                                         statusRaw: "inProgress"))
            try context.save()
        }

        let container = try ModelContainer.makeDarts(url: url)
        let context = ModelContext(container)
        let player = try #require(try context.fetch(FetchDescriptor<Player>()).first)
        #expect(player.id == playerID && player.name == "Sara")
        #expect(player.checkoutStyle == .learned && player.scoringNumber == 20 && player.favouriteDouble == nil)
        #expect(try context.fetchCount(FetchDescriptor<Game>()) == 1)
        // The new settings save in the migrated store.
        player.checkoutStyle = .chosen
        player.favouriteDouble = 16
        try context.save()
        let again = try #require(try ModelContext(container).fetch(FetchDescriptor<Player>()).first)
        #expect(again.checkoutStyle == .chosen && again.favouriteDouble == 16)
    }
}

extension MigrationTests {
    @Test func version3StoreMigratesToVersion4() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("migration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("store.sqlite")

        // Write data with the frozen version 3 schema, as the app of version 3 did.
        let playerID = UUID()
        let gameID = UUID()
        do {
            let schema = Schema(versionedSchema: SchemaV3.self)
            let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, migrationPlan: Version3Plan.self, configurations: [configuration])
            let context = container.mainContext
            context.insert(SchemaV3.Player(id: playerID, name: "Erik", colorName: "orange", checkoutStyleRaw: "chosen",
                                           scoringNumber: 19, favouriteDouble: 16))
            let game = SchemaV3.Game(id: gameID, modeRaw: "x01", configData: Data("{}".utf8), playerIDs: [playerID],
                                     statusRaw: "completed")
            context.insert(game)
            for (index, code) in ["T20", "S1", "D20"].enumerated() {
                let dart = SchemaV3.DartThrow(playerID: playerID, sequence: index, setIndex: 0, legIndex: 0, visitIndex: 0,
                                              dartInVisit: index, segmentCode: code)
                context.insert(dart)
                dart.game = game
            }
            try context.save()
        }

        let container = try ModelContainer.makeDarts(url: url)
        let context = ModelContext(container)
        let player = try #require(try context.fetch(FetchDescriptor<Player>()).first)
        #expect(player.id == playerID && player.checkoutStyle == .chosen && player.scoringNumber == 19)
        #expect(player.favouriteDouble == 16 && player.usualScoringTargetCode == nil)
        let game = try #require(try context.fetch(FetchDescriptor<Game>()).first)
        #expect(game.id == gameID && game.sortedDarts.map(\.segmentCode) == ["T20", "S1", "D20"])
        #expect(game.darts.allSatisfy { $0.suggestedTargetCode == nil })

        // The new fields save in the migrated store.
        player.usualScoringTargetCode = "T19"
        game.sortedDarts[0].suggestedTargetCode = "T20"
        try context.save()
        let again = ModelContext(container)
        #expect(try again.fetch(FetchDescriptor<Player>()).first?.usualScoringTargetCode == "T19")
        #expect(try again.fetch(FetchDescriptor<Game>()).first?.sortedDarts.first?.suggestedTargetCode == "T20")
    }
}

extension MigrationTests {
    @Test func version4StoreMigratesToVersion5() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("migration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("store.sqlite")

        // Write data with the frozen version 4 schema, as the app of version 4 did.
        let playerIDs = [UUID(), UUID()]
        let gameID = UUID()
        do {
            let schema = Schema(versionedSchema: SchemaV4.self)
            let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, migrationPlan: Version4Plan.self, configurations: [configuration])
            let context = container.mainContext
            context.insert(SchemaV4.Player(id: playerIDs[0], name: "Anna", colorName: "green", usualScoringTargetCode: "T19"))
            context.insert(SchemaV4.Player(id: playerIDs[1], name: "Erik", colorName: "orange"))
            let game = SchemaV4.Game(id: gameID, modeRaw: "x01", configData: Data("{}".utf8), playerIDs: playerIDs,
                                     statusRaw: "completed")
            context.insert(game)
            let dart = SchemaV4.DartThrow(playerID: playerIDs[0], sequence: 0, setIndex: 0, legIndex: 0, visitIndex: 0,
                                          dartInVisit: 0, segmentCode: "T20", suggestedTargetCode: "T20")
            context.insert(dart)
            dart.game = game
            try context.save()
        }

        let container = try ModelContainer.makeDarts(url: url)
        let context = ModelContext(container)
        #expect(try context.fetch(FetchDescriptor<Player>()).count == 2)
        let game = try #require(try context.fetch(FetchDescriptor<Game>()).first)
        #expect(game.id == gameID && game.sortedDarts.map(\.suggestedTargetCode) == ["T20"])
        #expect(game.tournamentID == nil && game.tournamentRound == nil && game.tournamentMatch == nil)
        #expect(try context.fetch(FetchDescriptor<Tournament>()).isEmpty)

        // The new model and fields save in the migrated store.
        let tournament = Tournament(name: "Friday Cup", configData: Data("{}".utf8), playerIDs: playerIDs)
        context.insert(tournament)
        game.tournamentID = tournament.id
        game.tournamentRound = 0
        game.tournamentMatch = 1
        try context.save()
        let again = ModelContext(container)
        #expect(try again.fetch(FetchDescriptor<Tournament>()).first?.name == "Friday Cup")
        let linked = try again.fetch(FetchDescriptor<Game>()).first
        #expect(linked?.tournamentID == tournament.id && linked?.tournamentMatch == 1)
    }
}

extension MigrationTests {
    @Test func version5StoreMigratesToVersion6() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("migration-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let url = folder.appendingPathComponent("store.sqlite")

        // Write data with the frozen version 5 schema, as the app of version 5 did.
        let playerID = UUID()
        let gameID = UUID()
        let tournamentID = UUID()
        do {
            let schema = Schema(versionedSchema: SchemaV5.self)
            let configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
            let container = try ModelContainer(for: schema, migrationPlan: Version5Plan.self, configurations: [configuration])
            let context = container.mainContext
            context.insert(SchemaV5.Player(id: playerID, name: "Sara", colorName: "teal"))
            context.insert(SchemaV5.Tournament(id: tournamentID, name: "Cup", configData: Data("{}".utf8), playerIDs: [playerID]))
            let game = SchemaV5.Game(id: gameID, modeRaw: "x01", configData: Data("{}".utf8), playerIDs: [playerID],
                                     statusRaw: "inProgress")
            game.tournamentID = tournamentID
            context.insert(game)
            for index in 0..<2 {
                let dart = SchemaV5.DartThrow(playerID: playerID, sequence: index, setIndex: 0, legIndex: 0, visitIndex: 0,
                                              dartInVisit: index, segmentCode: "S20", suggestedTargetCode: "T20")
                context.insert(dart)
                dart.game = game
            }
            try context.save()
        }

        let container = try ModelContainer.makeDarts(url: url)
        let context = ModelContext(container)
        let game = try #require(try context.fetch(FetchDescriptor<Game>()).first)
        #expect(game.id == gameID && game.tournamentID == tournamentID)
        #expect(game.sortedDarts.map(\.suggestedTargetCode) == ["T20", "T20"])
        #expect(game.sortedDarts.map(\.bankedAfter) == [false, false], "Old darts have no bank")
        #expect(try context.fetch(FetchDescriptor<Tournament>()).first?.name == "Cup")

        // The new field saves in the migrated store.
        game.sortedDarts[1].bankedAfter = true
        try context.save()
        let again = ModelContext(container)
        #expect(try again.fetch(FetchDescriptor<Game>()).first?.sortedDarts.map(\.bankedAfter) == [false, true])
    }
}

/// The migration plan of the app of version 5.
private enum Version5Plan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self]
    }
    static var stages: [MigrationStage] {
        [DartsMigrationPlan.v1ToV2, DartsMigrationPlan.v2ToV3, DartsMigrationPlan.v3ToV4, DartsMigrationPlan.v4ToV5]
    }
}

/// The migration plan of the app of version 4.
private enum Version4Plan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self] }
    static var stages: [MigrationStage] {
        [DartsMigrationPlan.v1ToV2, DartsMigrationPlan.v2ToV3, DartsMigrationPlan.v3ToV4]
    }
}

/// The migration plan of the app of version 3.
private enum Version3Plan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self, SchemaV3.self] }
    static var stages: [MigrationStage] { [DartsMigrationPlan.v1ToV2, DartsMigrationPlan.v2ToV3] }
}

/// The migration plan of the app of version 2.
private enum Version2Plan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self, SchemaV2.self] }
    static var stages: [MigrationStage] { [DartsMigrationPlan.v1ToV2] }
}
