import DartsCore
import Foundation
import SwiftData

/// Sample data for SwiftUI previews.
enum PreviewData {
    static let names = [("Anna Berg", "green", nil), ("Erik", "orange", "🦊"), ("Sara Lind", "blue", nil),
                        ("Johan", "purple", "🎯")] as [(String, String, String?)]

    /// An in-memory container with 4 players and one X01 game in progress.
    static let container: ModelContainer = {
        let container = try! ModelContainer.makeDarts(inMemory: true)
        let context = container.mainContext
        let players = names.map { Player(name: $0.0, colorName: $0.1, emoji: $0.2) }
        players.forEach(context.insert)
        let game = try! Game(x01: X01Config(startScore: 501, format: MatchFormat(legs: .firstTo(3))),
                             playerIDs: players.prefix(3).map(\.id))
        context.insert(game)
        try! context.save()
        let model = try! GameSession<X01State>(game: game, context: context)
        let darts: [Segment] = [.triple(20), .single(20), .single(5), .triple(19), .triple(19), .single(19),
                                .single(20), .single(1), .double(20), .triple(20), .triple(20)]
        for dart in darts { model.throwDart(dart) }
        // A completed game for the statistics previews.
        let finished = try! GameSession<X01State>.start(config: X01Config(startScore: 101),
                                                        playerIDs: players.prefix(2).map(\.id), context: context)
        for dart: Segment in [.single(20), .triple(19), .single(1), .triple(20), .triple(20), .miss,
                              .triple(20), .single(1), .double(10), .double(20)] { finished.throwDart(dart) }
        return container
    }()

    static func snapshots(_ count: Int) -> [PlayerSnapshot] {
        names.prefix(count).map { PlayerSnapshot(id: UUID(), name: $0.0, colorName: $0.1, emoji: $0.2) }
    }

    /// The view model of the sample game.
    @MainActor static func x01Game() -> GameSession<X01State> {
        let context = container.mainContext
        let game = try! context.fetch(FetchDescriptor<Game>()).first!
        return try! GameSession<X01State>(game: game, context: context)
    }
}
