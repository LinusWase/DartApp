import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple
private let miss = Segment.miss

private let anna = UUID()
private let erik = UUID()

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

private func day(_ n: Int, hour: Int = 12) -> Date {
    utc.date(from: DateComponents(year: 2026, month: 1, day: 1, hour: hour))!.addingTimeInterval(Double(n) * 86_400)
}

private func analysis<C: Encodable>(_ config: C, mode modeID: String = "x01", players: [UUID] = [anna],
                                    date: Date = day(0), _ darts: [Segment]) -> GameAnalysis {
    GameAnalysis.analyze(StatsGameInput(id: UUID(), modeID: modeID, configData: try! JSONEncoder().encode(config),
                                        playerIDs: players, date: date, darts: darts))!
}

private func visit(_ points: Int, phase: X01Phase = .scoring, darts: Int = 3, bust: Bool = false) -> X01VisitSummary {
    var segments = Visit()
    for _ in 0..<darts { segments.append(.miss) }
    return X01VisitSummary(setIndex: 0, legIndex: 0, startRemaining: 501, phase: phase, darts: segments, points: points,
                           isBust: bust, isCheckout: false, opponentOnFinish: false)
}

@Suite struct ProfilePeriodTests {
    @Test func todayComparesWithThePreviousSession() {
        let days = [0, 3, 7].map { utc.startOfDay(for: day($0)) }
        let ranges = ProfilePeriod.today.ranges(sessionDays: days, now: day(7, hour: 15), calendar: utc)
        #expect(ranges.current == utc.startOfDay(for: day(7))..<utc.startOfDay(for: day(8)))
        #expect(ranges.previous == utc.startOfDay(for: day(3))..<utc.startOfDay(for: day(4)))
        let noPrevious = ProfilePeriod.today.ranges(sessionDays: [], now: day(7), calendar: utc)
        #expect(noPrevious.previous == nil)
    }

    @Test func lastTenSessions() {
        let days = (0..<25).map { utc.startOfDay(for: day($0 * 2)) } // sessions every other day
        let ranges = ProfilePeriod.lastTenSessions.ranges(sessionDays: days, now: day(48, hour: 20), calendar: utc)
        #expect(ranges.current?.lowerBound == days[15])
        #expect(ranges.current?.upperBound == utc.startOfDay(for: day(49)))
        #expect(ranges.previous == days[5]..<days[15])
        let few = ProfilePeriod.lastTenSessions.ranges(sessionDays: Array(days.prefix(4)), now: day(48), calendar: utc)
        #expect(few.current?.lowerBound == days[0] && few.previous == nil)
    }

    @Test func last30DaysAndAllTime() {
        let now = day(100)
        let ranges = ProfilePeriod.last30Days.ranges(sessionDays: [], now: now, calendar: utc)
        #expect(ranges.current == now.addingTimeInterval(-30 * 86_400)..<now)
        #expect(ranges.previous == now.addingTimeInterval(-60 * 86_400)..<now.addingTimeInterval(-30 * 86_400))
        let all = ProfilePeriod.allTime.ranges(sessionDays: [], now: now, calendar: utc)
        #expect(all.current == nil && all.previous == nil)
    }

    @Test func trendNeedsTheGateInBothPeriods() throws {
        let trend = try #require(Trend(current: 52, previous: 48, currentSample: 90, previousSample: 120, gate: .trendX01Darts))
        #expect(trend.change == 4)
        #expect(Trend(current: 52, previous: 48, currentSample: 89, previousSample: 120, gate: .trendX01Darts) == nil)
        #expect(Trend(current: 52, previous: nil, currentSample: 90, previousSample: 90, gate: .trendX01Darts) == nil)
    }
}

@Suite struct ConsistencyTests {
    @Test func handComputedValues() throws {
        // 15 visits of 40 and 15 of 80: mean 60, SD 20, CV 0.333 (steady), quartiles 40 and 80.
        let visits = Array(repeating: visit(40), count: 15) + Array(repeating: visit(80), count: 15)
            + [visit(0, bust: true), visit(140, phase: .finish), visit(60, darts: 2), visit(0, phase: .notOpened)]
        let c = Consistency(visits: visits)
        #expect(c.visits == 30)
        #expect(c.mean == 60)
        #expect(c.standardDeviation == 20)
        let cv = try #require(c.coefficientOfVariation)
        #expect(abs(cv - 1.0 / 3) < 1e-12)
        #expect(c.lowerQuartile == 40 && c.upperQuartile == 80)
        #expect(c.label == .steady)
    }

    @Test func labels() {
        // Mean 50, SD 20 → CV 0.4 (variable). Mean 30, SD 30 → CV 1 (streaky).
        let variable = Array(repeating: visit(30), count: 15) + Array(repeating: visit(70), count: 15)
        #expect(Consistency(visits: variable).label == .variable)
        let streaky = Array(repeating: visit(0), count: 15) + Array(repeating: visit(60), count: 15)
        #expect(Consistency(visits: streaky).label == .streaky)
    }

    @Test func belowTheGateAndEmpty() {
        let c = Consistency(visits: Array(repeating: visit(60), count: 29))
        #expect(c.visits == 29 && c.mean == nil && c.label == nil && c.lowerQuartile == nil)
        let empty = Consistency(visits: [])
        #expect(empty.visits == 0 && empty.mean == nil)
        let zero = Consistency(visits: Array(repeating: visit(0), count: 30))
        #expect(zero.mean == 0 && zero.coefficientOfVariation == nil && zero.label == nil)
    }
}

@Suite struct BoardDataTests {
    @Test func countsSharesAndAccuracy() throws {
        // Shanghai, 2 rounds: round 1 → 1, T1, miss; round 2 → D2, 3, bounce-out.
        let game = analysis(ShanghaiConfig(rounds: 2), mode: "shanghai", [s(1), t(1), miss, d(2), s(3), .bounceOut])
        let stats = StatsEngine.playerStats([game], filter: StatsFilter(playerIDs: [anna]))[0]
        let board = BoardData(stats: stats, analyses: [game])
        #expect(board.boardHits == 4)
        #expect(board.count(.triple(1)) == 1)
        #expect(board.share(of: .single(1), mode: .hits) == 0.25)
        #expect(board.share(of: .double(2), mode: .doubles) == 1)
        #expect(board.share(of: .single(1), mode: .doubles) == nil)
        #expect(board.share(of: .triple(1), mode: .accuracy) == nil)
        #expect(board.numberAccuracy[1] == Proportion(successes: 2, attempts: 3))
        #expect(board.numberAccuracy[2] == Proportion(successes: 1, attempts: 3))
        #expect(board.ringAccuracy.isEmpty, "Shanghai does not know the ring")
    }

    @Test func emptyBoard() {
        let board = BoardData(stats: PlayerStats(playerID: anna), analyses: [])
        #expect(board.boardHits == 0)
        #expect(board.share(of: .single(20), mode: .hits) == nil)
        #expect(board.numberAccuracy.isEmpty)
    }

    @Test func klockanDoublesOnlyKnowsTheRing() {
        let game = analysis(KlockanConfig(variant: .doublesOnly), mode: "klockan", [s(1), d(1), d(2)])
        let board = BoardData(stats: PlayerStats(playerID: anna), analyses: [game])
        #expect(board.ringAccuracy[Target(number: 1, ring: .double)] == Proportion(successes: 1, attempts: 2))
        #expect(board.numberAccuracy[1] == Proportion(successes: 2, attempts: 2))
    }
}

@Suite struct HotColdZoneTests {
    /// Games at a one-dart finish of D`n`: `hits` games with one hit, and the misses in visits of 3 darts.
    private func finishDarts(_ n: Int, hits: Int, misses: Int) -> [GameAnalysis] {
        let config = X01Config(startScore: 2 * n)
        let missVisits = stride(from: 0, to: misses, by: 3).map { Array(repeating: miss, count: min(3, misses - $0)) }
        return (0..<hits).map { _ in analysis(config, [d(n)]) } + missVisits.map { analysis(config, $0) }
    }

    @Test func strongAndWeakDoubles() {
        // D16 30/60 (50 %) against the others 40/229 (17 %): strong. D10 2/60 (3 %): weak.
        // D8 15/60 (25 %): unclear. D20 10/49: below the gate.
        let games = finishDarts(16, hits: 30, misses: 30) + finishDarts(10, hits: 2, misses: 58)
            + finishDarts(8, hits: 15, misses: 45) + finishDarts(20, hits: 10, misses: 39)
            + finishDarts(18, hits: 13, misses: 47)
        let zones = HotColdZones(playerID: anna, analyses: games)
        #expect(zones.doubles.map(\.label) == ["D16", "D10"])
        #expect(zones.doubles.map(\.kind) == [.strong, .weak])
        #expect(zones.doubles[0].others == Proportion(successes: 40, attempts: 229))
        #expect(zones.largestDoubleSample == 60)
    }

    @Test func noDataGivesNoZones() {
        let zones = HotColdZones(playerID: anna, analyses: [])
        #expect(zones.doubles.isEmpty && zones.checkoutRanges.isEmpty && zones.scoringNumbers.isEmpty)
        #expect(zones.scoringDarts == 0 && zones.largestDoubleSample == 0)
    }

    @Test func checkoutRangesAndScoringNumbers() throws {
        // 34 legs of 41 Double Out finished in 1 visit (1 D20); every leg is one opportunity in 41–60.
        var games: [GameAnalysis] = []
        for _ in 0..<60 {
            games.append(analysis(X01Config(startScore: 41), [s(1), d(20)]))
        }
        // 60 opportunities at 32 (2–40) that fail: three misses in 1 visit of a 1-player game.
        for _ in 0..<60 {
            games.append(analysis(X01Config(startScore: 32), [miss, miss, miss]))
        }
        let zones = HotColdZones(playerID: anna, analyses: games)
        #expect(zones.checkoutRanges.map(\.label) == ["41–60", "2–40"])
        #expect(zones.checkoutRanges[0].proportion == Proportion(successes: 60, attempts: 60))
        #expect(zones.checkoutRanges[1].kind == .weak)
        #expect(zones.scoringDarts == 0, "No visit starts above 170")

        let straight = (0..<60).map { _ in analysis(X01Config(startScore: 41, outRule: .straight), [s(1), s(20), s(20)]) }
        let noRanges = HotColdZones(playerID: anna, analyses: straight)
        #expect(noRanges.checkoutRanges.isEmpty, "Straight Out has no checkout opportunities")
    }

    @Test func scoringNumbersNeedTheGate() {
        // 501: 34 visits of T20 1 5 = 102 darts in the scoring phase (start of visit > 170 until 501 − 4×78 = 189 …).
        let darts = (0..<4).flatMap { _ in [t(20), s(1), s(5)] } // 4 visits, all start above 170
        let few = analysis(X01Config(startScore: 501), darts)
        let zonesFew = HotColdZones(playerID: anna, analyses: [few])
        #expect(zonesFew.scoringDarts == 12 && zonesFew.scoringNumbers.isEmpty)

        let many = (0..<9).map { _ in analysis(X01Config(startScore: 501), darts) }
        let zones = HotColdZones(playerID: anna, analyses: many)
        #expect(zones.scoringDarts == 108)
        #expect(zones.scoringNumbers.map(\.number) == [20, 5, 1], "Equal shares: the higher number first")
        #expect(abs(zones.scoringNumbers[0].share - 1.0 / 3) < 1e-12)
    }

    @Test func assumedAccuracy() throws {
        let game = analysis(X01Config(startScore: 501), [t(20), s(20), s(1), t(20), t(5), miss])
        let a = try #require(AssumedAccuracy(target: .triple(20), playerID: anna, analyses: [game]))
        #expect(a.segment == Proportion(successes: 2, attempts: 6))
        #expect(a.number == Proportion(successes: 3, attempts: 6))
        #expect(AssumedAccuracy(target: .miss, playerID: anna, analyses: [game]) == nil)
    }
}

@Suite struct RecordTests {
    private func x01(_ darts: [Segment], start: Int = 501, date: Date) -> GameAnalysis {
        analysis(X01Config(startScore: start), date: date, darts)
    }

    @Test func firstGameSetsValuesWithoutEvents() {
        let records = PersonalRecords.detect(playerID: anna, analyses: [x01(Array(repeating: s(19), count: 9), date: day(0))],
                                             calendar: utc)
        #expect(records.events.isEmpty)
        #expect(PersonalRecords.detect(playerID: anna, analyses: [], calendar: utc).events.isEmpty)
    }

    @Test func gameAverageAndHighestVisit() throws {
        let games = [
            x01(Array(repeating: s(19), count: 9), date: day(0)),          // 57 average, 57 visits
            x01(Array(repeating: s(20), count: 9), date: day(0, hour: 13)), // 60: record
            x01(Array(repeating: s(20), count: 9), date: day(1)),           // 60 again: a tie is not a record
            x01(Array(repeating: s(20), count: 8), date: day(2)),           // 8 darts: below the game gate
        ]
        let records = PersonalRecords.detect(playerID: anna, analyses: games, calendar: utc)
        let averages = records.events.filter { $0.kind == .gameAverage }
        #expect(averages.count == 1)
        #expect(averages[0].value == 60 && averages[0].previous == 57 && averages[0].gameID == games[1].gameID)
        #expect(averages[0].startScore == 501)
        let visits = records.events.filter { $0.kind == .highestVisit }
        #expect(visits.map(\.value) == [60])
        #expect(records.events(in: games[1].gameID).map(\.kind).contains(.gameAverage))
    }

    @Test func bestLegIsPerStartScore() {
        let games = [
            x01([t(20), s(1), d(20)], start: 101, date: day(0)),       // 101 in 3 darts
            x01([s(1), d(20)], start: 41, date: day(1)),               // 41 in 2 darts: another start score, no event
            x01([t(20), s(1), miss, d(20)], start: 101, date: day(2)), // 4 darts: not better
            x01([s(1), d(20)], start: 41, date: day(3)),               // 2 darts again: tie
        ]
        let records = PersonalRecords.detect(playerID: anna, analyses: games, calendar: utc)
        #expect(records.events.filter { $0.kind == .bestLeg }.isEmpty)
        // The current bests keep the first values; the tie does not replace the earlier game.
        let best = records.current.filter { $0.kind == .bestLeg }
        #expect(best.map(\.startScore) == [41, 101] && best.map(\.value) == [2, 3])
        #expect(best.allSatisfy { $0.previous == nil } && best[0].gameID == games[1].gameID)
    }

    @Test func currentHasFirstValuesAndTheLastSession() {
        let first = x01(Array(repeating: s(1), count: 30), start: 901, date: day(0))
        let records = PersonalRecords.detect(playerID: anna, analyses: [first], calendar: utc)
        #expect(records.events.isEmpty, "First values are no events")
        let session = records.current.first { $0.kind == .sessionAverage }
        #expect(session?.value == 3 && session?.previous == nil && session?.gameID == first.gameID)
        #expect(records.current.first { $0.kind == .highestVisit }?.value == 3)
        #expect(!records.current.contains { $0.kind == .session180s }, "A count of 0 is no value")
    }

    @Test func firstTimeAchievements() throws {
        let games = [
            x01([t(20), t(20), t(20)], date: day(0)),
            x01([t(20), t(20), t(20)], date: day(1)),
            x01([t(20), s(1), d(20)], start: 101, date: day(2)),
        ]
        let records = PersonalRecords.detect(playerID: anna, analyses: games, calendar: utc)
        let first180 = records.events.filter { $0.kind == .first180 }
        #expect(first180.count == 1 && first180[0].gameID == games[0].gameID)
        let first100 = records.events.filter { $0.kind == .first100Checkout }
        #expect(first100.map(\.value) == [101])
        // Each achievement happens one time: the first game.
        #expect(Set(records.events.filter(\.kind.isFirstTime).map(\.kind)).count
                == records.events.filter(\.kind.isFirstTime).count)
        #expect(records.events.first { $0.kind == .first140Visit }?.gameID == games[0].gameID)
    }

    @Test func milestoneAchievements() throws {
        // A nine-darter at 501: T20 T20 T20, T20 T20 T20, T20 T19 D12.
        let nine = x01([t(20), t(20), t(20), t(20), t(20), t(20), t(20), t(19), d(12)], date: day(0))
        // 170 at 170: T20 T20 Bull. 50 at 50: Bull.
        let big = x01([t(20), t(20), .bull], start: 170, date: day(1))
        let records = PersonalRecords.detect(playerID: anna, analyses: [nine, big], calendar: utc)
        func game(_ kind: RecordKind) -> UUID? { records.events.first { $0.kind == kind }?.gameID }
        #expect(game(.nineDarter) == nine.gameID && game(.firstLeg15) == nine.gameID)
        #expect(game(.firstAverage100) == nine.gameID, "501 in 9 darts is a 167 average")
        #expect(game(.first170Checkout) == big.gameID && game(.firstBullCheckout) == big.gameID)
        #expect(records.events.first { $0.kind == .firstBullCheckout }?.value == 170)
        #expect(game(.firstWin) == nil, "A game alone is no win")

        // A leg at another start score is no 501 leg; a win needs an opponent.
        let short = analysis(X01Config(startScore: 41), players: [anna, erik], date: day(2), [s(1), d(20)])
        let other = PersonalRecords.detect(playerID: anna, analyses: [short], calendar: utc)
        #expect(other.events.map(\.kind) == [.firstWin])
        #expect(PersonalRecords.detect(playerID: erik, analyses: [short], calendar: utc).events.isEmpty)
    }

    @Test func sessionRecords() throws {
        // Day 0: 2 visits of 180 (6 darts) and 24 darts of s(20) → 30 darts, 840 points, average 84; two 180s.
        // Day 1: 30 darts of s(20) → 60 average: no record. Day 2: three 180s in the second game → record 3.
        let day0 = [x01([t(20), t(20), t(20), t(20), t(20), t(20)], date: day(0)),
                    x01(Array(repeating: s(20), count: 24), date: day(0, hour: 13))]
        let day1 = [x01(Array(repeating: s(20), count: 30), date: day(1))]
        let day2 = [x01([t(20), t(20), t(20)], date: day(2)),
                    x01([t(20), t(20), t(20), t(20), t(20), t(20)], date: day(2, hour: 13))]
        let records = PersonalRecords.detect(playerID: anna, analyses: day0 + day1 + day2, calendar: utc)
        #expect(records.events.filter { $0.kind == .sessionAverage }.isEmpty, "84 is still the best session")
        let most180 = records.events.filter { $0.kind == .session180s }
        #expect(most180.map(\.value) == [3])
        #expect(most180[0].previous == 2 && most180[0].gameID == day2[1].gameID)
    }

    @Test func doubleStreakContinuesOverGames() throws {
        // Game 1: D20 at 40 (run 1, the first value). Game 2: a miss at 40, then D20 (run 1).
        // Game 3 (first to 2 legs): D20, D20 → run 3 over games 2 and 3: a record, previous 1.
        let games = [
            x01([d(20)], start: 40, date: day(0)),
            x01([miss, d(20)], start: 40, date: day(1)),
            analysis(X01Config(startScore: 40, format: MatchFormat(legs: .firstTo(2))), date: day(2), [d(20), d(20)]),
        ]
        let records = PersonalRecords.detect(playerID: anna, analyses: games, calendar: utc)
        let doubles = records.events.filter { $0.kind == .doubleStreak }
        #expect(doubles.map(\.value) == [3])
        #expect(doubles.first?.previous == 1 && doubles.first?.gameID == games[2].gameID)
        #expect(!records.events.contains { $0.kind == .legStreak }, "Legs alone do not count")
    }

    @Test func legStreakNeedsAnOpponent() throws {
        // 41 Double Out, Anna against Erik. Anna wins 2 games (run 1 is the first value, run 2 a record),
        // Erik wins 1, then Anna wins 3 (run 3: a record, previous 2). The solo game does not count.
        let annaWins = [s(1), d(20)]
        let erikWins = [miss, miss, miss, s(1), d(20)]
        let order = [annaWins, annaWins, erikWins, annaWins, annaWins, annaWins]
        let games = order.enumerated().map { i, darts in
            analysis(X01Config(startScore: 41), players: [anna, erik], date: day(i), darts)
        }
        let solo = analysis(X01Config(startScore: 41), date: day(10), annaWins)
        let records = PersonalRecords.detect(playerID: anna, analyses: games + [solo], calendar: utc)
        let legs = records.events.filter { $0.kind == .legStreak }
        #expect(legs.map(\.value) == [2, 3])
        #expect(legs.last?.previous == 2 && legs.last?.gameID == games[5].gameID)
    }

    @Test func sessionRecordsNeedAnEarlierValueAndTheGate() {
        let games = [
            x01(Array(repeating: s(20), count: 30), start: 901, date: day(0)),                    // average 60
            x01(Array(repeating: s(20), count: 27) + [t(20), t(20), t(20)], start: 901, date: day(1)), // 72, one 100+
            x01(Array(repeating: [t(20), t(20), s(20)], count: 2).flatMap { $0 }
                + Array(repeating: s(20), count: 24), start: 901, date: day(2)),                 // 76, two 100+
            x01([t(20), t(20), t(20)], start: 901, date: day(3)),                                // 3 darts: below the gate
        ]
        let records = PersonalRecords.detect(playerID: anna, analyses: games, calendar: utc)
        let averages = records.events.filter { $0.kind == .sessionAverage }
        #expect(averages.map(\.value) == [72, 76] && averages.map(\.previous) == [60, 72])
        #expect(records.events.filter { $0.kind == .session100s }.map(\.value) == [2],
                "Day 0 has no 100+ visit: day 1 only sets the value")
        #expect(!records.events.contains { $0.kind == .sessionAverage && $0.gameID == games[3].gameID })
    }

    @Test func newRecordsOfOneGame() {
        let first = analysis(X01Config(startScore: 501), players: [anna, erik], date: day(0),
                             [s(20), s(20), s(20), s(1), s(1), s(1)])
        let second = analysis(X01Config(startScore: 501), players: [anna, erik], date: day(1),
                              [t(20), t(20), s(20), s(1), s(1), s(1)])
        // The history can contain the game itself (the store loaded it already) and later games are ignored.
        let later = analysis(X01Config(startScore: 501), players: [anna], date: day(2), [t(20), t(20), t(20)])
        let records = PersonalRecords.newRecords(in: second, history: [first, second, later], calendar: utc)
        let annaRecords = records[anna]?.filter { !$0.kind.isFirstTime }
        #expect(annaRecords?.map(\.kind) == [.highestVisit] && annaRecords?.first?.value == 140)
        #expect(records[anna]?.filter(\.kind.isFirstTime).map(\.kind) == [.first100Visit, .first140Visit])
        #expect(records[erik] == nil, "Erik threw 3 again: no record")
        let shanghai = analysis(ShanghaiConfig(rounds: 1), mode: "shanghai", date: day(3), [s(1), s(1), s(1)])
        #expect(PersonalRecords.newRecords(in: shanghai, history: [first], calendar: utc).isEmpty)
    }

    @Test func otherModesAndOtherPlayersDoNotCount() {
        let games = [
            x01(Array(repeating: s(19), count: 9), date: day(0)),
            analysis(ShanghaiConfig(rounds: 7), mode: "shanghai", date: day(1), Array(repeating: t(1), count: 3)),
            analysis(X01Config(startScore: 501), players: [erik], date: day(2), Array(repeating: t(20), count: 9)),
        ]
        #expect(PersonalRecords.detect(playerID: anna, analyses: games, calendar: utc).events.isEmpty)
    }
}

@Suite struct PlayerProfileReportTests {
    @Test func knownDoublesComeFromKlockan() {
        // Doubles only: 60 misses at D1, then D1, then D2...D20 with the first dart each.
        let darts = Array(repeating: miss, count: 60) + (1...20).map { d($0) }
        let game = analysis(KlockanConfig(variant: .doublesOnly), mode: "klockan", date: day(0), darts)
        let report = PlayerProfileReport.calculate(analyses: [game], playerID: anna, period: .allTime, now: day(1),
                                                   calendar: utc)
        #expect(report.zones.knownDoubles.map(\.label) == ["D1"])
        #expect(report.zones.knownDoubles.first?.kind == .weak)
    }

    @Test func checkoutTrendNeedsDartsAtAFinish() {
        // 141 double out: 87 misses, then T20 T11 8 (40 left), then D20. One dart at a finish.
        let scoring = Array(repeating: miss, count: 87) + [t(20), t(11), s(8)]
        let before = analysis(X01Config(startScore: 141), date: day(0), scoring + [miss, d(20)])
        let now = analysis(X01Config(startScore: 141), date: day(5), scoring + [d(20)])
        let report = PlayerProfileReport.calculate(analyses: [before, now], playerID: anna, period: .today,
                                                   now: day(5, hour: 18), calendar: utc)
        #expect(report.x01.checkoutPercentage == 100 && report.previousX01?.checkoutPercentage == 50)
        #expect(report.averageTrend != nil, "Both periods have 90 darts")
        #expect(report.checkoutTrend == nil, "1 and 2 darts at a finish are below the gate")
    }

    @Test func periodLegacyAndAssumedTarget() throws {
        let games = [
            analysis(X01Config(startScore: 501), date: day(0), Array(repeating: s(20), count: 9)),
            analysis(X01Config(startScore: 501), date: day(5), [t(20), s(20), s(1), t(20), t(5), miss]),
            analysis(ShanghaiConfig(rounds: 1), mode: "shanghai", date: day(5, hour: 13), [s(1), t(1), miss]),
        ]
        let today = PlayerProfileReport.calculate(analyses: games, playerID: anna, period: .today, now: day(5, hour: 18),
                                                  calendar: utc, legacy: LegacyStatsTests.sample,
                                                  usualTarget: .triple(20))
        #expect(today.games == 2)
        #expect(today.x01.darts == 6 && !today.x01.includesLegacy, "Legacy only for all time")
        #expect(today.previousX01?.darts == 9)
        #expect(today.averageTrend == nil, "Below the trend gate")
        #expect(today.board.count(.triple(1)) == 1, "The board has all modes")
        #expect(today.board.numberAccuracy[1] == Proportion(successes: 2, attempts: 3))
        #expect(today.assumed?.segment == Proportion(successes: 2, attempts: 6))
        // The first game sets the values (game average 60, highest visit 60). The second has a visit of 81
        // (T20 20 1): a record. Its average does not count (fewer than 9 darts).
        let todayRecords = today.records.filter { !$0.kind.isFirstTime }
        #expect(todayRecords.map(\.kind) == [.gameAverage, .highestVisit])
        #expect(todayRecords.last?.value == 81 && todayRecords.last?.previous == 60)

        let all = PlayerProfileReport.calculate(analyses: games, playerID: anna, period: .allTime, now: day(5),
                                                calendar: utc, legacy: LegacyStatsTests.sample)
        #expect(all.x01.includesLegacy && all.x01.darts == 915)
        #expect(all.previousX01 == nil && all.averageTrend == nil)
        #expect(all.board.count(.triple(20)) == 72 + 2, "Legacy segment counts are part of all time")
        #expect(all.assumed == nil)

        let empty = PlayerProfileReport.calculate(analyses: [], playerID: anna, period: .last30Days, now: day(5),
                                                  calendar: utc)
        #expect(empty.games == 0 && empty.x01.darts == 0 && empty.x01.threeDartAverage == nil)
        #expect(empty.consistency.visits == 0 && empty.board.boardHits == 0 && empty.records.isEmpty)
    }
}
