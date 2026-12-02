import DartsCore
import Foundation
import SwiftData

extension LegacyPlayerStats {
    /// The numbers as the value type of DartsCore.
    var stats: LegacyStats {
        LegacyStats(matches: .init(played: matchesPlayed, won: matchesWon),
                    legs: .init(played: legsPlayed, won: legsWon),
                    darts: .init(total: dartsTotal, averagePerMatch: dartsAveragePerMatch,
                                 doublePercent: doublePercent, triplePercent: triplePercent),
                    averages: .init(threeDart: threeDartAverage, first9: first9Average),
                    visits: .init(highest: highestVisit, range60to99: visits60to99, range100to139: visits100to139,
                                  range140to179: visits140to179, count180: visits180),
                    checkout: .init(highest: highestCheckout, bestLegDarts: bestLegDarts, percent: checkoutPercent),
                    segments: .init(isEstimated: segmentsEstimated, counts: segmentCounts))
    }

    convenience init(id: UUID = UUID(), playerID: UUID, legacyName: String, source: String, capturedAt: String,
                     importedAt: Date = .now, stats s: LegacyStats) {
        self.init(id: id, playerID: playerID, legacyName: legacyName, source: source, capturedAt: capturedAt,
                  importedAt: importedAt, matchesPlayed: s.matches.played, matchesWon: s.matches.won,
                  legsPlayed: s.legs.played, legsWon: s.legs.won, dartsTotal: s.darts.total,
                  dartsAveragePerMatch: s.darts.averagePerMatch, doublePercent: s.darts.doublePercent,
                  triplePercent: s.darts.triplePercent, threeDartAverage: s.averages.threeDart,
                  first9Average: s.averages.first9, highestVisit: s.visits.highest,
                  visits60to99: s.visits.range60to99, visits100to139: s.visits.range100to139,
                  visits140to179: s.visits.range140to179, visits180: s.visits.count180,
                  highestCheckout: s.checkout.highest, bestLegDarts: s.checkout.bestLegDarts,
                  checkoutPercent: s.checkout.percent, segmentsEstimated: s.segments.isEstimated,
                  segmentCounts: s.segments.counts)
    }
}

/// Import and removal of old-app stats (SPEC §7.4).
nonisolated enum LegacyStatsService {
    /// Where the stats of one player of the file go.
    enum Target: Hashable, Sendable {
        case existing(UUID)
        case newPlayer
    }

    enum ImportError: LocalizedError {
        case unreadable(String)
        case invalid(String)
        case badAssignment(String)

        var errorDescription: String? {
            switch self {
            case .unreadable(let detail): "The file is not an old-app stats file. \(detail)"
            case .invalid(let detail): "The file is not valid. \(detail)"
            case .badAssignment(let detail): detail
            }
        }
    }

    /// Reads and fully validates a file. Changes nothing. Returns the file and its warnings.
    static func read(_ data: Data) throws -> (file: LegacyStatsFile, warnings: [LegacyStatsFile.Warning]) {
        let file: LegacyStatsFile
        do {
            file = try LegacyStatsFile.decode(data)
        } catch {
            throw ImportError.unreadable(error.localizedDescription)
        }
        do {
            let warnings = try file.validate()
            return (file, warnings)
        } catch {
            throw ImportError.invalid(error.description)
        }
    }

    /// The suggested target for each player of the file: an existing player with the same name
    /// (case-insensitive), else a new player.
    static func suggestedTargets(for file: LegacyStatsFile, players: [(id: UUID, name: String)]) -> [Target] {
        file.players.map { entry in
            let name = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
            if let match = players.first(where: { $0.name.compare(name, options: .caseInsensitive) == .orderedSame }) {
                return .existing(match.id)
            }
            return .newPlayer
        }
    }

    /// Imports the file in one save. Each player gets at most one record: an import replaces the record
    /// of the player, so the same file imports again without change. If something fails, nothing changes.
    @discardableResult
    static func importFile(_ file: LegacyStatsFile, targets: [Target], context: ModelContext,
                           now: Date = .now) throws -> [UUID] {
        guard targets.count == file.players.count else { throw ImportError.badAssignment("Choose a player for each entry.") }
        let existing = targets.compactMap { if case .existing(let id) = $0 { id } else { nil } }
        guard Set(existing).count == existing.count else {
            throw ImportError.badAssignment("Two entries of the file go to the same player. Choose different players.")
        }
        do {
            let colors = PlayerColor.allCases
            var playerIDs: [UUID] = []
            for (index, (entry, target)) in zip(file.players, targets).enumerated() {
                let playerID: UUID
                switch target {
                case .existing(let id):
                    playerID = id
                case .newPlayer:
                    let player = Player(name: entry.name.trimmingCharacters(in: .whitespacesAndNewlines),
                                        colorName: colors[index % colors.count].rawValue)
                    context.insert(player)
                    playerID = player.id
                }
                let old = try context.fetch(FetchDescriptor<LegacyPlayerStats>(predicate: #Predicate { $0.playerID == playerID }))
                for record in old { context.delete(record) }
                context.insert(LegacyPlayerStats(playerID: playerID,
                                                 legacyName: entry.name.trimmingCharacters(in: .whitespacesAndNewlines),
                                                 source: file.source,
                                                 capturedAt: file.capturedAt, importedAt: now, stats: entry.stats))
                playerIDs.append(playerID)
            }
            try context.save()
            return playerIDs
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Removes the old-app stats of one player, or of all players with `nil`.
    static func remove(playerID: UUID?, context: ModelContext) throws {
        let descriptor = playerID.map { id in FetchDescriptor<LegacyPlayerStats>(predicate: #Predicate { $0.playerID == id }) }
            ?? FetchDescriptor<LegacyPlayerStats>()
        do {
            for record in try context.fetch(descriptor) { context.delete(record) }
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// The old-app stats by player.
    static func statsByPlayer(context: ModelContext) throws -> [UUID: LegacyStats] {
        let records = try context.fetch(FetchDescriptor<LegacyPlayerStats>())
        return Dictionary(records.map { ($0.playerID, $0.stats) }, uniquingKeysWith: { first, _ in first })
    }
}
