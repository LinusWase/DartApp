import Foundation
import Testing
@testable import DartsCore

@Suite struct CheckoutProfileTests {
    static let outRules: [OutRule] = [.double, .master, .straight]

    /// A profile with the hit rates of some doubles changed.
    static func profile(scoring: Int = 20, rates: [Int: Double] = [:]) -> CheckoutProfile {
        var profile = CheckoutProfile(scoringNumber: scoring)
        for (n, rate) in rates { profile.doubleRates[n] = rate }
        return profile
    }

    static func route(_ score: Int, _ profile: CheckoutProfile?, dartsLeft: Int = 3,
                      outRule: OutRule = .double) -> [Segment]? {
        CheckoutPlanner(outRule: outRule, profile: profile).route(remaining: score, dartsLeft: dartsLeft)
    }

    /// Checks all scores and dart counts with one planner for each out rule (a planner builds its tables one time).
    static func forAllRoutes(_ profile: CheckoutProfile?,
                             _ body: (OutRule, Int, Int, [Segment]?, [Segment]?) -> Void) {
        for outRule in outRules {
            let planner = CheckoutPlanner(outRule: outRule, profile: profile)
            for darts in 1...3 {
                for score in 1...180 {
                    body(outRule, darts, score, planner.route(remaining: score, dartsLeft: darts),
                         CheckoutCalculator.route(remaining: score, dartsLeft: darts, outRule: outRule))
                }
            }
        }
    }

    @Test func withoutProfileTheRoutesAreStandard() {
        Self.forAllRoutes(nil) { outRule, darts, score, personal, standard in
            #expect(personal == standard, "\(outRule) \(score) with \(darts) darts")
        }
    }

    /// A profile without preferences (scoring number 20, all doubles at the average) gives the standard routes.
    @Test func neutralProfileGivesTheStandardRoutes() {
        Self.forAllRoutes(CheckoutProfile()) { outRule, darts, score, personal, standard in
            #expect(personal == standard,
                    "\(outRule) \(score) with \(darts) darts: \(String(describing: personal)) vs \(String(describing: standard))")
        }
    }

    /// Every personal route is a correct finish with the darts left, for several profiles. A bogey number stays one.
    @Test(arguments: [
        profile(scoring: 19, rates: [19: 0.5, 3: 0.4]),
        profile(rates: [9: 0.6, 19: 0.05, 20: 0.1]),
        profile(scoring: 18, rates: [25: 0.6]),
        CheckoutProfile.chosen(scoringNumber: 16, favouriteDouble: 8),
    ])
    func personalRoutesAreCorrectFinishes(profile: CheckoutProfile) {
        Self.forAllRoutes(profile) { outRule, darts, score, personal, standard in
            #expect((personal == nil) == (standard == nil), "\(outRule) \(score): \(String(describing: personal))")
            guard let personal else { return }
            #expect(personal.count <= darts)
            #expect(personal.reduce(0) { $0 + $1.score } == score, "\(score): \(personal)")
            #expect(personal.allSatisfy { $0.isHit && $0.isValid })
            #expect(outRule.finishes(with: personal.last!), "\(score): \(personal)")
        }
        for bogey in CheckoutTests.bogeys {
            #expect(Self.route(bogey, profile) == nil)
        }
    }

    /// The example of the owner: 38 left. A player who aims at 20 and hits D9 much better than D19
    /// gets 20 then D9. A player who aims at 19 and hits D19 well keeps D19.
    @Test func thirtyEightDependsOnThePlayer() {
        let twenty = Self.profile(rates: [9: 0.45, 19: 0.1])
        #expect(Self.route(38, twenty) == [.single(20), .double(9)])
        let nineteen = Self.profile(scoring: 19, rates: [19: 0.4])
        #expect(Self.route(38, nineteen) == [.double(19)])
        // With only 1 dart left, no setup is possible.
        #expect(Self.route(38, twenty, dartsLeft: 1) == [.double(19)])
    }

    @Test func chosenFavouriteDoubleIsUsed() {
        let profile = CheckoutProfile.chosen(scoringNumber: 20, favouriteDouble: 9)
        #expect(Self.route(38, profile) == [.single(20), .double(9)])
        #expect(Self.route(18, profile) == [.double(9)])
        #expect(Self.route(50, profile) == [.single(10), .double(20)], "The 3-dart setup for 50 stays")
        // A standard finish stays when the favourite double does not fit.
        #expect(Self.route(170, profile) == [.triple(20), .triple(20), .bull])
        #expect(CheckoutProfile.chosen(scoringNumber: 20, favouriteDouble: nil) == CheckoutProfile())
    }

    @Test func scoringNumberSetsUpTheFinish() {
        // 130: the standard route is T20 T18 D8. A player who aims at 19 gets T19 T19 D8.
        #expect(Self.route(130, nil) == [.triple(20), .triple(18), .double(8)])
        #expect(Self.route(130, Self.profile(scoring: 19)) == [.triple(19), .triple(19), .double(8)])
    }

    @Test func learnedProfileNeedsEnoughData() {
        var counters = X01Counters()
        #expect(CheckoutProfile.learned(from: counters) == nil)
        counters.scoringTriples[19] = 24
        counters.scoringTriples[20] = 5
        #expect(CheckoutProfile.learned(from: counters) == nil, "30 triples are needed")
        counters.scoringTriples[19] = 25
        let profile = CheckoutProfile.learned(from: counters)
        #expect(profile?.scoringNumber == 19)
        #expect(profile?.doubleRates == CheckoutProfile().doubleRates, "No double data yet")
        #expect(profile?.averageRate == CheckoutProfile.defaultDoubleRate)
    }

    @Test func learnedDoubleRatesStayNearTheAverageWithFewDarts() throws {
        var counters = X01Counters()
        // 40 darts at D20 with 10 hits, 40 darts at D9 with 20 hits, 2 darts at D19 with 0 hits.
        counters.doubleAttempts[20] = 40; counters.doubleHits[20] = 10
        counters.doubleAttempts[9] = 40; counters.doubleHits[9] = 20
        counters.doubleAttempts[19] = 2
        let profile = try #require(CheckoutProfile.learned(from: counters))
        let average = 30.0 / 82
        #expect(profile.scoringNumber == 20)
        #expect(abs(profile.doubleRates[9] - (20 + 15 * average) / 55) < 1e-9)
        #expect(abs(profile.doubleRates[16] - average) < 1e-9, "No darts: the average")
        #expect(profile.doubleRates[19] < average && profile.doubleRates[19] > 0.3)
        #expect(profile.doubleRates[9] > profile.doubleRates[20])
    }

    @Test func minimumsUseTheSampleWithoutWeights() {
        var real = X01Counters()
        real.scoringTriples[19] = 15
        real.doubleAttempts[20] = 10
        var weighted = real
        weighted.add(real)
        #expect(CheckoutProfile.learned(from: weighted) != nil)
        #expect(CheckoutProfile.learned(from: weighted, sample: real) == nil, "15 triples and 10 darts are too few")
    }

    @Test func equalTriplesPrefer20() throws {
        var counters = X01Counters()
        counters.scoringTriples[20] = 15
        counters.scoringTriples[19] = 15
        #expect(try #require(CheckoutProfile.learned(from: counters)).scoringNumber == 20)
    }

    @Test func gameAnalysisCountsScoringTriples() throws {
        // 501: T19 at 501 left counts, T19 at 100 left does not (not the scoring phase).
        let config = X01Config(startScore: 501)
        let input = StatsGameInput(id: .init(), modeID: "x01", configData: try JSONEncoder().encode(config),
                                   playerIDs: [.init()], date: .now,
                                   darts: [.triple(19), .triple(19), .single(5)])
        let analysis = try #require(GameAnalysis.analyze(input))
        #expect(analysis.players[0].x01?.scoringTriples[19] == 2)
    }

    @Test func gameRouteUsesThePlannerAndStaysStable() {
        var state = X01State(config: X01Config(startScore: 38), playerCount: 1)
        let planner = CheckoutPlanner(outRule: .double, profile: Self.profile(rates: [9: 0.45, 19: 0.1]))
        #expect(state.checkoutRoute(forPlayer: 0, planner: planner) == [.single(20), .double(9)])
        #expect(state.checkoutRoute(forPlayer: 0) == [.double(19)], "Without a planner: standard")
        state.apply(.single(20))
        #expect(state.checkoutRoute(forPlayer: 0, planner: planner) == [.double(9)])
        // A planner for another out rule is not used.
        let straight = CheckoutPlanner(outRule: .straight, profile: Self.profile(scoring: 19))
        #expect(state.checkoutRoute(forPlayer: 0, planner: straight) == [.double(9)])
    }

    @Test func beforeOpeningThePersonalRouteMustOpen() {
        // Double In, 38 left and not opened: S20 D9 does not open, so the standard D19 shows.
        let state = X01State(config: X01Config(startScore: 38, inRule: .double), playerCount: 1)
        let planner = CheckoutPlanner(outRule: .double, profile: Self.profile(rates: [9: 0.45, 19: 0.1]))
        #expect(state.checkoutRoute(forPlayer: 0, planner: planner) == [.double(19)])
    }
}

/// The learned profile from the analyses (PLAN.md §2.5): known doubles and the usual scoring target.
@Suite struct LearnedProfileExtensionTests {
    static let anna = UUID()
    static let now = Date(timeIntervalSinceReferenceDate: 800_000_000)

    static func game<C: Encodable>(_ mode: String, _ config: C, daysAgo: Double = 1, _ darts: [Segment]) -> GameAnalysis {
        GameAnalysis.analyze(StatsGameInput(id: UUID(), modeID: mode, configData: try! JSONEncoder().encode(config),
                                            playerIDs: [anna], date: now.addingTimeInterval(-daysAgo * 86_400),
                                            darts: darts))!
    }

    /// Klockan "Doubles only": D1 to D20 in 20 darts (K darts with a known double ring).
    static let klockanDoubles = game("klockan", KlockanConfig(variant: .doublesOnly), (1...20).map { Segment.double($0) })
    /// X01 scoring: 30 triples of 19 in the scoring phase.
    static let nineteens = game("x01", X01Config(startScore: 2001), Array(repeating: .triple(19), count: 30))

    /// A learned profile with known doubles and a usual target, for the route checks.
    static let example = CheckoutProfile.learned(playerID: anna, analyses: [klockanDoubles, nineteens], now: now,
                                                 usualScoringTarget: .triple(18))!

    @Test func knownDoublesCountInTheDoubleRates() throws {
        #expect(CheckoutProfile.learned(playerID: Self.anna, analyses: [], now: Self.now) == nil)
        let profile = try #require(CheckoutProfile.learned(playerID: Self.anna, analyses: [Self.klockanDoubles],
                                                           now: Self.now))
        #expect(profile.averageRate == 1 && profile.scoringNumber == 20, "20 known double darts pass the minimum")
        // Klockan "standard" darts have no known ring: they do not count.
        let standard = Self.game("klockan", KlockanConfig(), (1...20).map { Segment.double($0) })
        #expect(CheckoutProfile.learned(playerID: Self.anna, analyses: [standard], now: Self.now) == nil)
    }

    @Test func recentGamesCountTwoTimes() throws {
        // 20 misses at D1 long ago, 20 hits (D1…D20) recently: the weighted average is 40 ÷ 60.
        let old = Self.game("klockan", KlockanConfig(variant: .doublesOnly), daysAgo: 200,
                            Array(repeating: .miss, count: 20))
        let profile = try #require(CheckoutProfile.learned(playerID: Self.anna, analyses: [old, Self.klockanDoubles],
                                                           now: Self.now))
        #expect(abs(profile.averageRate - 40.0 / 60) < 1e-9)
    }

    @Test func usualTargetIsTheScoringNumber() throws {
        #expect(CheckoutProfile.learned(playerID: Self.anna, analyses: [Self.nineteens], now: Self.now)?.scoringNumber == 19)
        let usual = try #require(CheckoutProfile.learned(playerID: Self.anna, analyses: [Self.nineteens], now: Self.now,
                                                         usualScoringTarget: .triple(18)))
        #expect(usual.scoringNumber == 18, "The usual target wins over the learned number")
        #expect(CheckoutProfile.learned(playerID: Self.anna, analyses: [], now: Self.now,
                                        usualScoringTarget: .single(16))?.scoringNumber == 16)
        #expect(CheckoutProfile.learned(playerID: Self.anna, analyses: [], now: Self.now,
                                        usualScoringTarget: .bull) == nil, "The bull is no scoring number")
    }

    @Test func extendedProfileKeepsAllRoutesLegal() {
        CheckoutProfileTests.forAllRoutes(Self.example) { outRule, darts, score, personal, standard in
            #expect((personal == nil) == (standard == nil), "\(outRule) \(score): \(String(describing: personal))")
            guard let personal else { return }
            #expect(personal.count <= darts)
            #expect(personal.reduce(0) { $0 + $1.score } == score, "\(score): \(personal)")
            #expect(personal.allSatisfy { $0.isHit && $0.isValid })
            #expect(outRule.finishes(with: personal.last!), "\(score): \(personal)")
        }
    }
}
