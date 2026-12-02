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
        let url: URL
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
    /// A message that shows after the import sheet has closed.
    private var messageAfterSheet: Message?

    func export(context: ModelContext) {
        do {
            exportItem = ExportItem(url: try BackupService.exportFile(context: context))
        } catch {
            message = Message(title: "Export Failed", text: error.localizedDescription)
        }
    }

    func handlePicked(_ result: Result<URL, any Error>, context: ModelContext) {
        do {
            let url = try result.get()
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let file = try BackupService.read(data)
            let preview = try BackupService.preview(file, mode: .merge, context: context)
            pending = PendingImport(file: file, mergePreview: preview)
        } catch {
            message = Message(title: "Import Failed", text: error.localizedDescription + " Nothing changed.")
        }
    }

    /// Imports the pending file, then closes the sheet. The result shows when the sheet has closed.
    func runImport(mode: BackupService.ImportMode, context: ModelContext) {
        guard let file = pending?.file else { return }
        do {
            let result = try BackupService.importBackup(file, mode: mode, context: context)
            messageAfterSheet = Message(title: "Import Complete",
                                        text: "Added \(result.playersAdded) players and \(result.gamesAdded) games.")
        } catch {
            messageAfterSheet = Message(title: "Import Failed", text: error.localizedDescription + " Nothing changed.")
        }
        pending = nil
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
            Button("Export Backup", systemImage: "square.and.arrow.up") { controller.export(context: context) }
            Button("Import Backup", systemImage: "square.and.arrow.down") { controller.showImporter = true }
        } header: {
            Text("Backup")
        } footer: {
            Text("The backup is one JSON file with all players, games and darts. Keep it in Files or iCloud Drive.")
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
            .sheet(item: $controller.exportItem) { item in
                ActivityView(items: [item.url]).ignoresSafeArea()
            }
            .fileImporter(isPresented: $controller.showImporter, allowedContentTypes: [.json]) { result in
                controller.handlePicked(result, context: context)
            }
            .sheet(item: $controller.pending, onDismiss: controller.importSheetDismissed) { pending in
                ImportChoiceView(file: pending.file, mergePreview: pending.mergePreview) { mode in
                    controller.runImport(mode: mode, context: context)
                    // A Replace All import can keep the same counts: load the statistics again.
                    stats.invalidate()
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
                }
                Section {
                    Button("Merge") { onChoose(.merge) }
                } footer: {
                    Text("Adds \(mergePreview.playersAdded) players and \(mergePreview.gamesAdded) games that are not on this iPhone. Keeps all data on this iPhone.")
                }
                Section {
                    Button("Replace All…", role: .destructive) {
                        confirmationText = ""
                        showReplaceConfirmation = true
                    }
                } footer: {
                    Text("Deletes all data on this iPhone, then adds the content of the backup.")
                }
            }
            .navigationTitle("Import Backup")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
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
                Text("All players, games and darts on this iPhone will be deleted and replaced by the backup. You cannot undo this. Type REPLACE to confirm.")
            }
            .alert("Not Replaced", isPresented: $showWrongText) {
                Button("OK") {}
            } message: {
                Text("Type REPLACE to confirm. Nothing changed.")
            }
        }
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
