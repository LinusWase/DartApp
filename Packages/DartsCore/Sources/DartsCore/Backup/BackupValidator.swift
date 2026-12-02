import Foundation

/// A problem in a backup file. The import stops at the first problem and changes nothing.
public enum BackupError: Error, Hashable, Sendable, CustomStringConvertible {
    case unsupportedVersion(Int)
    case duplicateID(String)
    case emptyPlayerName(UUID)
    case badPlayer(UUID, String)
    case badGame(UUID, String)
    case badLegacyStats(String, String)

    public var description: String {
        switch self {
        case .unsupportedVersion(let version):
            "The file has format version \(version). This app reads version \(BackupFile.currentFormatVersion) or lower."
        case .duplicateID(let id): "The file contains the ID \(id) more than one time."
        case .emptyPlayerName(let id): "Player \(id) has no name."
        case .badPlayer(let id, let reason): "Player \(id): \(reason)"
        case .badGame(let id, let reason): "Game \(id): \(reason)"
        case .badLegacyStats(let name, let reason): "Old-app stats of \(name): \(reason)"
        }
    }
}

/// Checks a backup file fully before the app changes data.
///
/// The check replays each game with the rules engine. Each stored dart must have the position
/// that the engine calculates, and the status and winners must agree with the replay.
public enum BackupValidator {
    /// The status values that the app stores.
    public static let statuses: Set = ["inProgress", "completed"]

    /// True for the code of a segment that scores (not miss, not bounce-out).
    static func isScoringCode(_ code: String) -> Bool {
        guard let segment = Segment(code: code) else { return false }
        return segment.code == code && segment.isHit
    }

    public static func validate(_ file: BackupFile) throws(BackupError) {
        guard (1...BackupFile.currentFormatVersion).contains(file.formatVersion) else {
            throw .unsupportedVersion(file.formatVersion)
        }
        var playerIDs = Set<UUID>()
        for player in file.players {
            guard playerIDs.insert(player.id).inserted else { throw .duplicateID(player.id.uuidString) }
            guard !player.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw .emptyPlayerName(player.id)
            }
            if let style = player.checkoutStyle, !BackupPlayer.checkoutStyles.contains(style) {
                throw .badPlayer(player.id, "The checkout style \(style) is unknown.")
            }
            if let number = player.scoringNumber, !(1...20).contains(number) {
                throw .badPlayer(player.id, "The scoring number must be 1 to 20.")
            }
            if let double = player.favouriteDouble, !((1...20).contains(double) || double == 25) {
                throw .badPlayer(player.id, "The favourite double must be 1 to 20, or 25 for the bull.")
            }
            if let code = player.usualScoringTarget, !isScoringCode(code) {
                throw .badPlayer(player.id, "The usual scoring target '\(code)' is not a segment that scores.")
            }
        }
        var legacyPlayers = Set<UUID>()
        var legacyIDs = Set<UUID>()
        for record in file.legacyStats ?? [] {
            guard legacyIDs.insert(record.id).inserted else { throw .duplicateID(record.id.uuidString) }
            guard playerIDs.contains(record.playerID) else {
                throw .badLegacyStats(record.legacyName, "The player is not in the file.")
            }
            guard legacyPlayers.insert(record.playerID).inserted else {
                throw .badLegacyStats(record.legacyName, "The player has more than one record.")
            }
            let single = LegacyStatsFile(source: record.source, capturedAt: record.capturedAt,
                                         players: [LegacyStatsPlayer(name: record.legacyName.isEmpty ? "?" : record.legacyName,
                                                                     stats: record.stats)])
            do {
                try single.validate()
            } catch {
                throw .badLegacyStats(record.legacyName, error.description)
            }
        }
        var gameIDs = Set<UUID>()
        var dartIDs = Set<UUID>()
        for game in file.games {
            guard gameIDs.insert(game.id).inserted else { throw .duplicateID(game.id.uuidString) }
            for dart in game.darts {
                guard dartIDs.insert(dart.id).inserted else { throw .duplicateID(dart.id.uuidString) }
            }
            try validate(game, knownPlayers: playerIDs)
        }
    }

    private static func validate(_ game: BackupGame, knownPlayers: Set<UUID>) throws(BackupError) {
        func fail(_ reason: String) -> BackupError { .badGame(game.id, reason) }

        guard (1...8).contains(game.playerIDs.count), Set(game.playerIDs).count == game.playerIDs.count else {
            throw fail("The game must have 1 to 8 different players.")
        }
        guard game.playerIDs.allSatisfy(knownPlayers.contains) else {
            throw fail("The game refers to a player that is not in the file.")
        }
        guard statuses.contains(game.status) else { throw fail("Unknown status '\(game.status)'.") }
        guard game.winnerIDs.allSatisfy(game.playerIDs.contains) else {
            throw fail("A winner is not a player of the game.")
        }
        for (index, dart) in game.darts.enumerated() where dart.sequence != index {
            throw fail("The darts are not in sequence 0, 1, 2, ... (dart \(index)).")
        }
        var segments: [Segment] = []
        segments.reserveCapacity(game.darts.count)
        for dart in game.darts {
            guard let segment = Segment(code: dart.segment), segment.code == dart.segment else {
                throw fail("Dart \(dart.sequence) has the unknown segment '\(dart.segment)'.")
            }
            if let code = dart.suggestedTarget, !isScoringCode(code) {
                throw fail("Dart \(dart.sequence) has the unknown suggested target '\(code)'.")
            }
            segments.append(segment)
        }

        guard let type = GameModes.type(for: game.mode) else { throw fail("Unknown mode '\(game.mode)'.") }
        try validateReplay(type, game: game, segments: segments)
    }

    /// Replays the game with the engine of its mode and compares positions, status and winners.
    private static func validateReplay<G: DartGame>(_: G.Type, game: BackupGame,
                                                    segments: [Segment]) throws(BackupError) {
        func fail(_ reason: String) -> BackupError { .badGame(game.id, reason) }
        let config: G.Config
        do {
            config = try JSONDecoder().decode(G.Config.self, from: JSONEncoder().encode(game.config))
        } catch {
            throw fail("The \(game.mode) configuration is not valid.")
        }
        guard config.isValid, G.playerCountRange.contains(game.playerIDs.count) else {
            throw fail("The \(game.mode) configuration is not valid.")
        }
        var state = G(config: config, playerCount: game.playerIDs.count)
        for (dart, segment) in zip(game.darts, segments) {
            guard let outcome = state.play(segment) else {
                throw fail("Dart \(dart.sequence) comes after the end of the game.")
            }
            let p = outcome.position
            guard game.playerIDs[p.playerIndex] == dart.playerID, p.setIndex == dart.setIndex,
                  p.legIndex == dart.legIndex, p.visitIndex == dart.visitIndex,
                  p.dartInVisit == dart.dartInVisit else {
                throw fail("Dart \(dart.sequence) has a position that does not agree with the rules.")
            }
        }
        if game.status == "completed" {
            guard state.isFinished, game.winnerIDs == state.winnerIndices.map({ game.playerIDs[$0] }) else {
                throw fail("The game is completed, but the darts do not give the stored winners.")
            }
            guard game.completedAt != nil else { throw fail("The completed game has no completion time.") }
        } else {
            guard !state.isFinished, game.winnerIDs.isEmpty else {
                throw fail("The game is in progress, but the darts end the game.")
            }
            guard game.completedAt == nil else { throw fail("The game in progress has a completion time.") }
        }
    }
}
