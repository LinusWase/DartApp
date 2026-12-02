import DartsCore
import Foundation
import SwiftData
import Testing
@testable import Darts

@MainActor
@Suite struct SampleDataLoaderTests {
    @Test func fillsPlayersAndCompletedGames() throws {
        let container = try ModelContainer.makeDarts(inMemory: true)
        try SampleDataLoader.fill(container.mainContext, days: 3, gamesPerDay: 4)
        let context = ModelContext(container)
        #expect(try context.fetchCount(FetchDescriptor<Player>()) == SampleDataLoader.names.count)
        let games = try context.fetch(FetchDescriptor<Game>())
        #expect(games.count >= 10)
        #expect(games.allSatisfy { $0.status == .completed && $0.completedAt != nil && !$0.winnerIDs.isEmpty })
        // The stored games pass the backup validation (positions and winners agree with the engines).
        _ = try BackupService.read(try BackupService.makeBackup(context: context).encoded())
    }
}
