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
        // Sample games for UI tests, only in the in-memory store.
        if inMemory, arguments.contains("-uiTestingSampleData"), case .success(let container) = container {
            try? SampleDataLoader.fill(container.mainContext)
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
