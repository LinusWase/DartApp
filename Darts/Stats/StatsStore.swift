import DartsCore
import Foundation
import Observation
import SwiftData

/// The analyses of all completed games, shared by the Stats tab and the player statistics.
/// The store loads again only when the completed games changed. The load runs off the main thread.
@Observable
final class StatsStore {
    private(set) var analyses: [GameAnalysis] = []
    private(set) var isLoading = false
    /// Increases after each load, so that views recompute their reports.
    private(set) var version = 0
    private(set) var errorMessage: String?
    private var signature: Signature?

    private struct Signature: Equatable, Sendable {
        var completedGames: Int
        var lastUpdate: Date?
        var totalGames: Int
    }

    private nonisolated static let completedRaw = GameStatus.completed.rawValue

    /// Forgets the last load, so that the next refresh loads again. Call it after changes that the
    /// signature can miss (for example a Replace All import).
    func invalidate() {
        signature = nil
    }

    /// Loads the analyses if the completed games changed since the last load.
    /// A change during a load starts one more load at the end.
    func refreshIfNeeded(container: ModelContainer) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        while true {
            let current = Self.signature(container.mainContext)
            guard current != signature else { return }
            do {
                // Fetch, replay and analyse in a background task with its own context.
                analyses = try await Task.detached(priority: .userInitiated) {
                    try Self.loadAnalyses(container: container)
                }.value
                signature = current
                errorMessage = nil
                version += 1
            } catch {
                errorMessage = error.localizedDescription
                return
            }
        }
    }

    private static func signature(_ context: ModelContext) -> Signature {
        let completed = completedRaw
        var latest = FetchDescriptor<Game>(predicate: #Predicate { $0.statusRaw == completed },
                                           sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        latest.fetchLimit = 1
        return Signature(
            completedGames: (try? context.fetchCount(FetchDescriptor<Game>(predicate: #Predicate { $0.statusRaw == completed }))) ?? 0,
            lastUpdate: (try? context.fetch(latest))?.first?.updatedAt,
            totalGames: (try? context.fetchCount(FetchDescriptor<Game>())) ?? 0)
    }

    /// Reads the completed games in a new context and analyses them. Runs off the main thread.
    nonisolated static func loadAnalyses(container: ModelContainer) throws -> [GameAnalysis] {
        let context = ModelContext(container)
        let completed = completedRaw
        let games = try context.fetch(FetchDescriptor<Game>(predicate: #Predicate { $0.statusRaw == completed }))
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

/// Calculates the report for a filter off the main thread. A newer request replaces an older one,
/// and an older result never replaces a newer one.
@Observable
final class StatsReportModel {
    private(set) var report: StatsReport?
    private var key: Key?
    private var task: Task<Void, Never>?

    struct Key: Hashable {
        var filter: StatsFilter
        var version: Int
        var granularity: StatsEngine.Granularity
    }

    func update(analyses: [GameAnalysis], key: Key) {
        guard key != self.key else { return }
        self.key = key
        task?.cancel()
        task = Task {
            let result = await Task.detached(priority: .userInitiated) {
                StatsReport.calculate(analyses, filter: key.filter, granularity: key.granularity)
            }.value
            guard !Task.isCancelled, self.key == key else { return }
            report = result
        }
    }

    /// The report if it belongs to the current filter, else `nil` (the view shows a spinner).
    var currentReport: StatsReport? {
        guard let report, report.filter == key?.filter else { return nil }
        return report
    }
}
