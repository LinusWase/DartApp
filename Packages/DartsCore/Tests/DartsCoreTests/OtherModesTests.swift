import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple
private let misses: [Segment] = [.miss, .miss, .miss]

// MARK: - Cricket

@Suite struct CricketTests {
    func play(_ config: CricketConfig, players: Int = 2, _ darts: [Segment]) -> CricketState {
        CricketState.replay(config: config, playerCount: players, darts: darts)
    }
    func play(_ darts: [Segment]) -> CricketState { play(CricketConfig(), darts) }
    func play(players: Int, _ darts: [Segment]) -> CricketState { play(CricketConfig(), players: players, darts) }

    @Test func marks() {
        #expect(CricketTarget.marks(of: s(20)) == 1)
        #expect(CricketTarget.marks(of: d(15)) == 2)
        #expect(CricketTarget.marks(of: t(19)) == 3)
        #expect(CricketTarget.marks(of: .outerBull) == 1)
        #expect(CricketTarget.marks(of: .bull) == 2)
        #expect(CricketTarget.marks(of: t(14)) == 0)
        #expect(CricketTarget.marks(of: .miss) == 0)
    }

    @Test func closingAndScoring() {
        // P0: T20 closes 20, S20 scores 20, D20 scores 40.
        let state = play([t(20), s(20), d(20)])
        #expect(state.players[0].marks[0] == 3)
        #expect(state.players[0].points == 60)
        #expect(state.players[0].totalMarks == 6)
        #expect(state.currentPlayerIndex == 1)
    }

    @Test func dartThatClosesAndScores() {
        // D20 (2 marks), then T20: 1 mark closes, 2 extra marks score 40.
        let state = play([d(20), t(20)])
        #expect(state.players[0].marks[0] == 3)
        #expect(state.players[0].points == 40)
    }

    @Test func noPointsWhenAllOpponentsClosed() {
        // P0 closes 20. P1 closes 20. P0 hits 20 again: dead number, no points.
        let state = play([t(20), .miss, .miss, t(20), .miss, .miss, t(20)])
        #expect(state.players[0].points == 0)
        #expect(state.isDead(target: 0))
    }

    @Test func bullScores25PerMark() {
        let state = play([.bull, .outerBull, .bull])
        #expect(state.players[0].marks[6] == 3)
        #expect(state.players[0].points == 50)
    }

    @Test func otherNumbersScoreNothing() {
        let state = play([t(14), s(1), .bounceOut])
        #expect(state.players[0].marks == [0, 0, 0, 0, 0, 0, 0])
        #expect(state.players[0].darts == 3)
    }

    /// Closes all seven targets for player 0 with 7 visits; player 1 misses.
    func closeAllDarts(extraFirst: [Segment] = []) -> [Segment] {
        let targets: [Segment] = [t(20), t(19), t(18), t(17), t(16), t(15)]
        var darts: [Segment] = []
        for target in targets { darts += [target, .miss, .miss] + misses }
        darts += [.bull, .outerBull]
        return darts
    }

    @Test func winWhenAllClosedAndPointsNotBehind() {
        var state = CricketState(config: CricketConfig(), playerCount: 2)
        let darts = closeAllDarts()
        for dart in darts.dropLast() { state.play(dart) }
        #expect(!state.isFinished)
        #expect(state.play(darts.last!)?.event == .gameWon)
        #expect(state.winnerIndices == [0])
        #expect(state.nextPosition == nil)
    }

    @Test func noWinWhileBehindOnPoints() {
        // P1 closes 20 and scores 60 first. P0 closes everything with 0 points: no win.
        var darts: [Segment] = misses + [t(20), t(20), t(20)]
        let targets: [Segment] = [t(20), t(19), t(18), t(17), t(16), t(15)]
        for target in targets { darts += [target, .miss, .miss] + misses }
        darts += [.bull, .outerBull]
        let state = play(darts)
        #expect(state.players[1].points == 120)
        #expect(state.players[0].hasClosedAll)
        #expect(!state.isFinished)
    }

    @Test func cutThroatGivesPointsToOpenOpponents() {
        // 3 players. P0 closes 20 and hits 2 extra 20s: P1 and P2 get 40 each.
        let state = play(CricketConfig(cutThroat: true), players: 3, [t(20), d(20), .miss])
        #expect(state.players[0].points == 0)
        #expect(state.players[1].points == 40)
        #expect(state.players[2].points == 40)
    }

    @Test func cutThroatWinNeedsLowestPoints() {
        // P1 gets points from P0 in round 1; P0 closes all later with 0 points and wins.
        var darts: [Segment] = [t(20), s(20), .miss] + misses
        let rest: [Segment] = [t(19), t(18), t(17), t(16), t(15)]
        for target in rest { darts += [target, .miss, .miss] + misses }
        darts += [.bull, .outerBull]
        let state = play(CricketConfig(cutThroat: true), darts)
        #expect(state.players[1].points == 20)
        #expect(state.winnerIndices == [0])
    }

    /// Cut-throat: player 0's dart gives player 1 points, so player 2 (all closed) becomes the lowest and wins.
    @Test func cutThroatWinOnAnotherPlayersDart() {
        let m = Segment.miss
        let rounds: [[Segment]] = [
            [m, m, m, t(20), s(20), s(20), t(19), t(18), t(17)],    // A and C get 40 from B
            [m, m, m, m, m, m, t(16), t(15), t(20)],
            [m, m, m, m, m, m, .bull, .outerBull, m],               // C closed all: 40, but B has 0
        ]
        var state = CricketState(config: CricketConfig(cutThroat: true), playerCount: 3)
        for dart in rounds.joined() { state.play(dart) }
        #expect(state.players[2].hasClosedAll && !state.isFinished)
        state.play(t(19))                                           // A closes 19
        let outcome = state.play(t(19))                             // 3 extra marks: B gets 57
        #expect(outcome?.event == .gameWon)
        #expect(outcome?.position.playerIndex == 0)
        #expect(state.players[1].points == 57)
        #expect(state.winnerIndices == [2])
    }

    @Test func roundLimitHighestPointsWins() {
        // 5 rounds. P0 scores 20 in round 1, the rest misses.
        let darts: [Segment] = [t(20), s(20), .miss] + Array(repeating: Segment.miss, count: 3 + 4 * 6)
        let state = play(CricketConfig(roundLimit: 5), darts)
        #expect(state.winnerIndices == [0])
        #expect(state.round == 5)
    }

    @Test func roundLimitTieGoesToMostMarksThenDraw() {
        let marksWin: [Segment] = [s(20)] + Array(repeating: Segment.miss, count: 5 * 6 - 1)
        #expect(play(CricketConfig(roundLimit: 5), marksWin).winnerIndices == [0])
        let draw = Array(repeating: Segment.miss, count: 5 * 6)
        #expect(play(CricketConfig(roundLimit: 5), draw).winnerIndices == [0, 1])
    }

    @Test func noRoundLimit() {
        let state = play(CricketConfig(roundLimit: nil), Array(repeating: Segment.miss, count: 300))
        #expect(!state.isFinished)
        #expect(state.round == 50)
    }

    @Test func singlePlayerWinsByClosingAll() {
        var darts: [Segment] = []
        for target: Segment in [t(20), t(19), t(18), t(17), t(16), t(15)] { darts += [target, .miss, .miss] }
        darts += [.bull, .outerBull]
        #expect(play(players: 1, darts).winnerIndices == [0])
    }

    @Test func configValidation() throws {
        #expect(!CricketConfig(roundLimit: 2).isValid)
        #expect(CricketConfig(roundLimit: nil).isValid)
        let bad = Data(#"{"cutThroat":false,"roundLimit":1}"#.utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(CricketConfig.self, from: bad) }
        let noLimit = try JSONDecoder().decode(CricketConfig.self, from: Data(#"{"cutThroat":true}"#.utf8))
        #expect(noLimit == CricketConfig(cutThroat: true, roundLimit: nil))
    }
}

// MARK: - Shanghai

@Suite struct ShanghaiTests {
    func play(_ config: ShanghaiConfig, players: Int = 2, _ darts: [Segment]) -> ShanghaiState {
        ShanghaiState.replay(config: config, playerCount: players, darts: darts)
    }
    func play(_ darts: [Segment]) -> ShanghaiState { play(ShanghaiConfig(), darts) }

    @Test func onlyTheRoundNumberScores() {
        let state = play([s(1), d(1), t(2)])
        #expect(state.players[0].roundScores[0] == 3)
        #expect(state.players[0].total == 3)
        #expect(ShanghaiState.points(of: .outerBull, target: 1) == 0)
        #expect(ShanghaiState.points(of: t(7), target: 7) == 21)
    }

    @Test func roundAdvancesAfterAllPlayers() {
        let state = play(misses + misses + [s(2)])
        #expect(state.round == 1)
        #expect(state.target == 2)
        #expect(state.players[0].roundScores[1] == 2)
    }

    @Test func shanghaiWinsAtOnceInAnyOrder() {
        var state = ShanghaiState(config: ShanghaiConfig(), playerCount: 2)
        state.play(t(1)); state.play(s(1))
        #expect(state.play(d(1))?.event == .gameWon)
        #expect(state.winnerIndices == [0])
        #expect(state.shanghaiPlayerIndex == 0)
        #expect(ShanghaiState.isShanghai([d(5), t(5), s(5)], target: 5))
        #expect(!ShanghaiState.isShanghai([d(5), t(5), t(5)], target: 5))
    }

    @Test func highestTotalWinsAfterLastRound() {
        var darts: [Segment] = []
        for round in 1...7 { darts += [s(round), .miss, .miss] + misses }
        let state = play(darts)
        #expect(state.winnerIndices == [0])
        #expect(state.players[0].total == 28)
    }

    @Test func tieIsSharedWin() {
        let state = play(Array(repeating: Segment.miss, count: 7 * 6))
        #expect(state.winnerIndices == [0, 1])
    }

    @Test func twentyRounds() {
        let state = play(ShanghaiConfig(rounds: 20), Array(repeating: Segment.miss, count: 7 * 6))
        #expect(!state.isFinished)
        #expect(state.target == 8)
        #expect(ShanghaiConfig(rounds: 10).isValid)
        #expect(!ShanghaiConfig(rounds: 21).isValid && !ShanghaiConfig(rounds: 0).isValid)
    }
}

// MARK: - Klockan

@Suite struct KlockanTests {
    func play(_ variant: KlockanConfig.Variant, players: Int = 2, _ darts: [Segment]) -> KlockanState {
        KlockanState.replay(config: KlockanConfig(variant: variant), playerCount: players, darts: darts)
    }
    func play(_ darts: [Segment]) -> KlockanState { play(.standard, darts) }
    func play(players: Int, _ darts: [Segment]) -> KlockanState { play(.standard, players: players, darts) }

    @Test func standardHitsAdvanceOneAndContinueInTheVisit() {
        let state = play([s(1), t(2), d(3)])
        #expect(state.players[0].target == 4)
        #expect(play([s(2)]).players[0].target == 1, "Only the current target counts")
    }

    @Test func skipMode() {
        #expect(KlockanState.advance(of: d(1), target: 1, config: KlockanConfig(variant: .skip)) == 2)
        #expect(KlockanState.advance(of: t(1), target: 1, config: KlockanConfig(variant: .skip)) == 3)
        #expect(KlockanState.advance(of: t(19), target: 19, config: KlockanConfig(variant: .skip)) == 1, "Capped at 20")
        #expect(KlockanState.advance(of: t(18), target: 18, config: KlockanConfig(variant: .skip)) == 2)
        #expect(KlockanState.advance(of: t(20), target: 20, config: KlockanConfig(variant: .skip)) == 1, "20 goes to Bull")
        #expect(play(.skip, [t(1), d(4), s(6)]).players[0].target == 7)
    }

    @Test func doublesAndTriplesOnly() {
        #expect(KlockanState.advance(of: s(1), target: 1, config: KlockanConfig(variant: .doublesOnly)) == 0)
        #expect(KlockanState.advance(of: d(1), target: 1, config: KlockanConfig(variant: .doublesOnly)) == 1)
        #expect(KlockanState.advance(of: d(1), target: 1, config: KlockanConfig(variant: .triplesOnly)) == 0)
        #expect(KlockanState.advance(of: t(1), target: 1, config: KlockanConfig(variant: .triplesOnly)) == 1)
        for variant in KlockanConfig.Variant.allCases {
            #expect(KlockanState.advance(of: .outerBull, target: 21, config: KlockanConfig(variant: variant)) == 1)
            #expect(KlockanState.advance(of: .bull, target: 21, config: KlockanConfig(variant: variant)) == 1)
            #expect(KlockanState.advance(of: s(20), target: 21, config: KlockanConfig(variant: variant)) == 0)
        }
    }

    /// Darts that take a player from 1 to the Bull target in 20 darts (S1 ... S20).
    let toBull: [Segment] = (1...20).map { Segment.single($0) }

    @Test func singlePlayerFinishesWithBull() {
        let state = play(players: 1, toBull + [.outerBull])
        #expect(state.winnerIndices == [0])
        #expect(state.players[0].finishedAfterDarts == 21)
    }

    @Test func equalTurnsSharedWinRankedByDarts() {
        // 3 players, 7 rounds. P0 hits 3 per visit and finishes in round 7 with dart 21.
        // P1 misses one dart in round 1, P2 misses always.
        var darts: [Segment] = []
        var p0 = toBull + [.bull]
        var p1 = [Segment.miss] + toBull + [.outerBull]
        for _ in 0..<7 {
            darts += Array(p0.prefix(3)); p0 = Array(p0.dropFirst(3))
            darts += Array(p1.prefix(3)); p1 = Array(p1.dropFirst(3))
            darts += misses
        }
        // Round 7: P0 throws Bull (finishes with 21 darts). P1 still has [S20, Bull]... not done yet.
        let state = play(players: 3, darts)
        #expect(state.players[0].finishedAfterDarts == 21)
        #expect(state.winnerIndices == [0])
    }

    @Test func playerAfterTheFinisherStillThrowsAndCanShareTheWin() {
        // 2 players finish in the same round. P1 used fewer darts? No: same darts, ranked by index.
        var darts: [Segment] = []
        var p0 = toBull + [.bull]
        var p1 = toBull + [.outerBull]
        while !p0.isEmpty {
            darts += Array(p0.prefix(3)); p0 = Array(p0.dropFirst(3))
            darts += Array(p1.prefix(3)); p1 = Array(p1.dropFirst(3))
        }
        var state = KlockanState(config: KlockanConfig(), playerCount: 2)
        for dart in darts.dropLast() { state.play(dart) }
        #expect(state.players[0].hasFinished)
        #expect(!state.isFinished, "P1 still throws in the round")
        #expect(state.play(darts.last!)?.event == .gameWon)
        var again = KlockanState(config: KlockanConfig(), playerCount: 2)
        var events: [GameEvent] = []
        for dart in darts.dropLast() { events.append(again.play(dart)!.event) }
        #expect(events.filter { $0 == .playerFinished }.count == 1)
        #expect(state.winnerIndices == [0, 1])
    }

    @Test func finishEndsTheVisit() {
        // P0: a miss, then S1 ... S20 = 21 darts in 7 visits. The Bull is dart 1 of visit 8. P1 misses.
        var p0 = [Segment.miss] + toBull
        var state = KlockanState(config: KlockanConfig(), playerCount: 2)
        while !p0.isEmpty {
            for dart in p0.prefix(3) { state.play(dart) }
            p0 = Array(p0.dropFirst(3))
            for dart in misses { state.play(dart) }
        }
        #expect(state.players[0].target == KlockanState.bullTarget)
        state.play(.bull)
        #expect(state.players[0].finishedAfterDarts == 22)
        #expect(state.currentPlayerIndex == 1, "The finish ends the visit")
        #expect(state.currentVisit.count == 0)
        #expect(!state.isFinished, "P1 still throws in the round")
        for dart in misses { state.play(dart) }
        #expect(state.winnerIndices == [0])
    }

    @Test func hitsOfTheLastVisit() throws {
        // Anna: 1 hit, a miss, 2 hit. Erik: 5 (miss), 1 hit, 1 (miss: the target is 2).
        let state = play([s(1), s(7), d(2), s(5), s(1), s(1)])
        let anna = try #require(state.players[0].lastVisit)
        #expect(KlockanState.hits(in: anna, endTarget: state.players[0].target, config: state.config)
            == [true, false, true])
        let erik = try #require(state.players[1].lastVisit)
        #expect(KlockanState.hits(in: erik, endTarget: state.players[1].target, config: state.config)
            == [false, true, false])
    }

    @Test func lastVisitHitsWhileThePlayerThrowsAgain() {
        // Anna: 1, 2, miss. Erik: 3 misses. Anna again: 3 (hit) — her last visit keeps [true, true, false].
        let state = play([s(1), s(2), .miss, .miss, .miss, .miss, s(3)])
        #expect(state.currentPlayerIndex == 0)
        #expect(state.lastVisitHits(of: 0) == [true, true, false])
        #expect(state.currentVisitHits == [true])
        #expect(state.lastVisitHits(of: 1) == [false, false, false])
    }

    @Test func hitsInSkipModeAndOnTheBull() throws {
        let skip = play(.skip, players: 1, [t(1), d(4), s(4)])
        let visit = try #require(skip.players[0].lastVisit)
        #expect(skip.players[0].target == 6)
        #expect(KlockanState.hits(in: visit, endTarget: skip.players[0].target, config: skip.config)
            == [true, true, false])
        let doubles = play(.doublesOnly, players: 1, [s(1), d(1), d(2)])
        let doublesVisit = try #require(doubles.players[0].lastVisit)
        #expect(KlockanState.hits(in: doublesVisit, endTarget: doubles.players[0].target, config: doubles.config)
            == [false, true, true])
        let toBull = (1...18).map { s($0) } + [s(19), s(20), .miss, .miss, .outerBull]
        let finished = play(.standard, players: 1, toBull)
        let last = try #require(finished.players[0].lastVisit)
        #expect(finished.players[0].hasFinished)
        #expect(KlockanState.hits(in: last, endTarget: finished.players[0].target, config: finished.config)
            == [false, true])
    }
}

// MARK: - All modes

@Suite struct AllModesTests {
    func check<G: DartGame>(_ config: G.Config, players: Int, seed: UInt64, as _: G.Type) {
        var rng = SeededGenerator(seed: seed)
        let darts = randomDarts(count: 800, using: &rng)
        var incremental = G(config: config, playerCount: players)
        var applied: [Segment] = []
        var history = [incremental]
        for dart in darts where !incremental.isFinished {
            incremental = incremental.playing(dart)
            applied.append(dart)
            history.append(incremental)
        }
        #expect(incremental == G.replay(config: config, playerCount: players, darts: applied))
        for k in stride(from: applied.count, through: max(0, applied.count - 30), by: -1) {
            #expect(G.replay(config: config, playerCount: players, darts: applied.prefix(k)) == history[k])
        }
        // The visit log covers every dart, and positions count up correctly.
        let log = G.visitLog(config: config, playerCount: players, darts: applied)
        #expect(log.reduce(0) { $0 + $1.segments.count } == applied.count)
        #expect(log.allSatisfy { (1...3).contains($0.segments.count) })
    }

    @Test(arguments: 1...4)
    func incrementalEqualsReplay(players: Int) {
        check(CricketConfig(), players: players, seed: 1, as: CricketState.self)
        check(CricketConfig(cutThroat: true, roundLimit: nil), players: players, seed: 2, as: CricketState.self)
        check(ShanghaiConfig(rounds: 20), players: players, seed: 3, as: ShanghaiState.self)
        check(ColoursConfig(rounds: 20, seed: 42), players: players, seed: 8, as: ColoursState.self)
        check(ShowdownConfig(seed: 42), players: players, seed: 9, as: ShowdownState.self)
        check(HeistConfig(locks: 10, alarm: 60, seed: 5), players: players, seed: 13, as: HeistState.self)
        check(DoubleOrNothingConfig(rounds: 20), players: players, seed: 14, as: DoubleOrNothingState.self)
        for (i, variant) in KlockanConfig.Variant.allCases.enumerated() {
            check(KlockanConfig(variant: variant), players: players, seed: UInt64(10 + i), as: KlockanState.self)
        }
        check(X01Config(format: MatchFormat(legs: .firstTo(2))), players: players, seed: 4, as: X01State.self)
        if players >= 2 {
            check(TrebenConfig(), players: players, seed: 5, as: TrebenState.self)
            check(CheckoutClashConfig(rounds: 20, level: .easy, seed: 3), players: players, seed: 10, as: CheckoutClashState.self)
            check(CartographerConfig(), players: players, seed: 12, as: CartographerState.self)
            check(CheckoutClashConfig(rounds: 20, level: .hard, seed: 4), players: players, seed: 11, as: CheckoutClashState.self)
            check(TrebenConfig(lives: 1, equalIsEnoughFrom100: false), players: players, seed: 6, as: TrebenState.self)
            check(TrebenConfig(variant: .kingOfTheHill, pointsToWin: 3), players: players, seed: 7, as: TrebenState.self)
        }
    }

    @Test func modeRegistry() {
        #expect(GameModes.type(for: "x01") == X01State.self)
        #expect(GameModes.type(for: "cricket") == CricketState.self)
        #expect(GameModes.type(for: "shanghai") == ShanghaiState.self)
        #expect(GameModes.type(for: "klockan") == KlockanState.self)
        #expect(GameModes.type(for: "treben") == TrebenState.self)
        #expect(GameModes.type(for: "colours") == ColoursState.self)
        #expect(GameModes.type(for: "showdown") == ShowdownState.self)
        #expect(GameModes.type(for: "checkoutClash") == CheckoutClashState.self)
        #expect(GameModes.type(for: "cartographer") == CartographerState.self)
        #expect(GameModes.type(for: "heist") == HeistState.self)
        #expect(GameModes.type(for: "doubleOrNothing") == DoubleOrNothingState.self)
        #expect(GameModes.type(for: "golf") == nil)
    }

    @Test func invalidSegmentIsIgnored() {
        var cricket = CricketState(config: CricketConfig(), playerCount: 1)
        #expect(cricket.play(.single(0)) == nil)
        var klockan = KlockanState(config: KlockanConfig(), playerCount: 1)
        #expect(klockan.play(.triple(21)) == nil)
        #expect(klockan.dartCount == 0 && cricket.dartCount == 0)
    }
}
