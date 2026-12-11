import SwiftData
import SwiftUI

@main
struct DartsApp: App {
    private let container: Result<ModelContainer, any Error>

    init() {
        let arguments = ProcessInfo.processInfo.arguments
        let inMemory = arguments.contains("-uiTestingInMemoryStore")
        container = Result { try ModelContainer.makeDarts(inMemory: inMemory) }
        #if DEBUG
        // UI tests start with the default stats filter, so that a filter from an earlier run does not change them.
        if inMemory { UserDefaults.standard.removeObject(forKey: SettingsKeys.statsFilter) }
        // UI tests wait until each animation stops. Without UIKit animations (push, sheet, alert), the UI tests run faster.
        if inMemory { UIView.setAnimationsEnabled(false) }
        // Sample games for UI tests, only in the in-memory store.
        if inMemory, arguments.contains("-uiTestingSampleData"), case .success(let container) = container {
            try? SampleDataLoader.fill(container.mainContext)
            if let index = arguments.firstIndex(of: "-uiTestingScoreboardGame"), arguments.indices.contains(index + 1),
               let count = Int(arguments[index + 1]) {
                try? SampleDataLoader.addScoreboardGame(container.mainContext, playerCount: count)
            }
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            switch container {
            case .success(let container):
                RootView().modelContainer(container)
            case .failure(let error):
                StoreErrorView(message: error.localizedDescription)
            }
        }
    }
}
