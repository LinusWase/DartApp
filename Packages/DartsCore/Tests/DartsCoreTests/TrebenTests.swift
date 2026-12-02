import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let t = Segment.triple

/// A complete visit of 3 darts with the total `score` (made from singles, triples and misses).
private func visit(_ score: Int) -> [Segment] {
    precondition((0...180).contains(score))
    var rest = score
    var darts: [Segment] = []
    while rest > 0 {
        let dart: Segment = rest >= 60 ? t(20) : rest > 20 && rest % 3 == 0 && rest / 3 <= 20 ? t(rest / 3) : s(min(rest, 20))
        darts.append(dart)
        rest -= dart.score
    }
    precondition(darts.count <= 3, "No 3-dart visit for \(score) in this helper")
    return darts + Array(repeating: .miss, count: 3 - darts.count)
}

@Suite struct TrebenTests {
    func play(_ config: TrebenConfig, players: Int = 2, _ scores: [Int]) -> TrebenState {
        TrebenState.replay(config: config, playerCount: players, darts: scores.flatMap(visit))
    }
    func play(players: Int = 2, _ scores: [Int]) -> TrebenState { play(TrebenConfig(), players: players, scores) }

    @Test func helperMakesExactVisits() {
        for score in [0, 1, 20, 21, 45, 60, 87, 100, 120, 180] {
            #expect(Visit(visit(score)).faceTotal == score)
        }
    }

    @Test func firstVisitSetsTheScoreAndCannotLoseALife() {
        let state = play([0])
        #expect(state.scoreToBeat == 0)
        #expect(state.players[0].lives == 3)
        #expect(state.players[0].lastResult == .setTarget)
        #expect(state.currentPlayerIndex == 1)
    }

    @Test func aHigherScoreKeepsTheLife() {
        let state = play([45, 46])
        #expect(state.players[1].lives == 3)
        #expect(state.players[1].lastResult == .beat)
        #expect(state.scoreToBeat == 46)
    }

    @Test func aLowerOrEqualScoreBelow100LosesALife() {
        var state = play([45])
        for dart in visit(45).dropLast() { state.play(dart) }
        #expect(state.play(visit(45).last!)?.event == .lifeLost)
        #expect(state.players[1].lives == 2)
        #expect(state.players[1].lastResult == .lostLife)
        #expect(play([45, 30]).players[1].lives == 2)
    }

    @Test func theFailedScoreIsTheNextScoreToBeat() {
        // P1 fails with 30. P0 must beat 30, not 45.
        let state = play([45, 30, 31])
        #expect(state.players[0].lives == 3)
        #expect(state.scoreToBeat == 31)
    }

    @Test func equalIsEnoughFrom100WithSwedishRules() {
        #expect(play([100, 100]).players[1].lives == 3)
        #expect(play([99, 99]).players[1].lives == 2)
        let strict = TrebenConfig(equalIsEnoughFrom100: false)
        #expect(play(strict, [100, 100]).players[1].lives == 2)
        #expect(play(strict, [100, 101]).players[1].lives == 3)
    }

    @Test func roundCountsWhenTheTurnGoesBackToTheStart() {
        let state = play(players: 3, [20, 21, 22])
        #expect(state.round == 1)
        #expect(state.currentPlayerIndex == 0)
        #expect(state.nextPosition?.visitIndex == 1)
    }

    @Test func aPlayerWithNoLivesIsOutAndSkipped() {
        // 3 players, 1 life. P1 fails and is out. P2 must beat P1's score, then P0 throws.
        var state = TrebenState(config: TrebenConfig(lives: 1), playerCount: 3)
        for dart in visit(60) { state.play(dart) }
        let darts = visit(10)
        state.play(darts[0]); state.play(darts[1])
        #expect(state.play(darts[2])?.event == .knockedOut)
        #expect(state.knockedOut == [1])
        #expect(state.players[1].isOut)
        #expect(state.currentPlayerIndex == 2)
        #expect(state.scoreToBeat == 10)
        for dart in visit(11) { state.play(dart) }
        #expect(state.currentPlayerIndex == 0)
        #expect(state.round == 1)
    }

    @Test func lastPlayerWithLivesWinsAndPlacesFollowTheKnockOuts() {
        // 3 players, 1 life: P1 goes out first, then P0. P2 wins.
        var state = TrebenState(config: TrebenConfig(lives: 1), playerCount: 3)
        for score in [60, 10, 11] { for dart in visit(score) { state.play(dart) } }
        let last = visit(5)
        state.play(last[0]); state.play(last[1])
        #expect(state.play(last[2])?.event == .gameWon)
        #expect(state.isOver)
        #expect(state.isFinished)
        #expect(state.winnerIndices == [2])
        #expect(state.placements == [[2], [0], [1]])
        #expect(state.place(of: 1) == 3)
        #expect(state.nextPosition == nil)
        #expect(state.play(.miss) == nil)
    }

    @Test func twoPlayerGameEndsWhenOneHasNoLives() {
        // P1 fails 3 times.
        let state = play([60, 0, 1, 0, 1, 0])
        #expect(state.winnerIndices == [0])
        #expect(state.placements == [[0], [1]])
        #expect(state.players[0].lives == 3)
    }

    @Test func missesAndBullsScoreTheirFaceValue() {
        var state = TrebenState(config: TrebenConfig(), playerCount: 2)
        state.play(.bull); state.play(.outerBull); state.play(.bounceOut)
        #expect(state.scoreToBeat == 75)
        #expect(state.players[0].lastVisit?.points == 75)
    }

    @Test func invalidConfigIsRejected() throws {
        #expect(!TrebenConfig(lives: 0).isValid)
        #expect(!TrebenConfig(lives: 10).isValid)
        #expect(TrebenConfig(lives: 9).isValid)
        let data = try JSONEncoder().encode(TrebenConfig(lives: 5, equalIsEnoughFrom100: false))
        #expect(try JSONDecoder().decode(TrebenConfig.self, from: data) == TrebenConfig(lives: 5, equalIsEnoughFrom100: false))
        let bad = Data(#"{"lives":0,"equalIsEnoughFrom100":true}"#.utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(TrebenConfig.self, from: bad) }
    }

    @Test func visitLogHasThePointsOfEachVisit() {
        let darts = [60, 30].flatMap(visit)
        let log = TrebenState.visitLog(config: TrebenConfig(), playerCount: 2, darts: darts)
        #expect(log.map(\.points) == [60, 30])
        #expect(log.map(\.playerIndex) == [0, 1])
    }
}
