import Foundation
import SwiftData

/// Version 1 of the persistent data model.
///
/// Do not change these models. For a model change, add `SchemaV2` with a migration stage
/// in `DartsMigrationPlan`, and move the type aliases at the end of this file to the new version.
enum SchemaV1: VersionedSchema {
    static let versionIdentifier = Schema.Version(1, 0, 0)

    static var models: [any PersistentModel.Type] {
        [Player.self, Game.self, DartThrow.self]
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

        init(id: UUID = UUID(), name: String, colorName: String, emoji: String? = nil,
             createdAt: Date = .now, isArchived: Bool = false) {
            self.id = id
            self.name = name
            self.colorName = colorName
            self.emoji = emoji
            self.createdAt = createdAt
            self.isArchived = isArchived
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

        init(id: UUID = UUID(), playerID: UUID, sequence: Int, setIndex: Int, legIndex: Int,
             visitIndex: Int, dartInVisit: Int, segmentCode: String, timestamp: Date = .now) {
            self.id = id
            self.playerID = playerID
            self.sequence = sequence
            self.setIndex = setIndex
            self.legIndex = legIndex
            self.visitIndex = visitIndex
            self.dartInVisit = dartInVisit
            self.segmentCode = segmentCode
            self.timestamp = timestamp
        }
    }
}

typealias Player = SchemaV1.Player
typealias Game = SchemaV1.Game
typealias DartThrow = SchemaV1.DartThrow
