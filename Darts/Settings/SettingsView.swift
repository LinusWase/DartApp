import SwiftData
import SwiftUI

/// The keys of the values in `UserDefaults`. Do not change the key strings.
enum SettingsKeys {
    static let hapticsEnabled = "settings.hapticsEnabled"
    /// The remembered filter of the statistics (game type, period, old-app switch).
    static let statsFilter = "stats.filter"
    /// The period of the player profile (a `ProfilePeriod` raw value).
    static let profilePeriod = "profile.period"

    /// The key of a remembered setup value, for example "setup.x01.lastConfig".
    static func setup(_ modeID: String, _ name: String) -> String { "setup.\(modeID).\(name)" }
}

/// The Settings tab.
struct SettingsView: View {
    @AppStorage(SettingsKeys.hapticsEnabled) private var hapticsEnabled = true

    @State private var backup = BackupController()
    @State private var legacyImport = LegacyImportController()

    var body: some View {
        NavigationStack {
            Form {
                Section("Feedback") {
                    Toggle("Haptics", isOn: $hapticsEnabled)
                }
                BackupSection(controller: backup)
                LegacyStatsSection(controller: legacyImport)
                Section("About") {
                    LabeledContent("Version", value: BackupService.appVersion)
                    Text("All data stays on this iPhone. Reinstall the app from Xcode at least every 7 days.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("Settings")
            .backupPresenters(backup)
            .legacyImportPresenters(legacyImport)
        }
    }
}

#Preview {
    SettingsView()
        .modelContainer(PreviewData.container)
        .environment(StatsStore())
}
