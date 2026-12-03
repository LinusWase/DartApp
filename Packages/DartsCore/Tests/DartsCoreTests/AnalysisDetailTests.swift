import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple
private let miss = Segment.miss

private let anna = UUID()
private let erik = UUID()

private func analyze<C: Encodable>(_ modeID: String, _ config: C, players: [UUID] = [anna, erik],
                                   _ darts: [Segment], suggestions: [Segment?]? = nil) throws -> GameAnalysis {
    try #require(GameAnalysis.analyze(StatsGameInput(
        id: UUID(), modeID: modeID, configData: try JSONEncoder().encode(config), playerIDs: players,
        date: Date(timeIntervalSinceReferenceDate: 800_000_000), darts: darts, suggestedTargets: suggestions)))
}

@Suite struct X01VisitSummaryTests {
    @Test func phasesAndPoints() throws {
        // 301 Double Out, one player. Visit 1: 140 (scoring, 301 left). Visit 2: bust from 161 (finish phase).
        // Visit 3: 161 → T20 T17 D25 = 161 checkout.
        let game = try analyze("x01", X01Config(startScore: 301), players: [anna],
                               [t(20), t(20), s(20), t(20), t(20), t(20), t(20), t(17), .bull])
        let visits = game.players[0].x01Visits
        #expect(visits.count == 3)
        #expect(visits[0].phase == .scoring && visits[0].startRemaining == 301 && visits[0].points == 140)
        #expect(!visits[0].isBust && !visits[0].isCheckout && visits[0].isComplete)
        #expect(visits[1].phase == .finish && visits[1].startRemaining == 161)
        #expect(visits[1].isBust && visits[1].points == 0 && visits[1].darts.count == 3)
        #expect(visits[2].phase == .finish && visits[2].isCheckout && visits[2].points == 161)
        #expect(game.x01OutRule == .double)
        #expect(game.players[0].x01LegOutcomes == [true])
    }

    @Test func setupAndNotOpenedPhases() {
        #expect(X01Phase.of(remaining: 169, opened: true, outRule: .double) == .setup)
        #expect(X01Phase.of(remaining: 170, opened: true, outRule: .double) == .finish)
        #expect(X01Phase.of(remaining: 171, opened: true, outRule: .double) == .scoring)
        #expect(X01Phase.of(remaining: 40, opened: false, outRule: .double) == .notOpened)
        #expect(X01Phase.of(remaining: 165, opened: true, outRule: .straight) == .finish, "T20 T19 T16")
        #expect(X01Phase.of(remaining: 165, opened: true, outRule: .double) == .setup, "A bogey number")
        #expect(X01Phase.of(remaining: 168, opened: true, outRule: .master) == .finish, "T20 T20 T16")
        #expect(X01Phase.of(remaining: 168, opened: true, outRule: .double) == .setup, "A bogey number")
        #expect(X01Phase.of(remaining: 1, opened: true, outRule: .master) == .setup, "No finish from 1")
    }

    @Test func opponentOnFinish() throws {
        // 101 Double Out: Anna 60 → 41 left (finish phase). Erik's first visit starts while Anna is on a finish.
        let game = try analyze("x01", X01Config(startScore: 101), [t(20), miss, miss, s(1), miss, miss])
        #expect(game.players[0].x01Visits[0].opponentOnFinish, "Erik has 101 at the start, a finish")
        #expect(game.players[1].x01Visits[0].opponentOnFinish)
        let notFinish = try analyze("x01", X01Config(startScore: 501), [t(20), miss, miss, s(1), miss, miss])
        #expect(!notFinish.players[1].x01Visits[0].opponentOnFinish)
    }

    @Test func playOnVisitsAreKept() throws {
        // 3 players, 41 Double Out. Anna wins with 1 D20. Erik misses 3 darts. Sara finishes with 1 D20
        // (2nd place), so Erik takes the last place and the game is over.
        let sara = UUID()
        let game = try analyze("x01", X01Config(startScore: 41), players: [anna, erik, sara],
                               [s(1), d(20), miss, miss, miss, s(1), d(20)])
        #expect(game.players[0].x01Visits.map(\.isCheckout) == [true])
        #expect(game.players[1].x01Visits.map(\.isCheckout) == [false])
        #expect(game.players[1].x01Visits[0].opponentOnFinish, "Sara has 41 left, a finish")
        #expect(game.players[2].x01Visits.map(\.isCheckout) == [true])
        #expect(game.players[2].x01LegOutcomes == [false], "Sara's checkout for 2nd place is no won leg")
        #expect(game.players[2].x01?.checkoutLegs == 1, "It is a finish for the checkout %")
        #expect(game.players[2].x01?.legsWon == 0 && game.players[2].x01?.highestCheckout == 0)
        #expect(game.players[0].x01?.legsWon == 1 && game.players[0].x01?.highestCheckout == 41)
    }

    @Test func legOutcomesInOrder() throws {
        // First to 2 legs, 41 Double Out, two players. Leg 1: Anna wins. Leg 2 (Erik starts): Erik wins.
        // Leg 3 (Anna starts): Anna wins.
        let config = X01Config(startScore: 41, format: MatchFormat(legs: .firstTo(2)))
        let game = try analyze("x01", config, [s(1), d(20),
                                               s(1), d(20),
                                               s(1), d(20)])
        #expect(game.players[0].x01LegOutcomes == [true, false, true])
        #expect(game.players[1].x01LegOutcomes == [false, true, false])
    }
}

@Suite struct TargetedDartTests {
    @Test func oneDartFinishDarts() throws {
        // 101 Double Out: T20 (41 left, no target), 1 (40 left, no target: thrown at 41),
        // then D20 at 40 (target D20, hit).
        let game = try analyze("x01", X01Config(startScore: 101), players: [anna], [t(20), s(1), d(20)])
        let targeted = game.players[0].targetedDarts
        #expect(targeted.count == 1)
        #expect(targeted[0].target == Target(number: 20, ring: .double))
        #expect(targeted[0].source == .oneDartFinish && targeted[0].level == .suggested && targeted[0].isHit)
        #expect(targeted[0].dartInVisit == 2)
    }

    @Test func storedSuggestionsAddTargets() throws {
        // 101: the screen showed T20 1 D20. The first two darts get the shown targets.
        // The third is at a one-dart finish: the finishing double wins over the stored suggestion.
        let game = try analyze("x01", X01Config(startScore: 101), players: [anna],
                               [t(19), s(4), d(20)], suggestions: [t(20), s(1), d(20)])
        let targeted = game.players[0].targetedDarts
        #expect(targeted.map(\.source) == [.shownRoute, .shownRoute, .oneDartFinish])
        #expect(targeted.map(\.isHit) == [false, false, true])
        #expect(targeted[0].target == Target(number: 20, ring: .triple))
    }

    @Test func aShownSetupDartWinsOverTheFinishingDouble() throws {
        // 50 left with 3 darts: the screen shows 10 D20. The dart at 10 is aimed at 10, not at the bull.
        // It is a dart at a finish (checkout %), but no attempt at the bull (X01-DHR).
        let game = try analyze("x01", X01Config(startScore: 50), players: [anna], [s(10)], suggestions: [s(10)])
        let targeted = game.players[0].targetedDarts
        #expect(targeted.map(\.source) == [.shownRoute] && targeted[0].target == Target(number: 10, ring: .single))
        #expect(targeted[0].isHit)
        #expect(game.players[0].x01?.doubleAttempts[25] == 0 && game.players[0].x01?.finishDarts == 1)
    }

    @Test func straightOutHasNoOneDartFinishTargets() throws {
        let game = try analyze("x01", X01Config(startScore: 40, outRule: .straight), players: [anna], [d(20)])
        #expect(game.players[0].targetedDarts.isEmpty)
    }

    @Test func shanghaiDartsKnowTheNumber() throws {
        let game = try analyze("shanghai", ShanghaiConfig(rounds: 2), players: [anna],
                               [s(1), t(1), miss, d(2), s(3), s(2)])
        let targeted = game.players[0].targetedDarts
        #expect(targeted.map(\.target) == [Target(number: 1), Target(number: 1), Target(number: 1),
                                           Target(number: 2), Target(number: 2), Target(number: 2)])
        #expect(targeted.map(\.isHit) == [true, true, false, true, false, true])
        #expect(targeted.allSatisfy { $0.level == .known })
    }

    @Test func klockanDartsFollowTheTarget() throws {
        // Doubles only: D1 hits target 1, then 2 needs a double: S2 is not a hit.
        let game = try analyze("klockan", KlockanConfig(variant: .doublesOnly), players: [anna], [d(1), s(2), d(2)])
        let targeted = game.players[0].targetedDarts
        #expect(targeted.map(\.target) == [Target(number: 1, ring: .double), Target(number: 2, ring: .double),
                                           Target(number: 2, ring: .double)])
        #expect(targeted.map(\.isHit) == [true, false, true])
    }

    @Test func cricketAndTrebenHaveNoTargets() throws {
        let cricket = try analyze("cricket", CricketConfig(), [t(20), t(19), t(18)])
        #expect(cricket.players.allSatisfy { $0.targetedDarts.isEmpty && $0.x01Visits.isEmpty })
        let treben = try analyze("treben", TrebenConfig(), [t(20), t(19), t(18), s(1), s(1), s(1)])
        #expect(treben.players.allSatisfy { $0.targetedDarts.isEmpty })
    }

    @Test func randomGamesKeepVisitsConsistentWithCounters() throws {
        var rng = SplitMix(seed: 7)
        for _ in 0..<50 {
            var darts: [Segment] = []
            var state = X01State(config: X01Config(startScore: 301), playerCount: 2)
            while !state.isOver, darts.count < 400 {
                let segment = Segment.all[Int(rng.next() % UInt64(Segment.all.count))]
                if state.play(segment) != nil { darts.append(segment) }
            }
            let game = try analyze("x01", X01Config(startScore: 301), darts)
            for player in game.players {
                let x01 = try #require(player.x01)
                #expect(player.x01Visits.reduce(0) { $0 + $1.points } == x01.points)
                #expect(player.x01Visits.reduce(0) { $0 + $1.darts.count } == x01.darts)
                #expect(player.x01Visits.filter(\.isBust).count == x01.busts)
                #expect(player.x01Visits.filter(\.isCheckout).count == x01.legsWon)
                #expect(player.x01LegOutcomes.count == x01.legsPlayed)
                #expect(player.x01LegOutcomes.filter { $0 }.count == x01.legsWon)
                #expect(player.targetedDarts.count == x01.doubleAttempts.reduce(0, +))
            }
        }
    }
}

/// A small seeded generator for the tests of this file.
private struct SplitMix {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
