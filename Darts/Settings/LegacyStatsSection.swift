import DartsCore
import Observation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// The state of an old-app stats import (SPEC §7.4).
@Observable
final class LegacyImportController {
    struct Pending: Identifiable {
        let id = UUID()
        let file: LegacyStatsFile
        let warnings: [LegacyStatsFile.Warning]
        var targets: [LegacyStatsService.Target]
    }

    var showImporter = false
    var pending: Pending?
    var message: BackupController.Message?

    /// Reads and validates the picked file off the main thread, then shows the preview.
    func handlePicked(_ result: Result<URL, any Error>, players: [Player]) {
        let url: URL
        do {
            url = try result.get()
        } catch {
            message = .init(title: "Import Failed", text: error.localizedDescription + " Nothing changed.")
            return
        }
        let known = players.map { (id: $0.id, name: $0.name) }
        Task {
            do {
                let (file, warnings) = try await Task.detached(priority: .userInitiated) {
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    return try LegacyStatsService.read(try Data(contentsOf: url))
                }.value
                pending = Pending(file: file, warnings: warnings,
                                  targets: LegacyStatsService.suggestedTargets(for: file, players: known))
            } catch {
                message = .init(title: "Import Failed", text: error.localizedDescription + " Nothing changed.")
            }
        }
    }
}

/// Settings → Old App Stats: import, and the list of imported stats for removal.
struct LegacyStatsSection: View {
    @Bindable var controller: LegacyImportController
    @Query private var records: [LegacyPlayerStats]

    var body: some View {
        Section {
            Button("Import Old App Stats", systemImage: "square.and.arrow.down.on.square") {
                controller.showImporter = true
            }
            if !records.isEmpty {
                NavigationLink {
                    LegacyStatsListView()
                } label: {
                    LabeledContent("Remove Old App Stats", value: records.count == 1 ? "1 player" : "\(records.count) players")
                }
            }
        } header: {
            Text("Old App Stats")
        } footer: {
            Text("Import the X01 statistics of the old app from a JSON file (see docs/LEGACY_STATS_FORMAT.md). They count in \"All Modes\" and \"X01 (all)\" with \"All Time\".")
        }
    }
}

/// The file picker, the preview sheet and the result alert of the old-app stats import.
private struct LegacyImportPresenters: ViewModifier {
    @Bindable var controller: LegacyImportController
    @Environment(\.modelContext) private var context
    @Environment(StatsStore.self) private var stats
    @Query(sort: \Player.createdAt) private var players: [Player]

    func body(content: Content) -> some View {
        content
            .fileImporter(isPresented: $controller.showImporter, allowedContentTypes: [.json]) { result in
                controller.handlePicked(result, players: players)
            }
            .sheet(item: $controller.pending) { pending in
                LegacyImportPreview(pending: pending, players: players) { targets in
                    do {
                        try LegacyStatsService.importFile(pending.file, targets: targets, context: context)
                        controller.pending = nil
                        controller.message = .init(title: "Import Complete",
                                                   text: "Imported old app stats for \(targets.count) players.")
                        Task { await stats.refreshIfNeeded(container: context.container) }
                    } catch {
                        controller.message = .init(title: "Import Failed",
                                                   text: error.localizedDescription + " Nothing changed.")
                    }
                }
            }
            .alert(item: $controller.message) { message in
                Alert(title: Text(message.title), message: Text(message.text))
            }
    }
}

extension View {
    func legacyImportPresenters(_ controller: LegacyImportController) -> some View {
        modifier(LegacyImportPresenters(controller: controller))
    }
}

/// The preview of an old-app stats file: each entry, its key numbers and the player it goes to.
private struct LegacyImportPreview: View {
    let pending: LegacyImportController.Pending
    let players: [Player]
    let onImport: ([LegacyStatsService.Target]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var targets: [LegacyStatsService.Target] = []

    private var duplicateTarget: Bool {
        let ids = targets.compactMap { if case .existing(let id) = $0 { id } else { nil } }
        return Set(ids).count != ids.count
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Source", value: pending.file.source)
                    LabeledContent("Captured", value: pending.file.capturedAt)
                } footer: {
                    Text("A new import replaces the old app stats of a player. Segment counts are estimates.")
                }
                ForEach(Array(pending.file.players.enumerated()), id: \.offset) { index, entry in
                    Section(entry.name) {
                        Picker("Player", selection: binding(index)) {
                            Text("Create new player \"\(entry.name)\"").tag(LegacyStatsService.Target.newPlayer)
                            ForEach(players) { player in
                                Text(player.name).tag(LegacyStatsService.Target.existing(player.id))
                            }
                        }
                        let s = entry.stats
                        LabeledContent("Matches", value: "\(s.matches.won) won of \(s.matches.played)")
                        LabeledContent("Legs", value: "\(s.legs.won) won of \(s.legs.played)")
                        LabeledContent("3-dart average", value: s.averages.threeDart.formatted(.number.precision(.fractionLength(2))))
                        LabeledContent("Darts", value: s.darts.total.formatted())
                        ForEach(pending.warnings.filter {
                            $0.playerName == entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
                        }, id: \.self) { warning in
                            Label(warning.message, systemImage: "exclamationmark.triangle")
                                .font(.footnote).foregroundStyle(.orange)
                        }
                    }
                }
                if duplicateTarget {
                    Section {
                        Label("Two entries go to the same player. Choose different players.", systemImage: "xmark.octagon")
                            .foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Import Old App Stats")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Import") { onImport(targets) }
                        .disabled(duplicateTarget || targets.count != pending.file.players.count)
                }
            }
            .onAppear { if targets.isEmpty { targets = pending.targets } }
        }
    }

    private func binding(_ index: Int) -> Binding<LegacyStatsService.Target> {
        Binding {
            index < targets.count ? targets[index] : .newPlayer
        } set: { value in
            if index < targets.count { targets[index] = value }
        }
    }
}

/// The imported old-app stats, with removal for one player or all.
struct LegacyStatsListView: View {
    @Environment(\.modelContext) private var context
    @Environment(StatsStore.self) private var stats
    @Query(sort: \LegacyPlayerStats.importedAt) private var records: [LegacyPlayerStats]
    @Query private var players: [Player]

    @State private var recordToRemove: LegacyPlayerStats?
    @State private var confirmRemoveAll = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            Section {
                ForEach(records) { record in
                    let player = players.first { $0.id == record.playerID }
                    HStack(spacing: 12) {
                        if let player { PlayerAvatarView(player: PlayerSnapshot(player), size: 30) }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(player?.name ?? record.legacyName).font(.headline)
                            Text("\(record.matchesPlayed) matches · avg "
                                 + record.threeDartAverage.formatted(.number.precision(.fractionLength(2)))
                                 + " · captured \(record.capturedAt)")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        Button("Remove") { recordToRemove = record }.tint(.red)
                    }
                    .confirmationDialog("Remove the old app stats of \(player?.name ?? record.legacyName)?",
                                        isPresented: Binding { recordToRemove?.id == record.id } set: { if !$0 { recordToRemove = nil } },
                                        titleVisibility: .visible) {
                        Button("Remove", role: .destructive) { remove(record.playerID) }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("The player and the games of this app stay.")
                    }
                }
            } footer: {
                Text("Swipe to remove the stats of one player.")
            }
            Section {
                Button("Remove All Old App Stats", role: .destructive) { confirmRemoveAll = true }
                    .confirmationDialog("Remove all old app stats?", isPresented: $confirmRemoveAll,
                                        titleVisibility: .visible) {
                        Button("Remove All", role: .destructive) { remove(nil) }
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("All imported old app stats will be deleted. The players and the games of this app stay.")
                    }
            }
        }
        .navigationTitle("Old App Stats")
        .navigationBarTitleDisplayMode(.inline)
        .alert("Error", isPresented: Binding(presenting: $errorMessage)) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func remove(_ playerID: UUID?) {
        recordToRemove = nil
        do {
            try LegacyStatsService.remove(playerID: playerID, context: context)
            Task { await stats.refreshIfNeeded(container: context.container) }
        } catch {
            errorMessage = "Not removed: \(error.localizedDescription)"
        }
    }
}
