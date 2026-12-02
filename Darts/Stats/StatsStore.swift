import DartsCore
import Foundation
import Observation
import SwiftData

/// The analyses of all completed games, shared by the Stats tab and the player statistics.
///
/// The first load reads all completed games. Later loads read only the games that are new or changed
/// (`updatedAt`), and drop the games that are gone. All reading and analysis runs off the main thread.
@Observable
final class StatsStore {
    private(set) var analyses: [GameAnalysis] = []
    private(set) var isLoading = false
    /// Increases after each load that changed the analyses, so that views recompute their reports.
    private(set) var version = 0
    private(set) var errorMessage: String?
    /// The loaded games: ID -> the `updatedAt` at load time.
    private var loaded: [UUID: Date] = [:]
    private var byID: [UUID: GameAnalysis] = [:]

    private nonisolated static let completedRaw = GameStatus.completed.rawValue

    /// Forgets all loaded games, so that the next refresh reads all of them again
    /// (for example after a Replace All import).
    func invalidate() {
        loaded = [:]
    }

    /// Loads the games that changed since the last load. A change during a load is found by the next check.
    func refreshIfNeeded(container: ModelContainer) async {
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        let known = loaded
        do {
            let delta = try await Task.detached(priority: .userInitiated) {
                try Self.loadChanges(container: container, known: known)
            }.value
            guard !delta.isEmpty else { return }
            for id in delta.removed {
                loaded[id] = nil
                byID[id] = nil
            }
            for (id, updatedAt) in delta.versions { loaded[id] = updatedAt }
            for analysis in delta.analyses { byID[analysis.gameID] = analysis }
            // Games that could not be analysed stay known, so that they are not read again and again.
            analyses = byID.values.sorted { $0.date < $1.date }
            errorMessage = nil
            version += 1
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    struct Delta: Sendable {
        var versions: [UUID: Date] = [:]
        var analyses: [GameAnalysis] = []
        var removed: [UUID] = []
        var isEmpty: Bool { versions.isEmpty && removed.isEmpty }
    }

    /// Compares the completed games with `known` and analyses the new and changed ones. Runs off the main thread.
    nonisolated static func loadChanges(container: ModelContainer, known: [UUID: Date]) throws -> Delta {
        let context = ModelContext(container)
        let completed = completedRaw
        var versionsDescriptor = FetchDescriptor<Game>(predicate: #Predicate { $0.statusRaw == completed })
        versionsDescriptor.propertiesToFetch = [\.id, \.updatedAt]
        let current = try context.fetch(versionsDescriptor)
        var delta = Delta()
        let currentIDs = Set(current.map(\.id))
        delta.removed = known.keys.filter { !currentIDs.contains($0) }
        let changed = current.filter { known[$0.id] != $0.updatedAt }.map(\.id)
        guard !changed.isEmpty else { return delta }

        // Read the changed games with their darts prefetched: all at once for the first load, else in batches.
        func read(_ descriptor: FetchDescriptor<Game>) throws {
            var descriptor = descriptor
            descriptor.relationshipKeyPathsForPrefetching = [\Game.darts]
            for game in try context.fetch(descriptor) {
                delta.versions[game.id] = game.updatedAt
                // Read each dart's values one time, then sort plain values (property reads are slow).
                let darts = game.darts.map { ($0.sequence, $0.segmentCode) }.sorted { $0.0 < $1.0 }
                let segments = darts.compactMap { Segment(code: $0.1) }
                guard segments.count == darts.count else { continue }
                let input = StatsGameInput(id: game.id, modeID: game.modeRaw, configData: game.configData,
                                           playerIDs: game.playerIDs, date: game.completedAt ?? game.updatedAt,
                                           darts: segments)
                if let analysis = GameAnalysis.analyze(input) { delta.analyses.append(analysis) }
            }
        }
        if known.isEmpty {
            try read(FetchDescriptor<Game>(predicate: #Predicate { $0.statusRaw == completed }))
        } else {
            for start in stride(from: 0, to: changed.count, by: 500) {
                let batch = Array(changed[start..<min(start + 500, changed.count)])
                try read(FetchDescriptor<Game>(predicate: #Predicate { batch.contains($0.id) }))
            }
        }
        return delta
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
