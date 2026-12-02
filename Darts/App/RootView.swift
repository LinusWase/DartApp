import SwiftData
import SwiftUI

/// The tab bar of the app.
struct RootView: View {
    var body: some View {
        TabView {
            Tab("Play", systemImage: "target") { PlayView() }
            Tab("Players", systemImage: "person.2") { PlayersView() }
            Tab("Stats", systemImage: "chart.bar") {
                ComingSoonView(title: "Stats", systemImage: "chart.bar", phase: "statistics")
            }
            Tab("History", systemImage: "clock") { HistoryView() }
            Tab("Settings", systemImage: "gearshape") { SettingsView() }
        }
    }
}

/// A placeholder for a tab of a later phase.
private struct ComingSoonView: View {
    let title: String
    let systemImage: String
    let phase: String

    var body: some View {
        NavigationStack {
            ContentUnavailableView(title, systemImage: systemImage,
                                   description: Text("A later version will add \(phase)."))
                .navigationTitle(title)
        }
    }
}

/// Shows when the data store cannot open. The app does not delete or replace the store.
struct StoreErrorView: View {
    let message: String

    var body: some View {
        ContentUnavailableView {
            Label("Cannot Open Data", systemImage: "exclamationmark.triangle")
        } description: {
            Text("The app did not change your data. Restart the app. If the problem stays, do not delete the app, because that deletes the data.\n\n\(message)")
        }
    }
}

#Preview {
    RootView()
        .modelContainer(PreviewData.container)
}
