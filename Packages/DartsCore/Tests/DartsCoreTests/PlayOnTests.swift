import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple
private let misses: [Segment] = [.miss, .miss, .miss]

/// Play on for places after the first winner.
@Suite struct PlayOnTests {
    @Test func x01SingleLegContinuesTheSameLeg() {
        var state = X01State(config: X01Config(startScore: 101), playerCount: 3)
        for dart: Segment in [t(20), s(1)] { state.apply(dart) }
        #expect(state.apply(d(20))?.event == .matchWon)
        #expect(state.placements == [[0]])
        #expect(!state.isOver)
        #expect(state.nextPlace == 2)
        #expect(state.currentPlayerIndex == 1)
        #expect(state.legIndex == 0, "The leg continues")
        #expect(state.lastDartDecidedPlace)
        // P1 and P2 miss; then the turn skips P0.
        for dart in misses + misses { state.apply(dart) }
        #expect(state.currentPlayerIndex == 1)
        #expect(state.visitIndex == 1, "A new round starts although the leg starter has a place")
        for dart: Segment in [t(20), s(1)] { state.apply(dart) }
        #expect(state.apply(d(20))?.event == .placed)
        #expect(state.placements == [[0], [1], [2]])
        #expect(state.isOver)
        #expect(state.nextPosition == nil)
        #expect(state.place(of: 2) == 3)
    }

    @Test func x01MultiLegMatchGoesOnAmongTheRest() {
        // First to 2 legs, start 40, 3 players. P0 wins leg 1 and leg 2 with D20 at once.
        let config = X01Config(startScore: 40, format: MatchFormat(legs: .firstTo(2)))
        var state = X01State(config: config, playerCount: 3)
        state.apply(d(20))                  // leg 0: P0
        #expect(state.legStarterIndex == 1)
        state.apply(.miss); state.apply(.miss); state.apply(.miss) // P1
        state.apply(.miss); state.apply(.miss); state.apply(.miss) // P2
        #expect(state.apply(d(20))?.event == .matchWon)            // P0 wins leg 1 and the match
        #expect(state.currentPlayerIndex == 1, "Leg 1 continues with P1")
        #expect(state.apply(d(20))?.event == .legWon)              // P1 wins leg 1: 1 leg
        // Leg 2 among P1 and P2: the next remaining player after the leg 1 starter (P1) is P2.
        #expect(state.legIndex == 2)
        #expect(state.legStarterIndex == 2)
        state.apply(.miss); state.apply(.miss); state.apply(.miss) // P2
        #expect(state.apply(d(20))?.event == .placed)              // P1 reaches 2 legs: 2nd place
        #expect(state.placements == [[0], [1], [2]])
        #expect(state.isOver)
    }

    @Test func x01SetsPlayOnRotatesTheSetStarter() {
        // First to 1 set of first to 1 leg would end at once, so: first to 2 sets of 1 leg, 3 players.
        let config = X01Config(startScore: 40, format: MatchFormat(legs: .firstTo(1), sets: .firstTo(2)))
        var state = X01State(config: config, playerCount: 3)
        state.apply(d(20))                                         // set 0: P0
        #expect(state.legStarterIndex == 1, "Set 1 starts with P1")
        state.apply(.miss); state.apply(.miss); state.apply(.miss) // P1
        state.apply(.miss); state.apply(.miss); state.apply(.miss) // P2
        #expect(state.apply(d(20))?.event == .matchWon)            // P0 wins set 1 and the match
        #expect(state.apply(d(20))?.event == .setWon)              // P1 wins set 1 (continued leg)
        #expect(state.legStarterIndex == 2, "Set 2: next remaining player after the set 1 starter (P1)")
    }

    @Test func x01VisitLogClosesALaterPlaceCheckout() {
        let darts: [Segment] = [d(20), d(20)] + Array(repeating: .miss, count: 6)
        let log = X01Engine.visitLog(config: X01Config(startScore: 40), playerCount: 4, darts: darts)
        #expect(log.map(\.playerIndex) == [0, 1, 2, 3])
        #expect(log[1].isCheckout && log[1].isComplete && log[1].visit.segments == [d(20)])
    }

    @Test func x01TwoPlayersEndAtOnce() {
        let state = X01Engine.replay(config: X01Config(startScore: 40), playerCount: 2, darts: [d(20)])
        #expect(state.placements == [[0], [1]])
        #expect(state.isOver)
        #expect(state.nextPlace == nil)
    }

    @Test func cricketPlayOn() {
        var darts: [Segment] = []
        for target: Segment in [t(20), t(19), t(18), t(17), t(16), t(15)] { darts += [target, .miss, .miss] + misses + misses }
        darts += [.bull, .outerBull]
        var state = CricketState(config: CricketConfig(), playerCount: 3)
        for dart in darts { state.play(dart) }
        #expect(state.placements == [[0]])
        #expect(!state.isOver)
        #expect(state.currentPlayerIndex == 1)
        // P1 closes everything; P0 has a place and does not throw.
        for target: Segment in [t(20), t(19), t(18), t(17), t(16), t(15)] {
            state.play(target); state.play(.miss); state.play(.miss)
            #expect(state.currentPlayerIndex == 2)
            for dart in misses { state.play(dart) }
            #expect(state.currentPlayerIndex == 1)
        }
        state.play(.bull)
        #expect(state.play(.outerBull)?.event == .placed)
        #expect(state.placements == [[0], [1], [2]])
        #expect(state.isOver)
    }

    @Test func cricketRoundLimitRanksTheRest() {
        // 3 players, 5 rounds. P0 scores 20 points, P1 has 1 mark, P2 has nothing.
        let darts: [Segment] = [t(20), s(20), .miss, s(19), .miss, .miss] + misses
            + Array(repeating: Segment.miss, count: 4 * 9)
        let state = CricketState.replay(config: CricketConfig(roundLimit: 5), playerCount: 3, darts: darts)
        #expect(state.placements == [[0], [1], [2]])
        #expect(state.isOver)
    }

    @Test func shanghaiPlayOnAfterInstantWin() {
        var state = ShanghaiState(config: ShanghaiConfig(rounds: 2), playerCount: 3)
        for dart: Segment in [s(1), d(1)] { state.play(dart) }
        #expect(state.play(t(1))?.event == .gameWon)
        #expect(state.shanghaiPlayerIndex == 0)
        #expect(!state.isOver && state.currentPlayerIndex == 1)
        // P1 scores 1, P2 scores 2 in round 1; round 2: both miss.
        for dart: Segment in [s(1), .miss, .miss, d(1), .miss, .miss] + misses + misses { state.play(dart) }
        #expect(state.placements == [[0], [2], [1]])
        #expect(state.isOver)
    }

    @Test func klockanPlayOnAndSkipsPlacedPlayers() {
        // 3 players. P0 finishes in round 7 (21 darts); P1 and P2 miss.
        var p0 = (1...20).map { Segment.single($0) } + [.bull]
        var state = KlockanState(config: KlockanConfig(), playerCount: 3)
        while !p0.isEmpty {
            for dart in p0.prefix(3) { state.play(dart) }
            p0 = Array(p0.dropFirst(3))
            for dart in misses + misses { state.play(dart) }
        }
        #expect(state.placements == [[0]])
        #expect(state.currentPlayerIndex == 1, "The next round starts with P1, P0 has a place")
        // P1 finishes in a later round with S1..S20 + Bull; P2 misses.
        var p1 = (1...20).map { Segment.single($0) } + [.bull]
        while !p1.isEmpty, !state.isOver {
            for dart in p1.prefix(3) { state.play(dart) }
            p1 = Array(p1.dropFirst(3))
            if !state.isOver { for dart in misses { state.play(dart) } }
        }
        #expect(state.placements == [[0], [1], [2]])
        #expect(state.isOver)
    }

    @Test func klockanInnerBullOnly() {
        let strict = KlockanConfig(innerBullOnly: true)
        #expect(KlockanState.advance(of: .outerBull, target: 21, config: strict) == 0)
        #expect(KlockanState.advance(of: .bull, target: 21, config: strict) == 1)
        #expect(KlockanState.advance(of: .outerBull, target: 21, config: KlockanConfig()) == 1)
    }

    @Test func klockanOldConfigDecodes() throws {
        let old = try JSONDecoder().decode(KlockanConfig.self, from: Data(#"{"variant":"skip"}"#.utf8))
        #expect(old == KlockanConfig(variant: .skip, innerBullOnly: false))
    }
}
