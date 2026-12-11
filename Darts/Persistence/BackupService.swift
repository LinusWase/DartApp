import DartsCore
import Foundation
import SwiftData

/// Export and import of backup files. See `docs/BACKUP_FORMAT.md`.
/// The functions use the context that the caller gives. Call them with a background `ModelContext`
/// in a detached task, because a backup of years of games takes seconds.
nonisolated enum BackupService {
    enum ImportMode {
        /// Adds players and games whose IDs are not in the store. Keeps all existing data.
        case merge
        /// Deletes all players and games, then adds the content of the file.
        case replaceAll
    }

    struct ImportResult: Equatable {
        var playersAdded = 0
        var gamesAdded = 0
        var playersSkipped = 0
        var gamesSkipped = 0
        /// Players who got old-app stats from the file.
        var legacyAdded = 0
        var tournamentsAdded = 0
        var tournamentsSkipped = 0
    }

    enum ImportError: LocalizedError {
        case unreadable(String)
        case invalid(BackupError)
        case dartIDConflict

        var errorDescription: String? {
            switch self {
            case .unreadable(let detail): "The file is not a Darts backup. \(detail)"
            case .invalid(let error): "The backup is not valid. \(error.description)"
            case .dartIDConflict: "The backup contains darts that are already in the app under other games."
            }
        }
    }

    enum ExportError: LocalizedError {
        case invalid(BackupError)

        var errorDescription: String? {
            switch self {
            case .invalid(let error): "The data does not give a valid backup, so the app did not write the file. \(error.description)"
            }
        }
    }

    // MARK: - Export

    /// Makes a backup of all players, games and darts.
    static func makeBackup(context: ModelContext, now: Date = .now) throws -> BackupFile {
        let players = try context.fetch(FetchDescriptor<Player>(sortBy: [SortDescriptor(\.createdAt)]))
        var gamesDescriptor = FetchDescriptor<Game>(sortBy: [SortDescriptor(\.createdAt)])
        gamesDescriptor.relationshipKeyPathsForPrefetching = [\Game.darts]
        let games = try context.fetch(gamesDescriptor)
        let legacy = try context.fetch(FetchDescriptor<LegacyPlayerStats>(sortBy: [SortDescriptor(\.importedAt)]))
        let tournaments = try context.fetch(FetchDescriptor<Tournament>(sortBy: [SortDescriptor(\.createdAt)]))
        return BackupFile(
            exportedAt: now,
            appVersion: appVersion,
            players: players.map {
                BackupPlayer(id: $0.id, name: $0.name, colorName: $0.colorName, emoji: $0.emoji,
                             createdAt: $0.createdAt, isArchived: $0.isArchived, checkoutStyle: $0.checkoutStyleRaw,
                             scoringNumber: $0.scoringNumber, favouriteDouble: $0.favouriteDouble,
                             usualScoringTarget: $0.usualScoringTargetCode)
            },
            games: try games.map { game in
                BackupGame(
                    id: game.id, mode: game.modeRaw,
                    config: try JSONDecoder().decode(JSONValue.self, from: game.configData),
                    playerIDs: game.playerIDs, status: game.statusRaw, createdAt: game.createdAt,
                    updatedAt: game.updatedAt, completedAt: game.completedAt, winnerIDs: game.winnerIDs,
                    isImported: game.isImported,
                    // Only Double or Nothing darts have banks, so the other modes do not read that property.
                    darts: game.sortedDarts.map { [banks = game.modeRaw == DoubleOrNothingState.modeID] in
                        BackupDart(id: $0.id, playerID: $0.playerID, sequence: $0.sequence, setIndex: $0.setIndex,
                                   legIndex: $0.legIndex, visitIndex: $0.visitIndex, dartInVisit: $0.dartInVisit,
                                   segment: $0.segmentCode, timestamp: $0.timestamp,
                                   suggestedTarget: $0.suggestedTargetCode, banked: banks && $0.bankedAfter ? true : nil)
                    },
                    tournament: game.tournamentLink)
            },
            // Always written (an empty list means: no old-app stats). A file without the key is from before the feature.
            legacyStats: legacy.map {
                BackupLegacyStats(id: $0.id, playerID: $0.playerID, legacyName: $0.legacyName, source: $0.source,
                                  capturedAt: $0.capturedAt, importedAt: $0.importedAt, stats: $0.stats)
            },
            tournaments: try tournaments.map {
                BackupTournament(id: $0.id, name: $0.name,
                                 config: try JSONDecoder().decode(TournamentConfig.self, from: $0.configData),
                                 playerIDs: $0.playerIDs, createdAt: $0.createdAt, completedAt: $0.completedAt,
                                 winnerID: $0.winnerID)
            })
    }

    /// Writes a backup to a temporary file `darts-backup-YYYY-MM-DD.json` (local date) and returns its URL.
    /// The export checks the file with the import validator first, so that it never writes a backup that the
    /// app cannot import.
    static func exportFile(context: ModelContext, now: Date = .now, calendar: Calendar = .current) throws -> URL {
        let file = try makeBackup(context: context, now: now)
        do {
            try BackupValidator.validate(file)
        } catch {
            // The validator has typed throws: `error` is a BackupError.
            throw ExportError.invalid(error)
        }
        let data = try file.encoded()
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(fileName(for: now, calendar: calendar))
        try data.write(to: url, options: .atomic)
        return url
    }

    /// Deletes the temporary folder of a CSV export (it contains player names) after the share sheet closes.
    static func removeExport(_ urls: [URL]) {
        for folder in Set(urls.map { $0.deletingLastPathComponent() }) where folder.lastPathComponent.hasPrefix("darts-csv-") {
            try? FileManager.default.removeItem(at: folder)
        }
    }

    /// Writes the CSV tables (G8) to a new temporary folder `darts-csv-YYYY-MM-DD` and returns the file URLs.
    static func exportCSV(context: ModelContext, now: Date = .now, calendar: Calendar = .current) throws -> [URL] {
        let tables = CSVExport.tables(from: try makeBackup(context: context, now: now), timeZone: calendar.timeZone)
        let name = fileName(for: now, calendar: calendar)
            .replacingOccurrences(of: "darts-backup-", with: "darts-csv-")
            .replacingOccurrences(of: ".json", with: "")
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(name, isDirectory: true)
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return try tables.map { table in
            let url = folder.appendingPathComponent(table.fileName)
            // A UTF-8 byte order mark, so that Excel shows å, ä and ö in names correctly.
            try (Data([0xEF, 0xBB, 0xBF]) + Data(table.text.utf8)).write(to: url, options: .atomic)
            return url
        }
    }

    /// `darts-backup-YYYY-MM-DD.json` with the local date.
    static func fileName(for date: Date, calendar: Calendar = .current) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let day = String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
        return "darts-backup-\(day).json"
    }

    // MARK: - Import

    /// Reads and fully validates a backup file. Changes nothing.
    static func read(_ data: Data) throws -> BackupFile {
        let file: BackupFile
        do {
            file = try BackupFile.decode(data)
        } catch {
            throw ImportError.unreadable(error.localizedDescription)
        }
        do {
            try BackupValidator.validate(file)
        } catch {
            throw ImportError.invalid(error)
        }
        return file
    }

    /// What a merge would add. Changes nothing.
    static func preview(_ file: BackupFile, mode: ImportMode, context: ModelContext) throws -> ImportResult {
        guard mode == .merge else {
            return ImportResult(playersAdded: file.players.count, gamesAdded: file.games.count,
                                legacyAdded: file.legacyStats?.count ?? 0, tournamentsAdded: file.tournaments?.count ?? 0)
        }
        let playerIDs = Set(try context.fetch(FetchDescriptor<Player>()).map(\.id))
        let gameIDs = Set(try context.fetch(FetchDescriptor<Game>()).map(\.id))
        let newPlayers = file.players.filter { !playerIDs.contains($0.id) }.count
        let newGames = file.games.filter { !gameIDs.contains($0.id) }.count
        let tournamentIDs = Set(try context.fetch(FetchDescriptor<Tournament>()).map(\.id))
        let newTournaments = (file.tournaments ?? []).filter { !tournamentIDs.contains($0.id) }.count
        let local = try context.fetch(FetchDescriptor<LegacyPlayerStats>())
        let localPlayers = Set(local.map(\.playerID))
        let localIDs = Set(local.map(\.id))
        let newLegacy = (file.legacyStats ?? []).filter { !localPlayers.contains($0.playerID) && !localIDs.contains($0.id) }.count
        return ImportResult(playersAdded: newPlayers, gamesAdded: newGames,
                            playersSkipped: file.players.count - newPlayers, gamesSkipped: file.games.count - newGames,
                            legacyAdded: newLegacy, tournamentsAdded: newTournaments,
                            tournamentsSkipped: (file.tournaments?.count ?? 0) - newTournaments)
    }

    /// Imports a validated file in one save. If something fails, the store does not change.
    @discardableResult
    static func importBackup(_ file: BackupFile, mode: ImportMode, context: ModelContext) throws -> ImportResult {
        do {
            let result = try apply(file, mode: mode, context: context)
            try context.save()
            return result
        } catch {
            context.rollback()
            throw error
        }
    }

    private static func apply(_ file: BackupFile, mode: ImportMode, context: ModelContext) throws -> ImportResult {
        var result = ImportResult()
        var existingPlayers = Set<UUID>()
        var existingGames = Set<UUID>()
        var existingTournaments = Set<UUID>()
        switch mode {
        case .replaceAll:
            for game in try context.fetch(FetchDescriptor<Game>()) { context.delete(game) }
            for tournament in try context.fetch(FetchDescriptor<Tournament>()) { context.delete(tournament) }
            for player in try context.fetch(FetchDescriptor<Player>()) { context.delete(player) }
            // A backup from before the old-app stats feature has no list: keep the records on this iPhone.
            if file.legacyStats != nil {
                for record in try context.fetch(FetchDescriptor<LegacyPlayerStats>()) { context.delete(record) }
            }
        case .merge:
            existingPlayers = Set(try context.fetch(FetchDescriptor<Player>()).map(\.id))
            existingGames = Set(try context.fetch(FetchDescriptor<Game>()).map(\.id))
            existingTournaments = Set(try context.fetch(FetchDescriptor<Tournament>()).map(\.id))
            // A unique ID upserts in SwiftData, so a dart ID that exists must stop the import.
            let newDartIDs = file.games.filter { !existingGames.contains($0.id) }.flatMap { $0.darts.map(\.id) }
            if !newDartIDs.isEmpty {
                let conflicts = try context.fetchCount(FetchDescriptor<DartThrow>(
                    predicate: #Predicate { newDartIDs.contains($0.id) }))
                if conflicts > 0 { throw ImportError.dartIDConflict }
            }
        }

        for player in file.players {
            guard !existingPlayers.contains(player.id) else {
                result.playersSkipped += 1
                continue
            }
            context.insert(Player(id: player.id, name: player.name, colorName: player.colorName, emoji: player.emoji,
                                  createdAt: player.createdAt, isArchived: player.isArchived,
                                  checkoutStyleRaw: player.checkoutStyle ?? CheckoutStyle.learned.rawValue,
                                  scoringNumber: player.scoringNumber ?? 20, favouriteDouble: player.favouriteDouble,
                                  usualScoringTargetCode: player.usualScoringTarget))
            result.playersAdded += 1
        }
        for backupGame in file.games {
            guard !existingGames.contains(backupGame.id) else {
                result.gamesSkipped += 1
                continue
            }
            let game = Game(id: backupGame.id, modeRaw: backupGame.mode,
                            configData: try JSONEncoder().encode(backupGame.config), playerIDs: backupGame.playerIDs,
                            statusRaw: backupGame.status, createdAt: backupGame.createdAt,
                            isImported: backupGame.isImported)
            game.updatedAt = backupGame.updatedAt
            game.completedAt = backupGame.completedAt
            game.winnerIDs = backupGame.winnerIDs
            game.tournamentID = backupGame.tournament?.tournamentID
            game.tournamentRound = backupGame.tournament?.round
            game.tournamentMatch = backupGame.tournament?.match
            context.insert(game)
            for dart in backupGame.darts {
                let stored = DartThrow(id: dart.id, playerID: dart.playerID, sequence: dart.sequence,
                                       setIndex: dart.setIndex, legIndex: dart.legIndex, visitIndex: dart.visitIndex,
                                       dartInVisit: dart.dartInVisit, segmentCode: dart.segment,
                                       timestamp: dart.timestamp, suggestedTargetCode: dart.suggestedTarget,
                                       bankedAfter: dart.banked ?? false)
                context.insert(stored)
                stored.game = game
            }
            result.gamesAdded += 1
        }
        // A merge keeps a tournament that is on this iPhone; its games in the file are new or already here.
        for tournament in file.tournaments ?? [] {
            guard !existingTournaments.contains(tournament.id) else {
                result.tournamentsSkipped += 1
                continue
            }
            result.tournamentsAdded += 1
            let stored = Tournament(id: tournament.id, name: tournament.name,
                                    configData: try JSONEncoder().encode(tournament.config),
                                    playerIDs: tournament.playerIDs, createdAt: tournament.createdAt)
            stored.completedAt = tournament.completedAt
            stored.winnerID = tournament.winnerID
            context.insert(stored)
        }
        if mode == .merge {
            try repairTournaments(file, existingGames: existingGames, context: context)
        }
        // Old-app stats: Replace All takes all records of the file. Merge adds a record only for a player
        // without old-app stats on this iPhone (a unique ID upserts, so a known record ID is skipped too).
        var legacyPlayers = Set<UUID>()
        var legacyIDs = Set<UUID>()
        if mode == .merge || file.legacyStats == nil {
            let local = try context.fetch(FetchDescriptor<LegacyPlayerStats>())
            legacyPlayers = Set(local.map(\.playerID))
            legacyIDs = Set(local.map(\.id))
        }
        for record in file.legacyStats ?? [] where !legacyPlayers.contains(record.playerID) && !legacyIDs.contains(record.id) {
            context.insert(LegacyPlayerStats(id: record.id, playerID: record.playerID, legacyName: record.legacyName,
                                             source: record.source, capturedAt: record.capturedAt,
                                             importedAt: record.importedAt, stats: record.stats))
            result.legacyAdded += 1
        }
        return result
    }

    /// After a merge, the local games and the file can disagree about a tournament. Links the games that are
    /// already on the iPhone (for example after Delete Tournament), then makes each touched bracket consistent.
    private static func repairTournaments(_ file: BackupFile, existingGames: Set<UUID>, context: ModelContext) throws {
        let linked = file.games.filter { $0.tournament != nil }
        let touched = Set(linked.map { $0.tournament!.tournamentID } + (file.tournaments ?? []).map(\.id))
        guard !touched.isEmpty else { return }
        let relink = linked.filter { existingGames.contains($0.id) }
        let relinkIDs = relink.map(\.id)
        if !relinkIDs.isEmpty {
            let byID = Dictionary(relink.map { ($0.id, $0.tournament!) }, uniquingKeysWith: { first, _ in first })
            for game in try context.fetch(FetchDescriptor<Game>(predicate: #Predicate { relinkIDs.contains($0.id) }))
            where game.tournamentID == nil {
                let link = byID[game.id]!
                game.tournamentID = link.tournamentID
                game.tournamentRound = link.round
                game.tournamentMatch = link.match
            }
        }
        let ids = Array(touched)
        for tournament in try context.fetch(FetchDescriptor<Tournament>(predicate: #Predicate { ids.contains($0.id) })) {
            TournamentService.repair(tournament, context: context)
        }
    }

    static var appVersion: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "?"
        let build = info?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
