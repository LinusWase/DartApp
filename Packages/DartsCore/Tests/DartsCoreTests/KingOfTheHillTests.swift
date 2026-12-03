import Foundation
import Testing
@testable import DartsCore

@Suite struct KingOfTheHillTests {
    let config = TrebenConfig(variant: .kingOfTheHill, pointsToWin: 2)

    /// Plays one visit with the total `points` (made of singles and 20s).
    func visit(_ state: inout TrebenState, _ points: Int) -> GameEvent? {
        var left = points
        var event: GameEvent?
        for _ in 0..<3 {
            let dart: Segment = left >= 60 ? .triple(20) : left >= 20 ? .single(20) : (left > 0 ? .single(left) : .miss)
            left -= dart.score
            event = state.play(dart)?.event
        }
        return event
    }

    @Test func pointsKingAndStreak() {
        var state = TrebenState(config: config, playerCount: 2)
        #expect(visit(&state, 40) == .scored, "The first visit sets the score")
        #expect(visit(&state, 45) == .pointScored)
        #expect(state.king == 1 && state.players[1].points == 1 && state.players[1].streak == 1)
        #expect(visit(&state, 30) == .scored, "Not beaten: no point, no life lost")
        #expect(state.players[0].lastResult == .notBeaten && state.players[0].points == 0)
        #expect(state.players.allSatisfy { $0.lives == config.lives }, "No lives in King of the Hill")
        #expect(state.king == 1)
        // Player 1 gets the 2nd point with the last visit of the round: the game is over.
        #expect(visit(&state, 31) == .gameWon)
        #expect(state.players[1].streak == 2 && state.players[1].bestStreak == 2)
        #expect(state.leaders == [1])
        #expect(state.isOver && state.placements == [[1], [0]])
    }

    @Test func theRoundEndsBeforeTheWin() {
        var state = TrebenState(config: config, playerCount: 3)
        _ = visit(&state, 10) // 0 sets
        _ = visit(&state, 20) // 1: 1 point
        _ = visit(&state, 30) // 2: 1 point
        _ = visit(&state, 40) // 0: 1 point
        _ = visit(&state, 50) // 1: 2 points, but player 2 throws first
        #expect(!state.isOver)
        #expect(visit(&state, 60) == .gameWon, "2 points for player 2 at the end of the round")
        #expect(state.placements == [[1, 2], [0]], "Equal points share 1st place")
        #expect(state.winnerIndices == [1, 2])
    }

    @Test func equalIsEnoughFrom100() {
        var state = TrebenState(config: config, playerCount: 2)
        _ = visit(&state, 100)
        #expect(visit(&state, 100) == .pointScored)
        var strict = TrebenState(config: TrebenConfig(equalIsEnoughFrom100: false, variant: .kingOfTheHill), playerCount: 2)
        _ = visit(&strict, 100)
        #expect(visit(&strict, 100) == .scored)
    }

    @Test func oldConfigsDecodeAsLives() throws {
        let json = #"{"lives":3,"equalIsEnoughFrom100":true}"#
        let config = try JSONDecoder().decode(TrebenConfig.self, from: Data(json.utf8))
        #expect(config.variant == .lives && config.pointsToWin == 5)
        let hill = TrebenConfig(variant: .kingOfTheHill, pointsToWin: 7)
        #expect(try JSONDecoder().decode(TrebenConfig.self, from: JSONEncoder().encode(hill)) == hill)
        #expect(!TrebenConfig(variant: .kingOfTheHill, pointsToWin: 0).isValid)
    }

    @Test func statisticsHaveNoLivesLost() {
        let anna = UUID(), erik = UUID()
        var darts: [Segment] = []
        for points in [40, 30, 20, 10] {
            darts += [.single(min(points, 20)), points > 20 ? .single(points - 20) : .miss, .miss]
        }
        // Visits 40, 30, 20, 10: none beats. Then 20 and 30 beat.
        darts += [.single(20), .miss, .miss, .single(20), .single(10), .miss]
        darts += [.single(20), .single(20), .miss, .single(20), .single(20), .single(5)]
        let input = StatsGameInput(id: UUID(), modeID: TrebenState.modeID, configData: try! JSONEncoder().encode(config),
                                   playerIDs: [anna, erik], date: .now, darts: darts)
        let game = GameAnalysis.analyze(input)!
        let counters = game.player(erik)!.treben!
        #expect(counters.livesLost == 0 && counters.livesGames == 0 && counters.games == 1)
        let stats = StatsEngine.playerStats([game], filter: StatsFilter(playerIDs: [erik]))[0]
        #expect(stats.trebenLivesLostPerGame == nil, "No games with lives")
        #expect(counters.visitsBeaten == 2)
    }
}
