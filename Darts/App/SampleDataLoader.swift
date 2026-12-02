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
        // Anna and Sara aim at the scoring numbers of their personas (T20 and T19).
        let targets: [String?] = ["T20", nil, "T19", nil, nil]
        let players = zip(names, targets).map {
            Player(name: $0.0.0, colorName: $0.0.1, emoji: $0.0.2, usualScoringTargetCode: $0.1)
        }
        players.forEach(context.insert)
        let start = Calendar.current.date(byAdding: .day, value: -days - days / 2, to: .now) ?? .now
        // Anna, Erik, Sara and Johan get the tendencies of `SamplePlayerProfile.personas` (same order).
        let games = SampleGames.generate(days: days, gamesPerDay: gamesPerDay, playerCount: players.count, start: start,
                                         profiles: SamplePlayerProfile.personas)
        // Made-up old-app stats for two players, so that the legacy parts of the screens show.
        let counts: [String: Int] = ["miss": 120, "S20": 420, "S1": 150, "S5": 140, "T20": 60, "D20": 12, "D16": 8, "S25": 30, "D25": 5]
        for (index, average) in [(0, 38.5), (1, 34.2)] {
            context.insert(LegacyPlayerStats(
                playerID: players[index].id, legacyName: players[index].name, source: "Sample", capturedAt: "2026-11-01",
                stats: LegacyStats(matches: .init(played: 40, won: 18 - index * 6), legs: .init(played: 120, won: 55 - index * 15),
                                   darts: .init(total: 945, averagePerMatch: 23.6, doublePercent: 2.6, triplePercent: 6.3),
                                   averages: .init(threeDart: average, first9: average + 3),
                                   visits: .init(highest: 140, range60to99: 80, range100to139: 9, range140to179: 1, count180: 0),
                                   checkout: .init(highest: 100, bestLegDarts: 15, percent: 12.5),
                                   segments: .init(isEstimated: true, counts: counts))))
        }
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
