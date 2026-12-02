import DartsCore
import Foundation
import Observation
import SwiftData

/// Reads the completed games in a background context and analyses them off the main thread.
@ModelActor
actor StatsLoader {
    private static let completedRaw = GameStatus.completed.rawValue

    func loadAnalyses() throws -> [GameAnalysis] {
        let completed = Self.completedRaw
        let games = try modelContext.fetch(FetchDescriptor<Game>(predicate: #Predicate { $0.statusRaw == completed }))
        let inputs: [StatsGameInput] = games.compactMap { game in
            let darts = game.darts.sorted { $0.sequence < $1.sequence }
            let segments = darts.compactMap { Segment(code: $0.segmentCode) }
            guard segments.count == darts.count else { return nil }
            return StatsGameInput(id: game.id, modeID: game.modeRaw, configData: game.configData,
                                  playerIDs: game.playerIDs, date: game.completedAt ?? game.updatedAt, darts: segments)
        }
        return StatsEngine.analyze(inputs)
    }
}

/// The analyses of all completed games, shared by the Stats tab and the player statistics.
/// The store loads again only when the completed games changed.
@Observable
final class StatsStore {
    private(set) var analyses: [GameAnalysis] = []
    private(set) var isLoading = false
    /// Increases after each load, so that views recompute their reports.
    private(set) var version = 0
    private(set) var errorMessage: String?
    private var signature: Signature?

    private struct Signature: Equatable {
        var completedGames: Int
        var lastUpdate: Date?
        var totalGames: Int
    }

    private static let completedRaw = GameStatus.completed.rawValue

    /// Loads the analyses if the completed games changed since the last load.
    func refreshIfNeeded(container: ModelContainer) async {
        let context = container.mainContext
        let completed = Self.completedRaw
        var latest = FetchDescriptor<Game>(predicate: #Predicate { $0.statusRaw == completed },
                                           sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        latest.fetchLimit = 1
        let current = Signature(
            completedGames: (try? context.fetchCount(FetchDescriptor<Game>(predicate: #Predicate { $0.statusRaw == completed }))) ?? 0,
            lastUpdate: (try? context.fetch(latest))?.first?.updatedAt,
            totalGames: (try? context.fetchCount(FetchDescriptor<Game>())) ?? 0)
        guard current != signature, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        do {
            let loader = StatsLoader(modelContainer: container)
            analyses = try await loader.loadAnalyses()
            signature = current
            errorMessage = nil
            version += 1
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
