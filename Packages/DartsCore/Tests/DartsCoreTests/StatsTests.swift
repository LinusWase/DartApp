import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple

private let anna = UUID()
private let erik = UUID()

private func input<C: Encodable>(_ modeID: String, _ config: C, players: [UUID] = [anna, erik],
                                 date: Date = Date(timeIntervalSinceReferenceDate: 800_000_000),
                                 _ darts: [Segment]) -> StatsGameInput {
    StatsGameInput(id: UUID(), modeID: modeID, configData: try! JSONEncoder().encode(config), playerIDs: players,
                   date: date, darts: darts)
}

private func stats(_ inputs: [StatsGameInput], type: StatsGameType = .all, players: [UUID] = [anna, erik]) -> [PlayerStats] {
    StatsEngine.playerStats(StatsEngine.analyze(inputs), filter: StatsFilter(gameType: type, playerIDs: players))
}

@Suite struct X01StatsTests {
    @Test func checkoutInThreeDarts() throws {
        let result = stats([input("x01", X01Config(startScore: 101), [t(20), s(1), d(20)])])
        let a = result[0]
        #expect(a.x01.points == 101 && a.x01.darts == 3)
        #expect(a.threeDartAverage == 101)
        #expect(a.first9Average == 101)
        #expect(a.x01.finishDarts == 1, "Only the D20 dart was at a finish (40 left)")
        #expect(a.checkoutPercentage == 100)
        #expect(a.doubleHitRate(20) == 100)
        #expect(a.x01.highestCheckout == 101)
        #expect(a.bestLeg == 3)
        #expect(a.x01.visits60to99 == 0 && a.x01.visits100to139 == 1 && a.x01.visits140to179 == 0, "101 is in 100–139")
        #expect(a.x01.highestVisit == 101)
        #expect(a.wins == 1 && a.gamesPlayed == 1)
        #expect(a.legWinPercentage == 100)
        #expect(result[1].x01.darts == 0 && result[1].wins == 0 && result[1].gamesPlayed == 1)
        #expect(result[1].threeDartAverage == nil)
    }

    @Test func bustScoresZeroAndCounts() {
        // Start 40: Anna S20 S19 (bust at 1 left), Erik S1 S1 S1, Anna D20.
        let result = stats([input("x01", X01Config(startScore: 40), [s(20), s(19), s(1), s(1), s(1), d(20)])])
        let a = result[0]
        #expect(a.x01.darts == 3)
        #expect(a.x01.points == 40)
        #expect(a.threeDartAverage == 40)
        #expect(a.x01.busts == 1)
        #expect(a.x01.finishDarts == 3, "40 left, 20 left, and 40 left again")
        #expect(a.checkoutPercentage.map { abs($0 - 100.0 / 3) < 0.0001 } == true)
        #expect(a.x01.doubleAttempts[20] == 2 && a.x01.doubleHits[20] == 1)
        #expect(a.x01.doubleAttempts[10] == 1 && a.x01.doubleHits[10] == 0)
        #expect(a.x01.first9Points == 40 && a.x01.first9Darts == 3, "The busted visit scores 0 in the first 9")
        #expect(a.x01.highestVisit == 40, "Busted visits are excluded")
        #expect(result[1].threeDartAverage == 3)
    }

    @Test func first9UsesOnlyTheFirst9Darts() {
        // 1 player, 501: three visits of S20 S20 S20, then T20 T20 T20.
        let darts = Array(repeating: s(20), count: 9) + [t(20), t(20), t(20)]
        let a = stats([input("x01", X01Config(), players: [anna], darts)], players: [anna])[0]
        #expect(a.first9Average == 60)
        #expect(a.threeDartAverage == 90)
        #expect(a.x01.visits180 == 1 && a.x01.visits140to179 == 0 && a.x01.visits60to99 == 3, "Exclusive ranges")
        // The "60+" statistics include the higher visits: 3 visits of 60 and one 180.
        #expect(a.x01.visits60Plus == 4 && a.x01.visits100Plus == 1 && a.x01.visits140Plus == 1)
    }

    @Test func dartsBeforeOpeningScoreZero() {
        let a = stats([input("x01", X01Config(inRule: .double), players: [anna], [t(20), d(10), s(5)])], players: [anna])[0]
        #expect(a.x01.points == 25 && a.x01.darts == 3)
    }

    @Test func straightOutHasNoCheckoutPercentage() {
        let a = stats([input("x01", X01Config(startScore: 40, outRule: .straight), [s(20), s(20)])])[0]
        #expect(a.x01.finishDarts == 0)
        #expect(a.checkoutPercentage == nil)
        #expect(a.x01.legsWon == 1)
    }

    @Test func bullFinishAttempt() {
        let a = stats([input("x01", X01Config(startScore: 50), [.outerBull, .miss, .miss, .miss, .miss, .miss, .outerBull, .miss, .miss])])[0]
        // At 50 the outer bull aims at the bull (1 attempt, no hit). 25 left is not a one-dart finish.
        #expect(a.x01.doubleAttempts[25] == 1)
        #expect(a.x01.doubleHits[25] == 0)
    }
}

@Suite struct OtherModeStatsTests {
    @Test func cricket() {
        let a = stats([input("cricket", CricketConfig(), [t(20), s(20), d(19)])], type: .cricket)[0]
        #expect(a.cricket.marks == 6 && a.cricket.darts == 3)
        #expect(a.marksPerRound == 6)
        #expect(a.cricket.markRounds[6] == 1)
        #expect(a.cricket.marksPerTarget[0] == 4 && a.cricket.marksPerTarget[1] == 2)
        #expect(a.cricketHitPercentage == 100)
    }

    @Test func shanghai() {
        let result = stats([input("shanghai", ShanghaiConfig(), [s(1), d(1), t(1)])], type: .shanghai)
        let a = result[0]
        #expect(a.shanghai.shanghais == 1)
        #expect(a.shanghai.totalScore == 6)
        #expect(a.shanghaiAverageScore == 6)
        #expect(a.shanghaiHitPercentage(1) == 100)
        #expect(a.wins == 1)
        #expect(result[1].shanghaiAverageScore == 0)
    }

    @Test func treben() {
        // 1 life. Anna 60 (first score), Erik 45 (out). Anna wins.
        let darts: [Segment] = [t(20), .miss, .miss, s(20), s(20), s(5)]
        let result = stats([input("treben", TrebenConfig(lives: 1), darts)], type: .treben)
        let a = result[0], e = result[1]
        #expect(a.wins == 1 && a.treben.games == 1)
        #expect(a.treben.visitsWithTarget == 0, "The first visit has no score to beat")
        #expect(a.trebenSurvivalPercentage == nil)
        #expect(a.trebenVisitAverage == 60 && a.treben.highestVisit == 60)
        #expect(e.treben.visitsWithTarget == 1 && e.treben.livesLost == 1)
        #expect(e.trebenSurvivalPercentage == 0)
        #expect(e.trebenLivesLostPerGame == 1)
        #expect(e.trebenVisitAverage == 45)
    }

    @Test func trebenEqualFrom100KeepsTheLife() {
        // 3 lives. Anna 100, Erik 100 (equal is enough), Anna 50 (loses a life).
        let darts: [Segment] = [t(20), s(20), s(20), t(20), d(20), .miss, s(20), s(20), s(10)]
        let result = stats([input("treben", TrebenConfig(), darts)], type: .treben)
        #expect(result[1].treben.visitsBeaten == 1 && result[1].trebenSurvivalPercentage == 100)
        #expect(result[0].treben.livesLost == 1 && result[0].treben.visitsWithTarget == 1)
        #expect(result[0].wins == 0 && result[0].gamesPlayed == 1, "The game is not over, but stats use all input")
    }

    @Test func klockan() {
        let darts = (1...20).map { Segment.single($0) } + [.miss, .bull]
        let a = stats([input("klockan", KlockanConfig(), players: [anna], darts)], type: .klockan, players: [anna])[0]
        #expect(a.klockan.finishDarts == [22])
        #expect(a.klockanBestDarts == 22)
        #expect(a.klockanHitPercentage(1) == 100)
        #expect(a.klockanHitPercentage(21) == 50, "One miss and one hit at the bull")
    }
}

@Suite struct CommonStatsTests {
    @Test func segmentIndexIsUnique() {
        #expect(Segment.all.map(\.statsIndex) == Array(0..<64))
    }

    @Test func segmentDistributionAndBounceOuts() {
        let a = stats([input("x01", X01Config(), players: [anna], [t(19), s(19), .bounceOut, d(19), .miss, .bull])],
                      players: [anna])[0]
        #expect(a.total(ofNumber: 19) == 3)
        #expect(a.count(of: .bounceOut) == 1 && a.count(of: .miss) == 1)
        #expect(a.total(ofNumber: 25) == 1)
        #expect(a.bounceOutPercentage.map { abs($0 - 100.0 / 6) < 0.0001 } == true)
    }

    @Test func filtersByTypeAndPeriod() {
        let early = Date(timeIntervalSinceReferenceDate: 1_000)
        let late = Date(timeIntervalSinceReferenceDate: 9_000_000)
        let games = [input("x01", X01Config(startScore: 101), date: early, [t(20), s(1), d(20)]),
                     input("x01", X01Config(startScore: 301), date: late, [t(20)]),
                     input("cricket", CricketConfig(), date: late, [t(20)])]
        let analyses = StatsEngine.analyze(games)
        #expect(StatsEngine.filtered(analyses, by: StatsFilter(gameType: .x01Combined)).count == 2)
        #expect(StatsEngine.filtered(analyses, by: StatsFilter(gameType: .x01(startScore: 301))).count == 1)
        #expect(StatsEngine.filtered(analyses, by: StatsFilter(gameType: .all, period: late..<late + 1)).count == 2)
        #expect(StatsEngine.filtered(analyses, by: StatsFilter(gameType: .cricket, period: early..<early + 1)).isEmpty)
        #expect(StatsEngine.filtered(analyses, by: StatsFilter(gameType: .all, period: early..<late)).count == 1,
                "The end of a period is not included")
    }

    @Test func headToHeadUsesPlaces() {
        let games = [input("x01", X01Config(startScore: 40), [d(20)]),
                     input("x01", X01Config(startScore: 40), [.miss, .miss, .miss, d(20)])]
        let records = StatsEngine.headToHead(StatsEngine.analyze(games), playerID: anna, filter: StatsFilter())
        #expect(records.map(\.opponentID) == [erik])
        #expect(records.first.map { [$0.games, $0.wins, $0.losses, $0.draws] } == [2, 1, 1, 0])
    }

    @Test func timelineByGameAndWeek() {
        let day = 86_400.0
        let base = Date(timeIntervalSinceReferenceDate: 800_000_000)
        let games = [input("x01", X01Config(startScore: 40), players: [anna], date: base, [d(20)]),          // avg 120
                     input("x01", X01Config(startScore: 40), players: [anna], date: base + day, [s(20), d(10)])] // avg 60
        let analyses = StatsEngine.analyze(games)
        let filter = StatsFilter(gameType: .x01Combined, playerIDs: [anna])
        let byGame = StatsEngine.timeline(analyses, filter: filter, granularity: .game)
        #expect(byGame.map(\.value) == [120, 60])
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let byMonth = StatsEngine.timeline(analyses, filter: filter, granularity: .month, calendar: calendar)
        #expect(byMonth.count == 1)
        #expect(byMonth[0].value == 80, "Weighted: 80 points in 3 darts")
        #expect(StatsEngine.timeline(analyses, filter: StatsFilter(gameType: .all, playerIDs: [anna]), granularity: .game).isEmpty)
    }

    @Test func legsPlayedCountsLegsWithoutADart() {
        // 101, first to 2 legs: Anna wins leg 1, Erik leg 2, Anna leg 3, each in 3 darts.
        let darts: [Segment] = [t(20), s(1), d(20), t(20), s(1), d(20), t(20), s(1), d(20)]
        let result = stats([input("x01", X01Config(startScore: 101, format: MatchFormat(legs: .firstTo(2))), darts)])
        #expect(result[0].x01.legsPlayed == 3 && result[0].x01.legsWon == 2)
        #expect(result[1].x01.legsPlayed == 3 && result[1].x01.legsWon == 1)
        #expect(result[1].legWinPercentage.map { abs($0 - 100.0 / 3) < 0.0001 } == true)
    }

    @Test func cricketMarkRoundsCountWholeVisits() {
        // Cut-throat, 3 players: a visit of T20 T19 (6 marks) counts once as a 6-mark round.
        let game = input("cricket", CricketConfig(cutThroat: true), players: [anna, erik, UUID()],
                         [t(20), t(19), .miss])
        let a = stats([game], type: .cricket)[0]
        #expect(a.cricket.markRounds[6] == 1)
        #expect(a.cricket.markRounds.reduce(0, +) == 1)
    }

    @Test func playOnDartsCountButOnlyFirstPlaceWins() {
        let sara = UUID()
        let game = input("x01", X01Config(startScore: 40), players: [anna, erik, sara], [d(20), d(20)])
        let result = stats([game], players: [anna, erik, sara])
        #expect(result.map(\.wins) == [1, 0, 0])
        #expect(result[1].x01.legsWon == 0, "Erik finished the leg for 2nd place: no won leg")
        #expect(result[1].threeDartAverage == 120)
    }
}

@Suite struct CombinationTests {
    @Test func orderIndependentByDefault() {
        let a = Combination([s(1), s(20), s(5)])
        let b = Combination([s(20), s(5), s(1)])
        #expect(a == b)
        #expect(a.label == "20 · 5 · 1")
        #expect(Combination([s(1), s(20), s(5)], exactOrder: true) != Combination([s(20), s(5), s(1)], exactOrder: true))
    }

    @Test func segmentsStayExact() {
        #expect(Combination([d(20)]) != Combination([s(20), s(20)]))
        #expect(Combination([t(19)]) != Combination([s(19)]))
        #expect(Combination([.miss, .bounceOut]).label == "B · 0")
        #expect(Combination([.bull]).score == 50)
        #expect(Combination([s(20), d(10)]).label == "D10 · 20", "Equal values: the higher multiplier first")
    }

    @Test func rankedAndByScore() {
        let darts: [Segment] = [.bull, .miss, .miss,            // A: Bull 0 0  -> visit "Bull · 0 · 0" = 50
                                .miss, .miss, .miss,            // E
                                s(20), s(20), s(10),            // A: 50
                                .miss, .miss, .miss,
                                s(10), s(20), s(20),            // A: 50 (same combination)
                                .miss, .miss, .miss]
        let analyses = StatsEngine.analyze([input("cricket", CricketConfig(roundLimit: nil), darts)])
        let combos = CombinationStats.calculate(playerID: anna, analyses: analyses, exactOrder: false)
        #expect(combos.visitCount == 3)
        #expect(combos.ranked.first?.combination.label == "20 · 20 · 10")
        #expect(combos.ranked.first?.count == 2)
        #expect(combos.scoreCounts[50] == 3)
        #expect(combos.combinations(withScore: 50).map(\.count) == [2, 1])
        #expect(combos.occurrences[Combination([s(20), s(20), s(10)])]?.count == 2)
        let exact = CombinationStats.calculate(playerID: anna, analyses: analyses, exactOrder: true)
        #expect(exact.ranked.count == 3)
    }
}
