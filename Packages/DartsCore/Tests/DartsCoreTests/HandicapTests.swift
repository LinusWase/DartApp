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

    @Test func handicapLegsHaveNoLegLength() {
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
        // A handicap leg has another length: no best leg, no darts per leg, no record for a start score of 301.
        #expect(game.player(erik)?.x01?.legsWon == 1 && game.player(erik)?.x01?.wonLegDarts == [])
        let records = PersonalRecords.detect(playerID: erik, analyses: [game]).current
        #expect(!records.contains { $0.kind == .bestLeg })
        #expect(!records.contains { $0.startScore == 301 })
        // No leg comeback: Anna was 200 behind at the start, but only because of the handicap.
        let annaWins = GameAnalysis.analyze(StatsGameInput(
            id: UUID(), modeID: X01State.modeID, configData: try! JSONEncoder().encode(X01Config(startScore: 301, startScores: [301, 101])),
            playerIDs: [anna, erik], date: .now, darts: [.triple(20), .triple(20), .triple(20), .miss, .miss, .miss,
                                                         .triple(20), .triple(11), .double(14)]))!
        #expect(annaWins.player(anna)?.place == 1 && annaWins.player(anna)?.x01?.comebackLegs == 0)
    }

    @Test func suggestionNeedsFiniteAverages() {
        #expect(Handicap.suggestedStartScores(base: 501, averages: [60, .infinity]) == nil)
        #expect(Handicap.suggestedStartScores(base: 501, averages: [60, .nan]) == nil)
    }

    /// Anna throws 1 1 1 in each visit (average 3), Erik misses. One game of 10 visits each day.
    func dailyGames(_ count: Int, anna: UUID, erik: UUID, calendar: Calendar) -> [GameAnalysis] {
        let start = calendar.date(from: DateComponents(year: 2026, month: 11, day: 1, hour: 12))!
        return (0..<count).map { day in
            let darts = Array(repeating: [Segment.single(1), .single(1), .single(1), .miss, .miss, .miss], count: 10).flatMap { $0 }
            return GameAnalysis.analyze(StatsGameInput(
                id: UUID(), modeID: X01State.modeID, configData: try! JSONEncoder().encode(X01Config(startScore: 501)),
                playerIDs: [anna, erik], date: calendar.date(byAdding: .day, value: day, to: start)!, darts: darts))!
        }
    }

    @Test func recentAverageGateAndLastTenSessions() {
        let anna = UUID(), erik = UUID()
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        // 2 games = 60 darts: below the gate of 90 darts.
        #expect(Handicap.recentAverage(playerID: anna, analyses: dailyGames(2, anna: anna, erik: erik, calendar: calendar),
                                       calendar: calendar) == nil)
        // 3 games = 90 darts: the gate passes.
        #expect(Handicap.recentAverage(playerID: anna, analyses: dailyGames(3, anna: anna, erik: erik, calendar: calendar),
                                       calendar: calendar) == 3)
        #expect(Handicap.recentSample(playerID: anna, analyses: dailyGames(3, anna: anna, erik: erik, calendar: calendar),
                                      calendar: calendar).darts == 90)
        #expect(Handicap.recentSample(playerID: anna, analyses: dailyGames(2, anna: anna, erik: erik, calendar: calendar),
                                      calendar: calendar).darts == 60)
        #expect(Handicap.recentAverage(playerID: UUID(), analyses: dailyGames(3, anna: anna, erik: erik, calendar: calendar),
                                       calendar: calendar) == nil, "No X01 darts")
        // 12 sessions: the first 2 have a high average, but only the last 10 count.
        var games = dailyGames(12, anna: anna, erik: erik, calendar: calendar)
        let high = Array(repeating: [Segment.triple(20), .single(1), .single(1), .miss, .miss, .miss], count: 5).flatMap { $0 }
        for index in 0..<2 {
            games[index] = GameAnalysis.analyze(StatsGameInput(
                id: UUID(), modeID: X01State.modeID, configData: try! JSONEncoder().encode(X01Config(startScore: 501)),
                playerIDs: [anna, erik], date: games[index].date, darts: high))!
        }
        #expect(Handicap.recentAverage(playerID: anna, analyses: games, calendar: calendar) == 3)
    }
}
