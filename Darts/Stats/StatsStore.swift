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
    /// The imported old-app stats by player (SPEC §7.4).
    private(set) var legacy: [UUID: LegacyStats] = [:]
    private(set) var isLoading = false
    /// False until the first load ends. Before it, the screens show placeholders, not "No Games".
    private(set) var hasLoaded = false
    /// Increases after each load that changed the analyses, so that views recompute their reports.
    private(set) var version = 0
    private(set) var errorMessage: String?
    /// The loaded games: ID -> the `updatedAt` at load time.
    private var loaded: [UUID: Date] = [:]
    private var byID: [UUID: GameAnalysis] = [:]
    /// Increases with each `invalidate()`. A load that started before is thrown away.
    private var generation = 0
    /// True if a refresh was asked for during a load: one more load runs at the end.
    private var refreshAgain = false

    private nonisolated static let completedRaw = GameStatus.completed.rawValue

    /// Forgets the versions of all loaded games, so that the next refresh reads all of them again
    /// (for example after a Replace All import). Games that are gone drop out at that refresh.
    func invalidate() {
        loaded = [:]
        generation += 1
    }

    /// Loads the games that changed since the last load. A refresh during a load runs after it.
    func refreshIfNeeded(container: ModelContainer) async {
        guard !isLoading else {
            refreshAgain = true
            return
        }
        isLoading = true
        defer {
            isLoading = false
            hasLoaded = true
        }
        repeat {
            refreshAgain = false
            await loadOnce(container: container)
        } while refreshAgain
    }

    private func loadOnce(container: ModelContainer) async {
        let known = loaded
        // All games that the store shows, also the ones without a known version after `invalidate()`.
        let shown = Set(byID.keys)
        let startGeneration = generation
        do {
            let delta = try await Task.detached(priority: .userInitiated) {
                try Self.loadChanges(container: container, known: known, shown: shown)
            }.value
            guard startGeneration == generation else {
                refreshAgain = true // invalidated during the load: load again
                return
            }
            let legacyChanged = delta.legacy != legacy
            legacy = delta.legacy
            guard !delta.isEmpty || legacyChanged else { return }
            for id in delta.removed {
                loaded[id] = nil
                byID[id] = nil
            }
            for (id, updatedAt) in delta.versions {
                loaded[id] = updatedAt
                // A changed game that cannot be analysed any more must not keep its old numbers.
                byID[id] = nil
            }
            for analysis in delta.analyses { byID[analysis.gameID] = analysis }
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
        var legacy: [UUID: LegacyStats] = [:]
        /// True if no game changed (the legacy stats are compared on their own).
        var isEmpty: Bool { versions.isEmpty && removed.isEmpty }
    }

    /// Compares the completed games with `known` and analyses the new and changed ones. Games in `known`
    /// or `shown` that are no longer completed are removed. Runs off the main thread.
    nonisolated static func loadChanges(container: ModelContainer, known: [UUID: Date],
                                        shown: Set<UUID> = []) throws -> Delta {
        let context = ModelContext(container)
        let completed = completedRaw
        var versionsDescriptor = FetchDescriptor<Game>(predicate: #Predicate { $0.statusRaw == completed })
        versionsDescriptor.propertiesToFetch = [\.id, \.updatedAt]
        let current = try context.fetch(versionsDescriptor)
        var delta = Delta()
        delta.legacy = try LegacyStatsService.statsByPlayer(context: context)
        let currentIDs = Set(current.map(\.id))
        delta.removed = Set(known.keys).union(shown).filter { !currentIDs.contains($0) }
        let changed = current.filter { known[$0.id] != $0.updatedAt }.map(\.id)
        guard !changed.isEmpty else { return delta }

        // Read the changed games with their darts prefetched: all at once for the first load, else in batches.
        func read(_ descriptor: FetchDescriptor<Game>) throws {
            var descriptor = descriptor
            descriptor.relationshipKeyPathsForPrefetching = [\Game.darts]
            for game in try context.fetch(descriptor) {
                delta.versions[game.id] = game.updatedAt
                // Read each dart's values one time, then sort plain values (property reads are slow).
                // Only X01 and checkout trainer darts have stored suggestions, so other modes do not read that property.
                let modeID = game.modeRaw
                let hasSuggestions = modeID == X01State.modeID || modeID == CheckoutTrainerState.modeID
                // Only Double or Nothing darts have banks.
                let hasBanks = modeID == DoubleOrNothingState.modeID
                let darts = game.darts.map { ($0.sequence, $0.segmentCode, hasSuggestions ? $0.suggestedTargetCode : nil,
                                              hasBanks && $0.bankedAfter) }
                    .sorted { $0.0 < $1.0 }
                let segments = darts.compactMap { Segment(code: $0.1) }
                guard segments.count == darts.count else { continue }
                let input = StatsGameInput(id: game.id, modeID: modeID, configData: game.configData,
                                           playerIDs: game.playerIDs, date: game.completedAt ?? game.updatedAt,
                                           darts: segments,
                                           storedSuggestions: darts.map { $0.2.flatMap(Segment.init(code:)) },
                                           banks: Set(darts.indices.filter { darts[$0].3 }))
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

extension StatsGameInput {
    /// The input of a stored game. `storedSuggestions` has one entry for each dart; without any suggestion
    /// the input has none (old games and other modes). `banks` are the darts with a bank after them (Double or Nothing).
    nonisolated init(id: UUID, modeID: String, configData: Data, playerIDs: [UUID], date: Date, darts: [Segment],
                     storedSuggestions: [Segment?], banks: Set<Int> = []) {
        self.init(id: id, modeID: modeID, configData: configData, playerIDs: playerIDs, date: date, darts: darts,
                  suggestedTargets: storedSuggestions.contains { $0 != nil } ? storedSuggestions : nil, banks: banks)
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
        /// The toggle "Include old app stats".
        var includeLegacy = true
        /// The period before the filter period, for the change of the key numbers. `nil` for all time.
        var previous: StatsFilter?
    }

    func update(analyses: [GameAnalysis], legacy: [UUID: LegacyStats] = [:], key: Key) {
        guard key != self.key else { return }
        self.key = key
        task?.cancel()
        task = Task {
            let result = await Task.detached(priority: .userInitiated) {
                StatsReport.calculate(analyses, filter: key.filter, granularity: key.granularity,
                                      legacy: key.includeLegacy ? legacy : [:], previous: key.previous)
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
