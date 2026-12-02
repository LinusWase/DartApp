#if DEBUG
import DartsCore
import Foundation
import SwiftData

/// Fills a store with generated sample games. Only for UI tests and previews in debug builds:
/// the app uses it only with the in-memory UI test store (`-uiTestingSampleData`).
enum SampleDataLoader {
    static let names = [("Anna", "green", nil), ("Erik", "orange", "🦊"), ("Sara", "blue", nil),
                        ("Johan", "purple", "🎯"), ("Maja", "pink", nil)] as [(String, String, String?)]

    static func fill(_ context: ModelContext, days: Int = 20, gamesPerDay: Int = 6) throws {
        let players = names.map { Player(name: $0.0, colorName: $0.1, emoji: $0.2) }
        players.forEach(context.insert)
        let start = Calendar.current.date(byAdding: .day, value: -days - days / 2, to: .now) ?? .now
        let games = SampleGames.generate(days: days, gamesPerDay: gamesPerDay, playerCount: players.count, start: start)
        for sample in games {
            let ids = sample.playerIndices.map { players[$0].id }
            let game = Game(modeRaw: sample.modeID, configData: sample.configData, playerIDs: ids,
                            statusRaw: GameStatus.inProgress.rawValue, createdAt: sample.date)
            context.insert(game)
            if let type = GameModes.type(for: sample.modeID) {
                insertDarts(type, sample: sample, game: game, ids: ids, context: context)
            }
        }
        try context.save()
    }

    private static func insertDarts<G: DartGame>(_: G.Type, sample: SampleGame, game: Game, ids: [UUID],
                                                 context: ModelContext) {
        guard let config = try? JSONDecoder().decode(G.Config.self, from: sample.configData) else { return }
        var state = G(config: config, playerCount: ids.count)
        var time = sample.date
        for (index, segment) in sample.darts.enumerated() {
            guard let outcome = state.play(segment) else { return }
            time = time.addingTimeInterval(4)
            let p = outcome.position
            let dart = DartThrow(playerID: ids[p.playerIndex], sequence: index, setIndex: p.setIndex,
                                 legIndex: p.legIndex, visitIndex: p.visitIndex, dartInVisit: p.dartInVisit,
                                 segmentCode: segment.code, timestamp: time)
            context.insert(dart)
            dart.game = game
            if outcome.event == .gameWon { game.completedAt = time }
        }
        game.status = state.isFinished ? .completed : .inProgress
        game.updatedAt = time
        game.winnerIDs = state.winnerIndices.map { ids[$0] }
    }
}
#endif
