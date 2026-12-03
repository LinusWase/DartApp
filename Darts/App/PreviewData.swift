import DartsCore
import Foundation
import SwiftData

/// Sample data for SwiftUI previews.
enum PreviewData {
    static let names = [("Anna Berg", "green", nil), ("Erik", "orange", "🦊"), ("Sara Lind", "blue", nil),
                        ("Johan", "purple", "🎯")] as [(String, String, String?)]

    /// An in-memory container with 4 players, one X01 game in progress and a tournament.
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
        // A tournament of 3 players with a completed semi-final, for the tournament previews.
        let config = TournamentConfig(x01: X01Config(startScore: 101), rounds: [.firstTo(1), .firstTo(1)])
        let tournament = try! TournamentService.create(name: "Friday Cup", config: config,
                                                       seeds: players.prefix(3).map(\.id), context: context)
        let semi = try! TournamentService.startMatch(MatchKey(round: 0, index: 1), of: tournament, context: context)
        let match = try! GameSession<X01State>(game: semi, context: context)
        for dart: Segment in [.triple(20), .single(1), .double(20)] { match.throwDart(dart) }
        return container
    }()

    static func snapshots(_ count: Int) -> [PlayerSnapshot] {
        names.prefix(count).map { PlayerSnapshot(id: UUID(), name: $0.0, colorName: $0.1, emoji: $0.2) }
    }

    /// Analyses of 40 days of sample games with the sample personas. Player 0 (Anna) aims at T20 and drifts right.
    static let sampleAnalyses: [GameAnalysis] = {
        let ids = sampleIDs
        let start = Calendar.current.date(byAdding: .day, value: -40, to: .now)!
        return SampleGames.generate(days: 40, gamesPerDay: 3, playerCount: 4, start: start,
                                    profiles: SamplePlayerProfile.personas)
            .compactMap { game in
                GameAnalysis.analyze(StatsGameInput(id: UUID(), modeID: game.modeID, configData: game.configData,
                                                    playerIDs: game.playerIndices.map { ids[$0] }, date: game.date,
                                                    darts: game.darts))
            }
    }()

    static let sampleIDs = (0..<4).map { _ in UUID() }
    static var samplePlayerID: UUID { sampleIDs[0] }

    /// The player profile of the first sample player for the last 10 sessions.
    static let profile = PlayerProfileReport.calculate(analyses: sampleAnalyses, playerID: samplePlayerID,
                                                       period: .lastTenSessions, now: .now, usualTarget: .triple(20))

    static var board: BoardData { profile.board }

    /// A weak double, for the previews of the advice.
    static let insight = Insight(kind: .weakDouble, subject: "D20", value: 0.18, reference: 0.34, sample: 62,
                                 referenceSample: 240, gate: .strengthWeakness, confidence: .medium, impact: 4.2)

    /// The view model of the sample game.
    @MainActor static func x01Game() -> GameSession<X01State> {
        let context = container.mainContext
        let game = try! context.fetch(FetchDescriptor<Game>()).first!
        return try! GameSession<X01State>(game: game, context: context)
    }
}
