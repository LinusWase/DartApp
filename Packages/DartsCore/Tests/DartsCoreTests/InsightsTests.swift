import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple
private let miss = Segment.miss

private let anna = UUID()

private let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC")!
    return calendar
}()

/// Day 0 is 2025-01-01 (UTC); a game is at noon of its day.
private func date(day: Int) -> Date { Date(timeIntervalSince1970: 1_735_689_600 + Double(day) * 86_400 + 43_200) }

private func game<C: Encodable>(_ config: C, mode: String = "x01", day: Int = 0, _ darts: [Segment]) -> GameAnalysis {
    GameAnalysis.analyze(StatsGameInput(id: UUID(), modeID: mode, configData: try! JSONEncoder().encode(config),
                                        playerIDs: [anna], date: date(day: day), darts: darts))!
}

private func x01(_ start: Int, day: Int = 0, _ darts: [Segment]) -> GameAnalysis {
    game(X01Config(startScore: start), day: day, darts)
}

private func times(_ visit: [Segment], _ count: Int) -> [Segment] { Array(repeating: visit, count: count).flatMap { $0 } }

private func repeated(_ count: Int, _ make: () -> GameAnalysis) -> [GameAnalysis] { (0..<count).map { _ in make() } }

/// Persona "weak D20": D20 hits 1 of 3, D16 hits every time.
private func weakD20(_ scale: Int = 1) -> [GameAnalysis] {
    repeated(30 * scale) { x01(40, [miss, miss, d(20)]) } + repeated(60 * scale) { x01(32, [d(16)]) }
}

/// Persona "weak 41–60": never finishes from 56, always from 40.
private let weakMid = repeated(60) { x01(56, [s(16), miss, miss, d(20)]) }

/// Persona "slow start": 3 points in the first 3 visits of each leg, then 60.
private let slowStarter = repeated(10) { x01(1001, times([s(1), s(1), s(1)], 3) + times([s(20), s(20), s(20)], 10)) }

/// Persona "weak first dart": 1 with dart 1, 20 with darts 2 and 3.
private let weakFirstDart = repeated(4) { x01(1001, times([s(1), s(20), s(20)], 17)) }

@Suite struct InsightsTests {
    @Test func personasGetDifferentAdvice() {
        func kinds(_ games: [GameAnalysis]) -> [Insight.Kind] {
            Insights.profile(playerID: anna, analyses: games, range: nil).map(\.kind)
        }
        #expect(kinds(weakD20()) == [.weakDouble])
        #expect(kinds(weakMid) == [.weakFinish41to60])
        #expect(kinds(slowStarter).first == .slowStart)
        #expect(kinds(weakFirstDart) == [.firstDart])
    }

    @Test func weakDoubleNumbersAndImpact() throws {
        let insight = try #require(Insights.profile(playerID: anna, analyses: weakD20(), range: nil).first)
        #expect(insight.subject == "D20" && insight.sample == 90 && insight.referenceSample == 60)
        #expect(abs(insight.value - 1.0 / 3) < 1e-9 && insight.reference == 1)
        // 90 attempts × (1 − (1/3) ÷ 1) = 60 darts lost in 90 legs: 6.67 per 10 legs.
        #expect(abs(insight.impact - 60.0 * 10 / 90) < 1e-9)
        #expect(insight.confidence != nil && insight.gate == .strengthWeakness)
    }

    @Test func slowStartImpact() throws {
        let insight = try #require(Insights.profile(playerID: anna, analyses: slowStarter, range: nil).first)
        // First 9: 3 points a visit; later: 60. 10 legs × 9 darts × (20 − 1) ppd ÷ ppd.
        let ppd = Double(10 * (9 + 600)) / Double(10 * 39)
        #expect(insight.value == 3 && insight.reference == 60 && insight.sample == 30 && insight.referenceSample == 100)
        #expect(abs(insight.impact - 10 * 9 * 19 / ppd * 10 / 10) < 1e-9)
        #expect(insight.confidence == .high)
    }

    @Test func belowTheGateNoClaim() {
        // 15 + 30 attempts: below G-SW (50) for D20.
        let small = repeated(5) { x01(40, [miss, miss, d(20)]) } + repeated(30) { x01(32, [d(16)]) }
        #expect(Insights.profile(playerID: anna, analyses: small, range: nil).isEmpty)
        #expect(Insights.profile(playerID: anna, analyses: Array(slowStarter.prefix(9)), range: nil)
            .allSatisfy { $0.kind != .slowStart }, "27 first visits: below G-VIS")
        #expect(Insights.profile(playerID: anna, analyses: [], range: nil).isEmpty)
    }

    @Test func checkoutDropComparesWithTheEarlierPeriod() {
        let before = repeated(20) { x01(40, day: 10, [d(20)]) }
        let now = repeated(20) { x01(40, day: 100, [miss, miss, miss, d(20)]) }
        let range = date(day: 95)..<date(day: 105)
        let insights = Insights.profile(playerID: anna, analyses: before + now, range: range, calendar: utc)
        #expect(insights.map(\.kind) == [.checkoutDrop])
        #expect(insights.first?.value == 0.5 && insights.first?.reference == 1)
        // 40 opportunities × (1 − 0.5) × 3 = 60 darts lost in 20 legs.
        #expect(insights.first?.impact == 30)
        #expect(Insights.profile(playerID: anna, analyses: before + now, range: nil, calendar: utc)
            .allSatisfy { $0.kind != .checkoutDrop }, "All time has no earlier period")
        let tooOld = repeated(20) { x01(40, day: 0, [d(20)]) }
        #expect(Insights.profile(playerID: anna, analyses: tooOld + now, range: range, calendar: utc).isEmpty,
                "Games more than 90 days before the period do not count")
    }

    @Test func atMostThreeAndConsistencyOnlyAsFiller() {
        func insight(_ kind: Insight.Kind, _ impact: Double) -> Insight {
            Insight(kind: kind, value: 0, reference: 0, sample: 0, referenceSample: 0, gate: .visits, confidence: nil,
                    impact: impact)
        }
        let four = [insight(.firstDart, 5), insight(.weakDouble, 4), insight(.slowStart, 3), insight(.inconsistent, 0)]
        #expect(Insights.limit(four).map(\.kind) == [.firstDart, .weakDouble, .slowStart])
        let two = [insight(.firstDart, 5), insight(.inconsistent, 0)]
        #expect(Insights.limit(two).map(\.kind) == [.firstDart, .inconsistent])
    }

    @Test func noWeaknessUsesOtherModes() {
        let shanghai = repeated(20) { game(ShanghaiConfig(rounds: 7), mode: "shanghai", times([miss, miss, miss], 7)) }
        #expect(Insights.profile(playerID: anna, analyses: shanghai, range: nil).isEmpty)
    }
}

/// A session of 10 visits (30 darts) of the same visit, on a day. From 1101 all 10 visits are scoring visits.
private func session(day: Int, _ visit: [Segment]) -> GameAnalysis { x01(1101, day: day, times(visit, 10)) }
private let sixty = [s(20), s(20), s(20)], ninety = [t(20), s(15), s(15)], fifty = [s(20), s(20), s(10)]
private let eighty = [t(20), s(10), s(10)], hundred = [t(20), s(20), s(20)]

@Suite struct SessionInsightsTests {
    private func insights(_ games: [GameAnalysis], day: Int) -> [Insight] {
        Insights.session(playerID: anna, day: date(day: day), analyses: games, calendar: utc)
    }

    @Test func bestAverageInThirtyDays() {
        let games = [session(day: 0, sixty), session(day: 1, ninety), session(day: 2, eighty)]
        #expect(insights(games, day: 0).allSatisfy { $0.kind != .bestAverage }, "No earlier session to compare")
        let best = insights(games, day: 1).first { $0.kind == .bestAverage }
        #expect(best?.value == 90 && best?.reference == 60 && best?.referenceSample == 1 && best?.sample == 30)
        #expect(insights(games, day: 2).allSatisfy { $0.kind != .bestAverage })
        #expect(insights(games, day: 5).isEmpty, "No session on that day")
    }

    @Test func rotationNeedsABetterValue() {
        // Day 1: 90 is the best (vs 60). Day 36: 80 is the best in 30 days (vs 50), but the same type passed
        // 3 sessions before with 90.
        let games = [session(day: 0, sixty), session(day: 1, ninety), session(day: 35, fifty), session(day: 36, eighty)]
        let sessions = Sessions.sessions(of: anna, in: games, calendar: utc)
        #expect(Insights.sessionCandidates(playerID: anna, sessions: sessions, index: 3, calendar: utc)
            .contains { $0.kind == .bestAverage })
        #expect(insights(games, day: 36).allSatisfy { $0.kind != .bestAverage })
        // 100 is better than 90: it shows again.
        let better = Array(games.prefix(3)) + [session(day: 36, hundred)]
        #expect(insights(better, day: 36).contains { $0.kind == .bestAverage })
        // Deterministic: the same input gives the same result.
        #expect(insights(games, day: 36) == insights(games, day: 36))
    }

    @Test func scoringUpAndDownNeedClearDifferences() {
        // 30 visits of 60 before, then a session of 30 visits of 100 (and the reverse).
        let before = (0..<3).map { session(day: $0, sixty) }
        let up = before + (0..<3).map { _ in session(day: 10, hundred) }
        let kinds = insights(up, day: 10).map(\.kind)
        #expect(kinds.contains(.scoringUp) && kinds.first == .bestAverage, "BEST before UP")
        let down = before + (0..<3).map { _ in session(day: 10, fifty) }
        #expect(insights(down, day: 10).map(\.kind).contains(.scoringDown))
        // 10 visits in the session: below G-VIS.
        #expect(insights(before + [session(day: 10, hundred)], day: 10).allSatisfy { $0.kind != .scoringUp })
    }

    @Test func doublesDownAgainstThePreviousThirtyDays() {
        let before = repeated(30) { x01(40, day: 1, [d(20)]) }
        let today = repeated(4) { x01(40, day: 5, [miss, miss, miss, d(20)]) }
        let result = insights(before + today, day: 5)
        let insight = result.first { $0.kind == .doublesDown }
        #expect(insight?.sample == 16 && insight?.value == 0.25 && insight?.reference == 1)
        #expect(result.count <= Insights.maximum)
    }
}

@Suite struct AimingAdviceTests {
    private func advice(_ games: [GameAnalysis], usual: Segment? = nil) -> AimingAdvice {
        AimingAdvice(playerID: anna, zones: HotColdZones(playerID: anna, analyses: games), analyses: games,
                     usualTarget: usual)
    }

    @Test func bestDoubleFromTheFinishDoubles() {
        let result = advice(weakD20())
        #expect(result.bestDouble?.label == "D16" && result.bestDoubleLevel == .suggested)
        #expect(advice(Array(weakD20().prefix(20))).bestDouble == nil, "Below G-SW")
    }

    @Test func knownDriftAndNumberComparison() throws {
        // Shanghai, 20 rounds: round 19 always hits 19; round 20 always hits 1 (right of 20).
        let darts = times([miss, miss, miss], 18) + [s(19), s(19), s(19), s(1), s(1), s(1)]
        let games = repeated(15) { game(ShanghaiConfig(rounds: 20), mode: "shanghai", darts) }
        let result = advice(games)
        let drift = try #require(result.drifts.first)
        #expect(drift.number == 20 && drift.level == .known && drift.isRight && drift.mostHit == 1)
        #expect(drift.right == Proportion(successes: 45, attempts: 45) && drift.leftNumber == 5)
        #expect(result.numbers?.better == "19" && result.numbers?.betterAccuracy.rate == 1)
        #expect(result.rings == nil, "Shanghai has no known ring")
        #expect(advice(Array(games.prefix(9))).drifts.isEmpty, "27 neighbour hits: below the gate")
    }

    @Test func assumedDriftUsesTheUsualTarget() throws {
        // Aiming at T20 (assumed): two darts at 5 (left), one at 1 (right).
        let games = repeated(2) { x01(1001, times([s(5), s(5), s(1)], 20)) }
        let drift = try #require(advice(games, usual: t(20)).drifts.first)
        #expect(drift.level == .assumed && drift.assumedTarget == t(20) && !drift.isRight && drift.mostHit == 5)
        #expect(drift.leftHits == 80 && drift.right.attempts == 120)
        #expect(advice(games).drifts.isEmpty, "No usual target: no assumed drift")
        #expect(advice(games, usual: .bull).drifts.isEmpty, "The bull has no neighbours")
    }

    @Test func neighbours() {
        #expect(AimingAdvice.neighbours(of: 20) == (5, 1))
        #expect(AimingAdvice.neighbours(of: 5) == (12, 20))
        #expect(AimingAdvice.neighbours(of: 3) == (17, 19))
    }
}

@Suite struct SessionSummaryTests {
    @Test func summaryOfOneDay() throws {
        let erik = UUID()
        let both = GameAnalysis.analyze(StatsGameInput(
            id: UUID(), modeID: "x01", configData: try JSONEncoder().encode(X01Config(startScore: 101)),
            playerIDs: [erik, anna], date: date(day: 1), darts: [.triple(20), .single(1), .double(20)]))!
        let games = [session(day: 0, sixty), both, session(day: 1, ninety), session(day: 2, fifty)]
        let summaries = SessionSummary.calculate(day: date(day: 1), analyses: games, calendar: utc)
        #expect(summaries.map(\.playerID) == [erik, anna], "Order of the first game")
        let annas = try #require(summaries.last)
        #expect(annas.games == 2 && annas.x01.darts == 30 && annas.x01.threeDartAverage == 90)
        #expect(annas.insights.contains { $0.kind == .bestAverage })
        #expect(annas.records.allSatisfy { utc.isDate($0.date, inSameDayAs: date(day: 1)) })
        #expect(annas.records.contains { $0.kind == .sessionAverage })
        #expect(summaries[0].x01.x01.legsWon == 1 && summaries[0].insights.isEmpty)
        #expect(SessionSummary.calculate(day: date(day: 9), analyses: games, calendar: utc).isEmpty)
    }

    @Test func resultScreenInsightsIncludeTheNewGame() {
        let history = [session(day: 0, sixty)]
        let game = session(day: 1, ninety)
        let result = Insights.session(after: game, history: history, calendar: utc)
        #expect(result[anna]?.first?.kind == .bestAverage)
        #expect(Insights.session(after: game, history: history + [game], calendar: utc) == result,
                "The same result when the history already has the game")
    }
}

@Suite struct InsightsGapTests {
    @Test func aShortBustCountsAsACompleteVisit() {
        // 40 left: T20 busts after 1 dart. Then D20 finishes with 1 dart (not complete, not a bust).
        let stats = AdvancedStats(playerID: anna, analyses: [x01(40, [t(20), d(20)])])
        #expect(stats.completeVisits == 1 && stats.visits100 == 0 && stats.rate100 == 0)
    }

    @Test func finishDropAgainstTheEarlierPeriod() {
        let before = repeated(20) { x01(40, day: 10, [d(20)]) }
        // Now: 3 missed visits on the finish, then D20: the stage of 3 visits is not converted.
        let now = repeated(20) { x01(40, day: 100, times([miss, miss, miss], 3) + [d(20)]) }
        let insights = Insights.profile(playerID: anna, analyses: before + now, range: date(day: 95)..<date(day: 105),
                                        calendar: utc)
        let drop = insights.first { $0.kind == .finishDrop }
        #expect(drop?.value == 0 && drop?.reference == 1 && drop?.sample == 20)
        // 20 stages × (1 − 0) × 3 = 60 darts lost in 20 legs.
        #expect(drop?.impact == 30)
    }

    @Test func doublesUpAgainstThePreviousThirtyDays() {
        let before = repeated(30) { x01(40, day: 1, [miss, miss, miss, d(20)]) }
        let today = repeated(12) { x01(40, day: 5, [d(20)]) }
        let insight = Insights.session(playerID: anna, day: date(day: 5), analyses: before + today, calendar: utc)
            .first { $0.kind == .doublesUp }
        #expect(insight?.value == 1 && insight?.reference == 0.25 && insight?.sample == 12)
        // 9 attempts today: below the gate of 10.
        let few = Array(today.prefix(9))
        #expect(Insights.session(playerID: anna, day: date(day: 5), analyses: before + few, calendar: utc)
            .allSatisfy { $0.kind != .doublesUp })
    }

    @Test func bestDoubleFromKnownDoubles() {
        // Klockan "Doubles only": D1 hits, then two misses at D2 in each game.
        let games = repeated(50) {
            game(KlockanConfig(variant: .doublesOnly), mode: "klockan", [d(1), miss, miss])
        }
        let advice = AimingAdvice(playerID: anna, zones: HotColdZones(playerID: anna, analyses: games),
                                  analyses: games, usualTarget: nil)
        #expect(advice.bestDouble?.label == "D1" && advice.bestDoubleLevel == .known)
    }

    @Test func assumedDriftForAnotherUsualTarget() {
        // Aiming at T19 (assumed): 2 hits on 3 (left) for each hit on 7 (right).
        let games = repeated(2) { x01(1001, times([s(3), s(3), s(7)], 20)) }
        let drift = AimingAdvice(playerID: anna, zones: HotColdZones(playerID: anna, analyses: games),
                                 analyses: games, usualTarget: t(19)).drifts.first
        #expect(drift?.number == 19 && drift?.level == .assumed && drift?.mostHit == 3 && drift?.isRight == false)
    }
}

@Suite struct InsightsReviewTests {
    @Test func streakyScoringThroughTheDetector() {
        // Visits of 3 and 100 by turns: CV ≈ 0.94 (streaky). The other candidates stay below their gates.
        let games = repeated(4) { x01(1201, times([s(1), s(1), s(1)] + [t(20), s(20), s(20)], 5)) }
        let insights = Insights.profile(playerID: anna, analyses: games, range: nil)
        #expect(insights.map(\.kind) == [.inconsistent])
        #expect(insights.first?.impact == 0 && insights.first?.confidence == nil && insights.first?.sample == 40)
    }

    @Test func bestCheckoutInThirtyDays() {
        let before = repeated(10) { x01(40, day: 0, [miss, d(20)]) }
        let today = repeated(10) { x01(40, day: 1, [d(20)]) }
        let insight = Insights.session(playerID: anna, day: date(day: 1), analyses: before + today, calendar: utc)
            .first { $0.kind == .bestCheckout }
        #expect(insight?.value == 1 && insight?.reference == 0.5 && insight?.sample == 10)
        #expect(Insights.session(playerID: anna, day: date(day: 1), analyses: before + today.prefix(9), calendar: utc)
            .allSatisfy { $0.kind != .bestCheckout }, "9 darts at a finish: below the gate")
    }

    @Test func ringAndNumberComparisonFromKnownDoubles() {
        // Klockan "Doubles only": D1 at the first dart, then D2 at the fourth dart of the target.
        let games = repeated(40) { game(KlockanConfig(variant: .doublesOnly), mode: "klockan", [d(1), miss, miss, miss, d(2)]) }
        let advice = AimingAdvice(playerID: anna, zones: HotColdZones(playerID: anna, analyses: games),
                                  analyses: games, usualTarget: nil)
        #expect(advice.rings?.better == "D1" && advice.rings?.worse == "D2")
        #expect(advice.rings?.worseAccuracy == Proportion(successes: 40, attempts: 160))
        // Ring-fixed targets compare by ring only: no number comparison (Phase 3 audit).
        #expect(advice.numbers == nil)
    }

    @Test func atMostThreeKnownDriftsByLargestSample() {
        // Shanghai, 4 rounds: each round hits the right neighbour of its number 3 times.
        let darts = (1...4).flatMap { n in Array(repeating: Segment.single(AimingAdvice.neighbours(of: n).right), count: 3) }
        let games = repeated(15) { game(ShanghaiConfig(rounds: 4), mode: "shanghai", darts) }
        let drifts = AimingAdvice(playerID: anna, zones: HotColdZones(playerID: anna, analyses: games),
                                  analyses: games, usualTarget: nil).drifts
        #expect(drifts.map(\.number) == [4, 3, 2], "Equal samples: the higher number first")
        #expect(drifts.allSatisfy { $0.isRight && $0.level == .known })
    }
}
