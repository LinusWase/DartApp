import Foundation
import SwiftData

/// Version 6 of the persistent data model: version 5 plus the bank of Double or Nothing (`DartThrow.bankedAfter`).
///
/// Do not change these models. For a model change, add `SchemaV7` with a migration stage in
/// `DartsMigrationPlan`, and move the type aliases at the end of this file to the new version.
enum SchemaV6: VersionedSchema {
    static let versionIdentifier = Schema.Version(6, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Player.self, Game.self, DartThrow.self, LegacyPlayerStats.self, Tournament.self]
    }

    /// A person who plays. A player with games is archived, never deleted.
    @Model
    final class Player {
        @Attribute(.unique) var id: UUID
        var name: String
        /// A name from `PlayerColor`.
        var colorName: String
        /// An optional emoji that the avatar shows instead of the initials.
        var emoji: String?
        var createdAt: Date
        /// An archived player does not show in the player picker. The statistics stay.
        var isArchived: Bool
        /// A `CheckoutStyle` raw value: how the app suggests X01 checkout routes for the player.
        var checkoutStyleRaw: String = "learned"
        /// The number for setup darts with the style "My Choice" (1...20).
        var scoringNumber: Int = 20
        /// The favourite double with the style "My Choice": 1...20, 25 for the bull, or `nil`.
        var favouriteDouble: Int?
        /// The segment that the player usually aims at to score in X01 (a `Segment.code`, for example `T20`),
        /// or `nil` when the player did not set one. The statistics assume this target in the scoring phase.
        var usualScoringTargetCode: String?

        init(id: UUID = UUID(), name: String, colorName: String, emoji: String? = nil,
             createdAt: Date = .now, isArchived: Bool = false, checkoutStyleRaw: String = "learned",
             scoringNumber: Int = 20, favouriteDouble: Int? = nil, usualScoringTargetCode: String? = nil) {
            self.id = id
            self.name = name
            self.colorName = colorName
            self.emoji = emoji
            self.createdAt = createdAt
            self.isArchived = isArchived
            self.checkoutStyleRaw = checkoutStyleRaw
            self.scoringNumber = scoringNumber
            self.favouriteDouble = favouriteDouble
            self.usualScoringTargetCode = usualScoringTargetCode
        }
    }

    /// One game: the configuration, the players in throw order and the dart log.
    /// The game state comes only from a replay of the dart log.
    @Model
    final class Game {
        @Attribute(.unique) var id: UUID
        /// A `GameMode` raw value.
        var modeRaw: String
        /// The JSON-encoded configuration of the mode (for example `X01Config`).
        var configData: Data
        /// The players in throw order.
        var playerIDs: [UUID]
        /// A `GameStatus` raw value.
        var statusRaw: String
        var createdAt: Date
        var updatedAt: Date
        var completedAt: Date?
        /// The winners. More than one player for a shared win.
        var winnerIDs: [UUID]
        /// Reserved for a future import of statistics from the old app.
        var isImported: Bool = false
        /// The tournament of the game, or `nil` for a normal game.
        var tournamentID: UUID?
        /// The round of the match in the tournament (0 is the first round). Only with `tournamentID`.
        var tournamentRound: Int?
        /// The match index in its round. Only with `tournamentID`.
        var tournamentMatch: Int?

        @Relationship(deleteRule: .cascade, inverse: \DartThrow.game)
        var darts: [DartThrow] = []

        init(id: UUID = UUID(), modeRaw: String, configData: Data, playerIDs: [UUID],
             statusRaw: String, createdAt: Date = .now, isImported: Bool = false) {
            self.id = id
            self.modeRaw = modeRaw
            self.configData = configData
            self.playerIDs = playerIDs
            self.statusRaw = statusRaw
            self.createdAt = createdAt
            self.updatedAt = createdAt
            self.completedAt = nil
            self.winnerIDs = []
            self.isImported = isImported
        }
    }

    /// A knockout tournament (`TournamentConfig`). Each match is a 2-player X01 `Game` with `tournamentID`.
    /// The bracket comes only from the seeding and the completed matches (`Bracket.from`).
    @Model
    final class Tournament {
        @Attribute(.unique) var id: UUID
        var name: String
        /// The JSON-encoded `TournamentConfig`.
        var configData: Data
        /// The players in seed order (seed 1 first).
        var playerIDs: [UUID]
        var createdAt: Date
        var completedAt: Date?
        /// The champion, when the final is complete.
        var winnerID: UUID?

        init(id: UUID = UUID(), name: String, configData: Data, playerIDs: [UUID], createdAt: Date = .now) {
            self.id = id
            self.name = name
            self.configData = configData
            self.playerIDs = playerIDs
            self.createdAt = createdAt
            self.completedAt = nil
            self.winnerID = nil
        }
    }

    /// One thrown dart. `sequence` gives the order in the game (0, 1, 2, ...).
    @Model
    final class DartThrow {
        @Attribute(.unique) var id: UUID
        var game: Game?
        var playerID: UUID
        var sequence: Int
        var setIndex: Int
        var legIndex: Int
        var visitIndex: Int
        var dartInVisit: Int
        /// A `Segment.code` value from DartsCore.
        var segmentCode: String
        var timestamp: Date
        /// The next dart of the X01 checkout route that the game screen showed before this dart
        /// (a `Segment.code`), or `nil` when no route showed. Darts from before version 4 have `nil`.
        var suggestedTargetCode: String?
        /// Double or Nothing: true when the player banked the pot after this dart. The bank is not a dart, so the
        /// dart log stores it with the dart before it. False for the other darts and for darts from before version 6.
        var bankedAfter: Bool = false

        init(id: UUID = UUID(), playerID: UUID, sequence: Int, setIndex: Int, legIndex: Int,
             visitIndex: Int, dartInVisit: Int, segmentCode: String, timestamp: Date = .now,
             suggestedTargetCode: String? = nil, bankedAfter: Bool = false) {
            self.id = id
            self.playerID = playerID
            self.sequence = sequence
            self.setIndex = setIndex
            self.legIndex = legIndex
            self.visitIndex = visitIndex
            self.dartInVisit = dartInVisit
            self.segmentCode = segmentCode
            self.timestamp = timestamp
            self.suggestedTargetCode = suggestedTargetCode
            self.bankedAfter = bankedAfter
        }
    }

    /// The X01 statistics of one player from the old app (SPEC §7.4). At most one record for each player.
    /// The import replaces the record. The app never makes games or darts from these numbers.
    @Model
    final class LegacyPlayerStats {
        @Attribute(.unique) var id: UUID
        /// The player (`Player.id`). The link is by ID, like `DartThrow.playerID`.
        var playerID: UUID
        /// The name in the old app.
        var legacyName: String
        var source: String
        /// The date of the screenshots, `YYYY-MM-DD`.
        var capturedAt: String
        var importedAt: Date

        var matchesPlayed: Int
        var matchesWon: Int
        var legsPlayed: Int
        var legsWon: Int
        var dartsTotal: Int
        var dartsAveragePerMatch: Double?
        var doublePercent: Double
        var triplePercent: Double
        var threeDartAverage: Double
        var first9Average: Double
        var highestVisit: Int
        var visits60to99: Int
        var visits100to139: Int
        var visits140to179: Int
        var visits180: Int
        var highestCheckout: Int
        var bestLegDarts: Int?
        var checkoutPercent: Double
        var segmentsEstimated: Bool
        /// Keys as in the file: `miss`, `S1`…`T20`, `S25`, `D25`.
        var segmentCounts: [String: Int]

        init(id: UUID = UUID(), playerID: UUID, legacyName: String, source: String, capturedAt: String,
             importedAt: Date = .now, matchesPlayed: Int, matchesWon: Int, legsPlayed: Int, legsWon: Int,
             dartsTotal: Int, dartsAveragePerMatch: Double?, doublePercent: Double, triplePercent: Double,
             threeDartAverage: Double, first9Average: Double, highestVisit: Int, visits60to99: Int,
             visits100to139: Int, visits140to179: Int, visits180: Int, highestCheckout: Int, bestLegDarts: Int?,
             checkoutPercent: Double, segmentsEstimated: Bool, segmentCounts: [String: Int]) {
            self.id = id
            self.playerID = playerID
            self.legacyName = legacyName
            self.source = source
            self.capturedAt = capturedAt
            self.importedAt = importedAt
            self.matchesPlayed = matchesPlayed
            self.matchesWon = matchesWon
            self.legsPlayed = legsPlayed
            self.legsWon = legsWon
            self.dartsTotal = dartsTotal
            self.dartsAveragePerMatch = dartsAveragePerMatch
            self.doublePercent = doublePercent
            self.triplePercent = triplePercent
            self.threeDartAverage = threeDartAverage
            self.first9Average = first9Average
            self.highestVisit = highestVisit
            self.visits60to99 = visits60to99
            self.visits100to139 = visits100to139
            self.visits140to179 = visits140to179
            self.visits180 = visits180
            self.highestCheckout = highestCheckout
            self.bestLegDarts = bestLegDarts
            self.checkoutPercent = checkoutPercent
            self.segmentsEstimated = segmentsEstimated
            self.segmentCounts = segmentCounts
        }
    }
}

typealias Player = SchemaV6.Player
typealias Game = SchemaV6.Game
typealias DartThrow = SchemaV6.DartThrow
typealias LegacyPlayerStats = SchemaV6.LegacyPlayerStats
typealias Tournament = SchemaV6.Tournament
