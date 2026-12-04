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

    /// An X01 501 game in progress for the scoreboard screenshots (`-uiTestingScoreboardGame <players>`).
    /// Anna throws 9-dart legs (far above her average), Erik scores low (far below), Sara and Johan score in between.
    /// Each player throws more than 90 darts. In the last leg Erik throws D16 T5 1 and Anna busts; then the game stops.
    static func addScoreboardGame(_ context: ModelContext, playerCount: Int) throws {
        let all = try context.fetch(FetchDescriptor<Player>())
        let players = names.prefix(playerCount).compactMap { name in all.first { $0.name == name.0 } }
        guard players.count == playerCount, playerCount >= 2 else { return }
        let config = X01Config(startScore: 501, format: MatchFormat(legs: .firstTo(25)))
        var state = X01State(config: config, playerCount: playerCount)
        var segments: [Segment] = []
        var visits = [Int](repeating: 0, count: playerCount)
        var lastLeg = false
        generation: while segments.count < 2_000 {
            let player = state.currentPlayerIndex
            let remaining = state.players[player].remaining
            let visit: [Segment] = switch player {
            case 0: !lastLeg && remaining == 141 ? [.triple(20), .triple(19), .double(12)] : [.triple(20), .triple(20), .triple(20)]
            case 1: lastLeg ? [.double(16), .triple(5), .single(1)] : [.single(1), .single(1), .single(5)]
            case 2: [.single(20), .single(20), .single(5)]
            default: [.triple(19), .single(19), .single(3)]
            }
            visits[player] += 1
            for segment in visit {
                guard let outcome = state.play(segment) else { break generation }
                segments.append(segment)
                if outcome.event == .bust, lastLeg, player == 0 { break generation }
                if outcome.event == .legWon {
                    lastLeg = visits.allSatisfy { $0 >= 33 }
                    break
                }
                if state.currentPlayerIndex != player { break }
            }
        }
        let ids = players.map(\.id)
        let game = try Game(x01: config, playerIDs: ids)
        context.insert(game)
        var replay = X01State(config: config, playerCount: playerCount)
        var time = Date.now.addingTimeInterval(-Double(segments.count) * 4)
        for (index, segment) in segments.enumerated() {
            guard let outcome = replay.play(segment) else { break }
            time = time.addingTimeInterval(4)
            let p = outcome.position
            let dart = DartThrow(playerID: ids[p.playerIndex], sequence: index, setIndex: p.setIndex,
                                 legIndex: p.legIndex, visitIndex: p.visitIndex, dartInVisit: p.dartInVisit,
                                 segmentCode: segment.code, timestamp: time)
            context.insert(dart)
            dart.game = game
        }
        // The first row of "Resume".
        game.updatedAt = .now.addingTimeInterval(60)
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
