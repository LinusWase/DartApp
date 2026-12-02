import Foundation
import Testing
@testable import DartsCore

/// Makes a state from a config and a dart log.
private func play(_ config: X01Config, players: Int = 2, _ darts: [Segment]) -> X01State {
    X01Engine.replay(config: config, playerCount: players, darts: darts)
}

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple

/// Three misses: one complete visit that scores 0.
private let missVisit: [Segment] = [.miss, .miss, .miss]

@Suite struct X01ScoringTests {
    @Test func initialState() {
        let state = X01State(config: X01Config(startScore: 501), playerCount: 3)
        #expect(state.players.count == 3)
        #expect(state.players.allSatisfy { $0.remaining == 501 && $0.hasOpened })
        #expect(state.currentPlayerIndex == 0)
        #expect(state.nextPosition == DartPosition(playerIndex: 0, setIndex: 0, legIndex: 0, visitIndex: 0, dartInVisit: 0))
        #expect(!state.isFinished)
    }

    @Test func visitEndsAfterThreeDarts() {
        let state = play(X01Config(), [t(20), t(20), t(20)])
        #expect(state.players[0].remaining == 321)
        #expect(state.players[0].lastVisit?.points == 180)
        #expect(state.currentPlayerIndex == 1)
        #expect(state.currentVisit.count == 0)
        #expect(state.visitIndex == 0)
    }

    @Test func roundAdvancesWhenStarterThrowsAgain() {
        let state = play(X01Config(), missVisit + missVisit)
        #expect(state.currentPlayerIndex == 0)
        #expect(state.visitIndex == 1)
        #expect(state.nextPosition?.visitIndex == 1)
    }

    @Test func positionsOfDarts() {
        var state = X01State(config: X01Config(), playerCount: 2)
        let first = state.apply(s(20))
        let second = state.apply(s(20))
        _ = state.apply(s(20))
        let fourth = state.apply(s(1))
        #expect(first?.position.dartInVisit == 0)
        #expect(second?.position.dartInVisit == 1)
        #expect(fourth?.position == DartPosition(playerIndex: 1, setIndex: 0, legIndex: 0, visitIndex: 0, dartInVisit: 0))
    }

    @Test func missAndBounceOutCountButScoreZero() {
        let state = play(X01Config(), [.miss, .bounceOut, s(5)])
        #expect(state.players[0].remaining == 496)
        #expect(state.players[0].matchDarts == 3)
        #expect(state.players[0].dartsThisLeg == 3)
    }

    @Test func singlePlayerGame() {
        var state = play(X01Config(startScore: 101), players: 1, [t(20), s(1), s(20)])
        #expect(state.currentPlayerIndex == 0)
        #expect(state.visitIndex == 1)
        #expect(state.players[0].remaining == 20)
        state.apply(d(10))
        #expect(state.winnerIndex == 0)
    }
}

@Suite struct X01OutRuleTests {
    @Test func doubleOutFinish() {
        var state = play(X01Config(startScore: 40), [d(20)])
        #expect(state.isFinished)
        #expect(state.winnerIndex == 0)
        #expect(state.apply(s(1)) == nil, "No darts after the end of the match")
        state = play(X01Config(startScore: 50), [.bull])
        #expect(state.winnerIndex == 0)
    }

    @Test func doubleOutBustBelowZero() {
        let state = play(X01Config(startScore: 40), [s(20), t(20)])
        #expect(state.players[0].remaining == 40)
        #expect(state.players[0].lastVisit?.isBust == true)
        #expect(state.players[0].lastVisit?.count == 2)
        #expect(state.currentPlayerIndex == 1, "A bust ends the visit at once")
        #expect(state.players[0].matchDarts == 2)
        #expect(state.players[0].matchPoints == 0)
    }

    @Test func doubleOutBustOnZeroWithSingle() {
        let state = play(X01Config(startScore: 40), [s(20), s(20)])
        #expect(state.players[0].remaining == 40)
        #expect(state.players[0].lastVisit?.isBust == true)
        #expect(!state.isFinished)
    }

    @Test func doubleOutBustOnOneLeft() {
        var state = X01State(config: X01Config(startScore: 40), playerCount: 2)
        state.apply(s(19))
        #expect(state.apply(s(20))?.event == .bust)
        #expect(state.players[0].remaining == 40)
    }

    @Test func doubleOutTwoLeftIsNoBust() {
        let state = play(X01Config(startScore: 40), [s(18), s(20)])
        #expect(state.players[0].remaining == 2)
        #expect(state.currentPlayerIndex == 0)
    }

    @Test func straightOutAnyDartFinishesAndOneLeftIsAllowed() {
        var state = play(X01Config(startScore: 40, outRule: .straight), [s(19)])
        #expect(state.players[0].remaining == 21)
        state = play(X01Config(startScore: 40, outRule: .straight), [s(19), s(20)])
        #expect(state.players[0].remaining == 1)
        state = play(X01Config(startScore: 40, outRule: .straight), [s(19), s(20), s(1)])
        #expect(state.winnerIndex == 0)
        state = play(X01Config(startScore: 40, outRule: .straight), [s(20), t(20)])
        #expect(state.players[0].remaining == 40, "Below zero is a bust also with Straight Out")
    }

    @Test func masterOutFinishesWithTripleOrDouble() {
        #expect(play(X01Config(startScore: 60, outRule: .master), [t(20)]).winnerIndex == 0)
        #expect(play(X01Config(startScore: 40, outRule: .master), [d(20)]).winnerIndex == 0)
        #expect(play(X01Config(startScore: 50, outRule: .master), [.bull]).winnerIndex == 0)
        let single = play(X01Config(startScore: 20, outRule: .master), [s(20)])
        #expect(single.players[0].remaining == 20 && single.players[0].lastVisit?.isBust == true)
        let outerBull = play(X01Config(startScore: 25, outRule: .master), [.outerBull])
        #expect(outerBull.players[0].lastVisit?.isBust == true)
    }

    @Test func masterOutBustOnOneLeft() {
        let state = play(X01Config(startScore: 21, outRule: .master), [s(20)])
        #expect(state.players[0].remaining == 21)
        #expect(state.players[0].lastVisit?.isBust == true)
    }

    @Test func bustRevertsWholeVisitAndKeepsEarlierVisits() {
        // Player 0: 100 -> T20 (40). Player 1 misses. Player 0: S20 S10 (10), then S20 busts -> back to 40.
        let state = play(X01Config(startScore: 100), [t(20), .miss, .miss] + missVisit + [s(20), s(10), s(20)])
        #expect(state.players[0].remaining == 40)
        #expect(state.players[0].matchPoints == 60)
        #expect(state.players[0].matchDarts == 6)
        #expect(state.players[0].threeDartAverage == 30)
    }
}

@Suite struct X01InRuleTests {
    @Test func doubleInDartsBeforeOpeningScoreZero() {
        let state = play(X01Config(startScore: 501, inRule: .double), [t(20), s(20), d(10)])
        #expect(state.players[0].remaining == 481, "Only the opening double and later darts score")
        #expect(state.players[0].hasOpened)
        #expect(state.players[0].matchDarts == 3)
        #expect(state.players[0].threeDartAverage == 20)
    }

    @Test func doubleInOpenedDartScoresAndLaterDartsScore() {
        let state = play(X01Config(startScore: 501, inRule: .double), [.bull, t(20), s(1)])
        #expect(state.players[0].remaining == 390)
    }

    @Test func doubleInNotOpenedEvent() {
        var state = X01State(config: X01Config(inRule: .double), playerCount: 1)
        #expect(state.apply(t(20))?.event == .notOpened)
        #expect(state.apply(t(20))?.points == 0)
        #expect(state.apply(d(1))?.event == .scored)
    }

    @Test func doubleInNotOpenedVisitEndsAfterThreeDarts() {
        let state = play(X01Config(inRule: .double), [t(20), t(20), t(20)])
        #expect(state.currentPlayerIndex == 1)
        #expect(!state.players[0].hasOpened)
        #expect(state.players[0].lastVisit?.points == 0)
    }

    @Test func masterInOpensWithTriple() {
        let state = play(X01Config(inRule: .master), [s(20), t(19), s(1)])
        #expect(state.players[0].remaining == 501 - 57 - 1)
        #expect(play(X01Config(inRule: .master), [.outerBull]).players[0].hasOpened == false)
        #expect(play(X01Config(inRule: .master), [.bull]).players[0].hasOpened)
    }

    @Test func bustUndoesOpeningInSameVisit() {
        // Start 40, Double In: D10 opens (20 left), T20 busts. Back to 40 and not opened.
        let state = play(X01Config(startScore: 40, inRule: .double), [d(10), t(20)])
        #expect(state.players[0].remaining == 40)
        #expect(!state.players[0].hasOpened)
    }

    @Test func bustKeepsOpeningFromEarlierVisit() {
        let state = play(X01Config(startScore: 100, inRule: .double), [d(20), .miss, .miss] + missVisit + [t(20), s(1)])
        #expect(state.players[0].remaining == 60)
        #expect(state.players[0].hasOpened)
    }

    @Test func openingDartCanFinish() {
        let state = play(X01Config(startScore: 40, inRule: .double), [d(20)])
        #expect(state.winnerIndex == 0)
    }

    @Test func newLegResetsOpening() {
        let config = X01Config(startScore: 40, inRule: .double, format: MatchFormat(legs: .firstTo(2)))
        let state = play(config, [d(20)])
        #expect(state.players.allSatisfy { !$0.hasOpened && $0.remaining == 40 })
    }
}

@Suite struct X01MatchFormatTests {
    @Test func targets() {
        #expect(MatchTarget.firstTo(3).winsNeeded == 3)
        #expect(MatchTarget.bestOf(5).winsNeeded == 3)
        #expect(MatchTarget.bestOf(1).winsNeeded == 1)
        #expect(!MatchTarget.bestOf(4).isValid)
        #expect(!MatchTarget.firstTo(0).isValid)
        #expect(MatchTarget.bestOf(7).isValid)
        #expect(!X01Config(startScore: 1).isValid)
        #expect(X01Config(startScore: 2).isValid)
    }

    @Test func decodingRejectsInvalidConfig() throws {
        let valid = X01Config(startScore: 301, inRule: .double, format: MatchFormat(legs: .bestOf(5), sets: .firstTo(2)))
        let data = try JSONEncoder().encode(valid)
        #expect(try JSONDecoder().decode(X01Config.self, from: data) == valid)
        for bad in [X01Config(startScore: 1), X01Config(format: MatchFormat(legs: .bestOf(4))),
                    X01Config(format: MatchFormat(legs: .firstTo(1), sets: .firstTo(0)))] {
            let badData = try JSONEncoder().encode(bad)
            #expect(throws: DecodingError.self) { try JSONDecoder().decode(X01Config.self, from: badData) }
        }
    }

    @Test func legWonStartsNextLegWithNextPlayer() {
        let config = X01Config(startScore: 40, format: MatchFormat(legs: .firstTo(2)))
        var state = X01State(config: config, playerCount: 2)
        #expect(state.apply(d(20))?.event == .legWon)
        #expect(state.players[0].legsWon == 1)
        #expect(state.legIndex == 1)
        #expect(state.legStarterIndex == 1)
        #expect(state.currentPlayerIndex == 1)
        #expect(state.visitIndex == 0)
        #expect(state.players.allSatisfy { $0.remaining == 40 && $0.dartsThisLeg == 0 && $0.lastVisit == nil })
        #expect(state.legResults == [X01LegResult(setIndex: 0, legIndex: 0, starterIndex: 0, winnerIndex: 0, winnerDarts: 1, checkout: 40)])
        // Player 1 starts leg 2 and wins it.
        #expect(state.apply(d(20))?.event == .legWon)
        #expect(state.legStarterIndex == 0)
        // Player 0 wins leg 3 and the match.
        #expect(state.apply(d(20))?.event == .matchWon)
        #expect(state.winnerIndex == 0)
        #expect(state.nextPosition == nil)
    }

    @Test func bestOfThreeLegs() {
        let config = X01Config(startScore: 40, format: MatchFormat(legs: .bestOf(3)))
        let state = play(config, [d(20), .miss, .miss, .miss, d(20)])
        // Leg 1: P0 wins. Leg 2: P1 starts, misses; P0 wins. 2 of 3 -> match.
        #expect(state.winnerIndex == 0)
        #expect(state.players[0].legsWon == 2)
    }

    @Test func legStarterRotatesWithThreePlayers() {
        let config = X01Config(startScore: 40, format: MatchFormat(legs: .firstTo(5)))
        var state = X01State(config: config, playerCount: 3)
        var starters: [Int] = []
        for _ in 0..<4 {
            starters.append(state.legStarterIndex)
            state.apply(d(20))
        }
        #expect(starters == [0, 1, 2, 0])
    }

    /// PDC rotation: set s starts with player s mod n. Leg l in a set starts with (s + l) mod n.
    @Test func setRotation() {
        let config = X01Config(startScore: 40, format: MatchFormat(legs: .firstTo(2), sets: .firstTo(3)))
        var state = X01State(config: config, playerCount: 2)
        var starters: [[Int]] = [[], []]
        // The leg starter always wins with D20, so the legs in each set go 2:1.
        for _ in 0..<3 {
            starters[state.setIndex].append(state.legStarterIndex)
            state.apply(d(20))
        }
        #expect(state.players[0].setsWon == 1)
        #expect(state.players.allSatisfy { $0.legsWon == 0 })
        #expect(state.setIndex == 1)
        #expect(state.legIndex == 0)
        for _ in 0..<3 {
            starters[state.setIndex].append(state.legStarterIndex)
            state.apply(d(20))
        }
        #expect(starters == [[0, 1, 0], [1, 0, 1]])
        #expect(state.players[1].setsWon == 1)
        #expect(state.setIndex == 2)
        #expect(state.legStarterIndex == 0, "Set 2 starts with player 0")
    }

    @Test func setsMatchWon() {
        let config = X01Config(startScore: 40, format: MatchFormat(legs: .firstTo(1), sets: .bestOf(3)))
        var state = X01State(config: config, playerCount: 2)
        #expect(state.apply(d(20))?.event == .setWon)  // set 0: A
        state.apply(.miss); state.apply(.miss); state.apply(.miss) // set 1: B starts and misses
        #expect(state.apply(d(20))?.event == .matchWon) // A wins set 1
        #expect(state.players[0].setsWon == 2)
        #expect(state.players[0].totalLegsWon == 2)
    }

    @Test func dartsThisLegAndAverageOverLegs() {
        let config = X01Config(startScore: 100, format: MatchFormat(legs: .firstTo(2)))
        let state = play(config, [t(20), d(20)])
        #expect(state.legResults.first?.winnerDarts == 2)
        #expect(state.legResults.first?.checkout == 100)
        #expect(state.players[0].matchPoints == 100)
        #expect(state.players[0].matchDarts == 2)
        #expect(state.players[0].threeDartAverage == 150)
        #expect(state.players[1].threeDartAverage == nil)
    }
}

@Suite struct X01CheckoutStateTests {
    @Test func routeUsesDartsLeftOfCurrentVisit() {
        var state = X01State(config: X01Config(startScore: 170), playerCount: 2)
        #expect(state.checkoutRoute(forPlayer: 0) == [t(20), t(20), .bull])
        state.apply(s(20)) // 150 left, 2 darts
        #expect(state.checkoutRoute(forPlayer: 0) == nil)
        state.apply(s(20)) // 130 left, 1 dart
        #expect(state.checkoutRoute(forPlayer: 0) == nil)
        #expect(state.checkoutRoute(forPlayer: 1) == [t(20), t(20), .bull])
    }

    @Test func routeStaysStableWhileTheVisitFollowsIt() {
        var state = X01State(config: X01Config(startScore: 101), playerCount: 2)
        #expect(state.checkoutRoute(forPlayer: 0) == [t(20), s(1), d(20)])
        state.apply(t(20))
        #expect(state.checkoutRoute(forPlayer: 0) == [s(1), d(20)], "Not 9 D16")
        state.apply(s(1))
        #expect(state.checkoutRoute(forPlayer: 0) == [d(20)])
    }

    @Test func routeIsCalculatedAgainAfterAnotherDart() {
        var state = X01State(config: X01Config(startScore: 101), playerCount: 2)
        state.apply(s(20)) // 81 left, 2 darts
        #expect(state.checkoutRoute(forPlayer: 0) == [t(19), d(12)])
        state = X01State(config: X01Config(startScore: 50), playerCount: 2)
        #expect(state.checkoutRoute(forPlayer: 0) == [s(10), d(20)])
        state.apply(s(10))
        #expect(state.checkoutRoute(forPlayer: 0) == [d(20)])
        state = X01State(config: X01Config(startScore: 50), playerCount: 2)
        state.apply(s(20)) // 30 left
        #expect(state.checkoutRoute(forPlayer: 0) == [d(15)])
    }

    @Test func nextVisitStartsWithAFreshRoute() {
        var state = X01State(config: X01Config(startScore: 101), playerCount: 1)
        state.apply(t(20)); state.apply(.miss); state.apply(.miss) // 41 left, new visit
        #expect(state.checkoutRoute(forPlayer: 0) == [s(9), d(16)])
    }

    @Test func beforeOpeningOnlyRoutesThatOpen() {
        let doubleIn = X01State(config: X01Config(startScore: 40, inRule: .double), playerCount: 1)
        #expect(doubleIn.checkoutRoute(forPlayer: 0) == [d(20)], "D20 opens and finishes")
        #expect(doubleIn.applying(d(1)).checkoutRoute(forPlayer: 0) == [d(19)])
        let notOpening = X01State(config: X01Config(startScore: 60, inRule: .double), playerCount: 1)
        #expect(notOpening.checkoutRoute(forPlayer: 0) == nil, "S20 D20 does not open")
        let large = X01State(config: X01Config(startScore: 501, inRule: .double), playerCount: 1)
        #expect(large.checkoutRoute(forPlayer: 0) == nil)
    }

    @Test func invalidSegmentIsIgnored() {
        var state = X01State(config: X01Config(), playerCount: 1)
        #expect(state.apply(.triple(25)) == nil)
        #expect(state.dartCount == 0 && state.players[0].remaining == 501)
    }
}
