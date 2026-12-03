import Foundation
import Testing
@testable import DartsCore

@Suite struct HandicapTests {
    @Test func formula() {
        // 501 × 45 / 60 = 375.75 → 376. The best player keeps the base score.
        #expect(Handicap.suggestedStartScores(base: 501, averages: [60, 45]) == [501, 376])
        #expect(Handicap.suggestedStartScores(base: 301, averages: [30, 60, 60]) == [151, 301, 301])
        #expect(Handicap.suggestedStartScores(base: 501, averages: [50, 50]) == [501, 501])
        #expect(Handicap.suggestedStartScores(base: 501, averages: [60, nil]) == nil, "No suggestion without an average")
        #expect(Handicap.suggestedStartScores(base: 501, averages: [60, 0]) == nil)
        #expect(Handicap.suggestedStartScores(base: 2, averages: [60, 1]) == [2, 2], "Never below the lowest start score")
    }

    @Test func engineUsesTheStartScoreOfEachPlayer() {
        let config = X01Config(startScore: 501, format: MatchFormat(legs: .firstTo(2)), startScores: [501, 301])
        #expect(config.isValid(playerCount: 2))
        #expect(!config.isValid(playerCount: 3), "One start score for each player")
        #expect(config.hasHandicap)
        var state = X01State(config: config, playerCount: 2)
        #expect(state.players.map(\.remaining) == [501, 301])
        // Player 1 (301) wins leg 1 with 180 and then 121 (T20 T15 D8).
        for dart in [Segment.triple(20), .triple(20), .triple(20)] { state.play(dart) }
        for dart in [Segment.triple(20), .triple(20), .triple(20)] { state.play(dart) }
        #expect(state.players.map(\.remaining) == [321, 121])
        for dart in [Segment.miss, .miss, .miss] { state.play(dart) }
        for dart in [Segment.triple(20), .triple(15), .double(8)] { state.play(dart) }
        // The new leg starts again with the start score of each player.
        #expect(state.players.map(\.remaining) == [501, 301])
    }

    @Test func noHandicapWithoutDifferentScores() {
        #expect(!X01Config(startScore: 501).hasHandicap)
        #expect(!X01Config(startScore: 501, startScores: [501, 501]).hasHandicap)
    }

    @Test func codableKeepsTheStartScores() throws {
        let config = X01Config(startScore: 501, startScores: [501, 401])
        let decoded = try JSONDecoder().decode(X01Config.self, from: JSONEncoder().encode(config))
        #expect(decoded == config)
        let old = #"{"startScore":501,"inRule":"straight","outRule":"double","format":{"legs":{"kind":"firstTo","count":1}}}"#
        #expect(try JSONDecoder().decode(X01Config.self, from: Data(old.utf8)).startScores == nil, "Old configs decode")
        let bad = #"{"startScore":501,"inRule":"straight","outRule":"double","format":{"legs":{"kind":"firstTo","count":1}},"startScores":[501,1]}"#
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(X01Config.self, from: Data(bad.utf8)) }
    }

    @Test func recordsUseTheStartScoreOfThePlayer() {
        let anna = UUID(), erik = UUID()
        let config = X01Config(startScore: 501, startScores: [501, 301])
        var darts: [Segment] = []
        darts += [.triple(20), .triple(20), .triple(20)] // Anna 321
        darts += [.triple(20), .triple(20), .triple(20)] // Erik 121
        darts += [.miss, .miss, .miss]
        darts += [.triple(20), .triple(15), .double(8)] // Erik wins
        let input = StatsGameInput(id: UUID(), modeID: X01State.modeID, configData: try! JSONEncoder().encode(config),
                                   playerIDs: [anna, erik], date: .now, darts: darts)
        let game = GameAnalysis.analyze(input)!
        #expect(game.x01StartScore == 501, "The filter uses the start score of the game")
        #expect(game.x01StartScore(of: erik) == 301)
        #expect(game.x01StartScore(of: anna) == 501)
        let records = PersonalRecords.detect(playerID: erik, analyses: [game]).current
        #expect(records.first { $0.kind == .bestLeg }?.startScore == 301)
    }
}
