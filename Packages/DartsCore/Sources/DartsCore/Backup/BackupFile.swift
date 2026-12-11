import Foundation

/// The backup file: all players, games and darts. `docs/BACKUP_FORMAT.md` describes the format.
///
/// Dates are seconds since 2001-01-01 00:00:00 UTC (`JSONEncoder.DateEncodingStrategy.deferredToDate`),
/// so that a round trip keeps each date exactly.
public struct BackupFile: Hashable, Sendable, Codable {
    /// The format version that this code writes.
    public static let currentFormatVersion = 1

    public var formatVersion: Int
    public var exportedAt: Date
    /// The app version that wrote the file. Only for information.
    public var appVersion: String
    public var players: [BackupPlayer]
    public var games: [BackupGame]
    /// The imported old-app stats (SPEC §7.4), or `nil` in files from before this feature.
    public var legacyStats: [BackupLegacyStats]?
    /// The knockout tournaments (C5), or `nil` in files from before this feature.
    public var tournaments: [BackupTournament]?

    public init(formatVersion: Int = BackupFile.currentFormatVersion, exportedAt: Date, appVersion: String,
                players: [BackupPlayer], games: [BackupGame], legacyStats: [BackupLegacyStats]? = nil,
                tournaments: [BackupTournament]? = nil) {
        self.formatVersion = formatVersion
        self.exportedAt = exportedAt
        self.appVersion = appVersion
        self.players = players
        self.games = games
        self.legacyStats = legacyStats
        self.tournaments = tournaments
    }

    /// Encodes the file as compact JSON with sorted keys.
    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .deferredToDate
        return try encoder.encode(self)
    }

    /// Decodes a file. Call `BackupValidator.validate(_:)` before you use the content.
    public static func decode(_ data: Data) throws -> BackupFile {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .deferredToDate
        return try decoder.decode(BackupFile.self, from: data)
    }
}

/// The imported old-app stats of one player.
public struct BackupLegacyStats: Hashable, Sendable, Codable {
    public var id: UUID
    public var playerID: UUID
    /// The name in the old app.
    public var legacyName: String
    public var source: String
    public var capturedAt: String
    public var importedAt: Date
    public var stats: LegacyStats

    public init(id: UUID, playerID: UUID, legacyName: String, source: String, capturedAt: String, importedAt: Date,
                stats: LegacyStats) {
        self.id = id
        self.playerID = playerID
        self.legacyName = legacyName
        self.source = source
        self.capturedAt = capturedAt
        self.importedAt = importedAt
        self.stats = stats
    }
}

public struct BackupPlayer: Hashable, Sendable, Codable {
    public var id: UUID
    public var name: String
    public var colorName: String
    public var emoji: String?
    public var createdAt: Date
    public var isArchived: Bool
    /// The X01 checkout style: `standard`, `learned` or `chosen`. Absent in files from before the feature (= `learned`).
    public var checkoutStyle: String?
    /// The scoring number for the style `chosen` (1...20). Absent means 20.
    public var scoringNumber: Int?
    /// The favourite double for the style `chosen`: 1...20, or 25 for the bull. Absent means none.
    public var favouriteDouble: Int?
    /// The usual X01 scoring target: a segment code that scores (for example `T20`). Absent means not set.
    public var usualScoringTarget: String?

    /// The permitted values of `checkoutStyle`.
    public static let checkoutStyles: Set = ["standard", "learned", "chosen"]

    public init(id: UUID, name: String, colorName: String, emoji: String?, createdAt: Date, isArchived: Bool,
                checkoutStyle: String? = nil, scoringNumber: Int? = nil, favouriteDouble: Int? = nil,
                usualScoringTarget: String? = nil) {
        self.id = id
        self.name = name
        self.colorName = colorName
        self.emoji = emoji
        self.createdAt = createdAt
        self.isArchived = isArchived
        self.checkoutStyle = checkoutStyle
        self.scoringNumber = scoringNumber
        self.favouriteDouble = favouriteDouble
        self.usualScoringTarget = usualScoringTarget
    }
}

public struct BackupGame: Hashable, Sendable, Codable {
    public var id: UUID
    /// The mode: `x01` (later also `cricket`, `shanghai`, `klockan`).
    public var mode: String
    /// The configuration of the mode, for example an `X01Config`.
    public var config: JSONValue
    /// The players in throw order.
    public var playerIDs: [UUID]
    /// `inProgress` or `completed`.
    public var status: String
    public var createdAt: Date
    public var updatedAt: Date
    public var completedAt: Date?
    public var winnerIDs: [UUID]
    public var isImported: Bool
    /// The dart log, sorted by `sequence`.
    public var darts: [BackupDart]
    /// The tournament match of the game, or `nil` for a normal game.
    public var tournament: BackupTournamentMatch?

    public init(id: UUID, mode: String, config: JSONValue, playerIDs: [UUID], status: String, createdAt: Date,
                updatedAt: Date, completedAt: Date?, winnerIDs: [UUID], isImported: Bool, darts: [BackupDart],
                tournament: BackupTournamentMatch? = nil) {
        self.id = id
        self.mode = mode
        self.config = config
        self.playerIDs = playerIDs
        self.status = status
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.completedAt = completedAt
        self.winnerIDs = winnerIDs
        self.isImported = isImported
        self.darts = darts
        self.tournament = tournament
    }
}

/// The link of a game to its tournament match.
public struct BackupTournamentMatch: Hashable, Sendable, Codable {
    public var tournamentID: UUID
    /// The round (0 is the first round).
    public var round: Int
    /// The match index in the round.
    public var match: Int

    public init(tournamentID: UUID, round: Int, match: Int) {
        self.tournamentID = tournamentID
        self.round = round
        self.match = match
    }

    public var key: MatchKey { MatchKey(round: round, index: match) }
}

/// A knockout tournament. The bracket comes from the seeding and the linked games.
public struct BackupTournament: Hashable, Sendable, Codable {
    public var id: UUID
    public var name: String
    public var config: TournamentConfig
    /// The players in seed order.
    public var playerIDs: [UUID]
    public var createdAt: Date
    public var completedAt: Date?
    public var winnerID: UUID?

    public init(id: UUID, name: String, config: TournamentConfig, playerIDs: [UUID], createdAt: Date,
                completedAt: Date?, winnerID: UUID?) {
        self.id = id
        self.name = name
        self.config = config
        self.playerIDs = playerIDs
        self.createdAt = createdAt
        self.completedAt = completedAt
        self.winnerID = winnerID
    }
}

public struct BackupDart: Hashable, Sendable, Codable {
    public var id: UUID
    public var playerID: UUID
    public var sequence: Int
    public var setIndex: Int
    public var legIndex: Int
    public var visitIndex: Int
    public var dartInVisit: Int
    /// A `Segment.code`.
    public var segment: String
    public var timestamp: Date
    /// The next dart of the X01 checkout route that the game screen showed before this dart (a segment code
    /// that scores). Absent when no route showed, and in files from before the feature.
    public var suggestedTarget: String?
    /// Double or Nothing only: true when the player banked the pot after this dart. Absent for the other darts.
    public var banked: Bool?

    public init(id: UUID, playerID: UUID, sequence: Int, setIndex: Int, legIndex: Int, visitIndex: Int,
                dartInVisit: Int, segment: String, timestamp: Date, suggestedTarget: String? = nil, banked: Bool? = nil) {
        self.id = id
        self.playerID = playerID
        self.sequence = sequence
        self.setIndex = setIndex
        self.legIndex = legIndex
        self.visitIndex = visitIndex
        self.dartInVisit = dartInVisit
        self.segment = segment
        self.timestamp = timestamp
        self.suggestedTarget = suggestedTarget
        self.banked = banked
    }
}
