import DartsCore
import Observation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// The state and actions of the backup export and import.
@Observable
final class BackupController {
    struct ExportItem: Identifiable {
        let id = UUID()
        let urls: [URL]
    }

    struct PendingImport: Identifiable {
        let id = UUID()
        let file: BackupFile
        let mergePreview: BackupService.ImportResult
    }

    struct Message: Identifiable {
        let id = UUID()
        let title: String
        let text: String
    }

    var exportItem: ExportItem?
    var showImporter = false
    var pending: PendingImport?
    var message: Message?
    /// The text of the progress overlay while an export or import runs, else `nil`.
    private(set) var workingText: String?
    /// A message that shows after the import sheet has closed.
    private var messageAfterSheet: Message?

    /// Exports in a background context, then opens the share sheet.
    func export(container: ModelContainer) {
        guard workingText == nil else { return }
        workingText = "Exporting…"
        Task {
            defer { workingText = nil }
            do {
                let url = try await Task.detached(priority: .userInitiated) {
                    try BackupService.exportFile(context: ModelContext(container))
                }.value
                exportItem = ExportItem(urls: [url])
            } catch {
                message = Message(title: "Export Failed", text: error.localizedDescription)
            }
        }
    }

    /// The CSV folder of the last export, deleted when the share sheet closes.
    private var csvURLs: [URL] = []

    func exportDismissed() {
        BackupService.removeExport(csvURLs)
        csvURLs = []
    }

    /// Writes the CSV tables in a background context, then opens the share sheet with the 4 files.
    func exportCSV(container: ModelContainer) {
        guard workingText == nil else { return }
        workingText = "Exporting…"
        Task {
            defer { workingText = nil }
            do {
                let urls = try await Task.detached(priority: .userInitiated) {
                    try BackupService.exportCSV(context: ModelContext(container))
                }.value
                csvURLs = urls
                exportItem = ExportItem(urls: urls)
            } catch {
                message = Message(title: "Export Failed", text: error.localizedDescription)
            }
        }
    }

    /// Reads and validates the picked file in the background, then shows the import choices.
    func handlePicked(_ result: Result<URL, any Error>, container: ModelContainer) {
        let url: URL
        do {
            url = try result.get()
        } catch {
            message = Message(title: "Import Failed", text: error.localizedDescription + " Nothing changed.")
            return
        }
        workingText = "Checking the backup…"
        Task {
            defer { workingText = nil }
            do {
                pending = try await Task.detached(priority: .userInitiated) {
                    // Read the file (it can be large) and validate it off the main thread.
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let data = try Data(contentsOf: url)
                    let file = try BackupService.read(data)
                    let preview = try BackupService.preview(file, mode: .merge, context: ModelContext(container))
                    return PendingImport(file: file, mergePreview: preview)
                }.value
            } catch {
                message = Message(title: "Import Failed", text: error.localizedDescription + " Nothing changed.")
            }
        }
    }

    /// Imports the pending file in a background context. The sheet stays open with a progress overlay,
    /// then closes. The result shows when the sheet has closed.
    func runImport(mode: BackupService.ImportMode, container: ModelContainer, completion: @escaping () -> Void) {
        guard let file = pending?.file, workingText == nil else { return }
        workingText = "Importing…"
        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try BackupService.importBackup(file, mode: mode, context: ModelContext(container))
                }.value
                messageAfterSheet = Message(title: "Import Complete",
                                            text: "Added \(result.playersAdded) players and \(result.gamesAdded) games"
                                                + (result.tournamentsAdded > 0 ? " and \(result.tournamentsAdded) tournaments." : "."))
            } catch {
                messageAfterSheet = Message(title: "Import Failed", text: error.localizedDescription + " Nothing changed.")
            }
            workingText = nil
            completion()
            if pending == nil {
                // The sheet is already closed: show the result now.
                message = messageAfterSheet
                messageAfterSheet = nil
            }
            pending = nil
        }
    }

    func importSheetDismissed() {
        message = messageAfterSheet
        messageAfterSheet = nil
    }
}

/// Settings → Backup: the export and import buttons.
struct BackupSection: View {
    let controller: BackupController
    @Environment(\.modelContext) private var context

    var body: some View {
        Section {
            Button("Export Backup", systemImage: "square.and.arrow.up") { controller.export(container: context.container) }
            Button("Import Backup", systemImage: "square.and.arrow.down") { controller.showImporter = true }
            Button("Export CSV Tables", systemImage: "tablecells") { controller.exportCSV(container: context.container) }
        } header: {
            Text("Backup")
        } footer: {
            Text("The backup is one JSON file with all players, games and darts. Keep it in Files or iCloud Drive. "
                 + "The CSV tables (games, legs, visits, darts) are for a spreadsheet. The app cannot import them. "
                 + "The backup and the CSV tables contain player names: share them with care.")
        }
    }
}

/// The share sheet, file picker, import sheet and alerts of the backup.
/// Attach it to a container outside the list rows, for example the `Form`.
private struct BackupPresenters: ViewModifier {
    @Bindable var controller: BackupController
    @Environment(\.modelContext) private var context
    @Environment(StatsStore.self) private var stats

    func body(content: Content) -> some View {
        content
            .sheet(item: $controller.exportItem, onDismiss: controller.exportDismissed) { item in
                ActivityView(items: item.urls).ignoresSafeArea()
            }
            .fileImporter(isPresented: $controller.showImporter, allowedContentTypes: [.json]) { result in
                controller.handlePicked(result, container: context.container)
            }
            .sheet(item: $controller.pending, onDismiss: controller.importSheetDismissed) { pending in
                ImportChoiceView(file: pending.file, mergePreview: pending.mergePreview,
                                 isWorking: controller.workingText != nil) { mode in
                    controller.runImport(mode: mode, container: context.container) {
                        // The import changed the store from another context: load the statistics again.
                        stats.invalidate()
                    }
                }
            }
            .overlay {
                if let text = controller.workingText, controller.pending == nil {
                    WorkingOverlay(text: text)
                }
            }
            .alert(item: $controller.message) { message in
                Alert(title: Text(message.title), message: Text(message.text))
            }
    }
}

extension View {
    func backupPresenters(_ controller: BackupController) -> some View {
        modifier(BackupPresenters(controller: controller))
    }
}

/// Shows the content of a valid backup and lets the user choose Merge or Replace All.
private struct ImportChoiceView: View {
    let file: BackupFile
    let mergePreview: BackupService.ImportResult
    var isWorking = false
    let onChoose: (BackupService.ImportMode) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var showReplaceConfirmation = false
    @State private var confirmationText = ""
    @State private var showWrongText = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Backup") {
                    LabeledContent("Exported", value: file.exportedAt.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("Players", value: "\(file.players.count)")
                    LabeledContent("Games", value: "\(file.games.count)")
                    LabeledContent("Darts", value: "\(file.games.reduce(0) { $0 + $1.darts.count })")
                    if let legacy = file.legacyStats, !legacy.isEmpty {
                        LabeledContent("Old app stats", value: legacy.count == 1 ? "1 player" : "\(legacy.count) players")
                    }
                }
                Section {
                    Button("Merge") { onChoose(.merge) }
                } footer: {
                    Text("Adds \(mergePreview.playersAdded) players and \(mergePreview.gamesAdded) games that are not on this iPhone"
                         + (mergePreview.legacyAdded > 0 ? ", and old app stats for \(mergePreview.legacyAdded) players" : "")
                         + (mergePreview.tournamentsAdded > 0 ? ", and \(mergePreview.tournamentsAdded) tournaments" : "")
                         + ". Keeps all data on this iPhone.")
                }
                Section {
                    Button("Replace All…", role: .destructive) {
                        confirmationText = ""
                        showReplaceConfirmation = true
                    }
                } footer: {
                    Text("Deletes all data on this iPhone, then adds the content of the backup"
                         + ((file.legacyStats?.isEmpty ?? true) ? "." : ", also old app stats for \(file.legacyStats!.count) players."))
                }
            }
            .disabled(isWorking)
            .overlay { if isWorking { WorkingOverlay(text: "Importing…") } }
            .interactiveDismissDisabled(isWorking)
            .navigationTitle("Import Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // An import that runs cannot be stopped, so Cancel is off while it runs.
                    Button("Cancel", role: .cancel) { dismiss() }
                        .disabled(isWorking)
                }
            }
            .alert("Replace All Data?", isPresented: $showReplaceConfirmation) {
                TextField("Type REPLACE", text: $confirmationText)
                    .textInputAutocapitalization(.characters)
                Button("Replace All", role: .destructive) {
                    if confirmationText == "REPLACE" {
                        onChoose(.replaceAll)
                    } else {
                        showWrongText = true
                    }
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(file.legacyStats == nil
                     ? "All players, games and darts on this iPhone will be deleted and replaced by the backup. The old app stats stay (this backup has none). You cannot undo this. Type REPLACE to confirm."
                     : "All players, games, darts and old app stats on this iPhone will be deleted and replaced by the backup. You cannot undo this. Type REPLACE to confirm.")
            }
            .alert("Not Replaced", isPresented: $showWrongText) {
                Button("OK") {}
            } message: {
                Text("Type REPLACE to confirm. Nothing changed.")
            }
        }
    }
}

/// A progress overlay for a long backup operation.
private struct WorkingOverlay: View {
    let text: String

    var body: some View {
        ZStack {
            Color.black.opacity(0.15).ignoresSafeArea()
            VStack(spacing: 12) {
                ProgressView().controlSize(.large)
                Text(text).font(.headline)
                Text("This can take some seconds with many games.").font(.footnote).foregroundStyle(.secondary)
            }
            .padding(24)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .accessibilityElement(children: .combine)
    }
}

/// The system share sheet.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
