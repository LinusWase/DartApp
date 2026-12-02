//
//  DartsApp.swift
//  Darts
//
//  Created by Linus Wase (Elisa Polystar) on 2026-12-01.
//

import SwiftData
import SwiftUI

@main
struct DartsApp: App {
    private let container: Result<ModelContainer, any Error>

    init() {
        let inMemory = ProcessInfo.processInfo.arguments.contains("-uiTestingInMemoryStore")
        container = Result { try ModelContainer.makeDarts(inMemory: inMemory) }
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
