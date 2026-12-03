import Foundation
import Testing
@testable import DartsCore

private let anna = UUID()

private func input<C: Encodable>(_ modeID: String, _ config: C, darts: [Segment], date: Date = Date(),
                                 suggested: [Segment?]? = nil) -> StatsGameInput {
    StatsGameInput(id: UUID(), modeID: modeID, configData: try! JSONEncoder().encode(config), playerIDs: [anna],
                   date: date, darts: darts, suggestedTargets: suggested)
}

// MARK: - Drill

@Suite struct DrillTests {
    @Test func scoringTable() {
        #expect(DrillState.points(of: .double(16), target: .double(16)) == 3)
        #expect(DrillState.points(of: .single(16), target: .double(16)) == 1)
        #expect(DrillState.points(of: .triple(16), target: .double(16)) == 1)
        #expect(DrillState.points(of: .double(8), target: .double(16)) == 0)
        #expect(DrillState.points(of: .miss, target: .double(16)) == 0)
        #expect(DrillState.points(of: .bounceOut, target: .single(20)) == 0)
        #expect(DrillState.points(of: .outerBull, target: .bull) == 1)
        #expect(DrillState.points(of: .bull, target: .outerBull) == 1)
        #expect(DrillState.points(of: .bull, target: .bull) == 3)
    }

    @Test func progressAndCompletion() {
        let config = DrillConfig(kind: .targetPractice, targets: [.double(20), .triple(19)], dartsPerTarget: 2)
        var state = DrillState(config: config, playerCount: 1)
        #expect(state.target == .double(20))
        #expect(state.dartsLeftAtTarget == 2)
        #expect(state.play(.double(20))?.event == .scored)
        #expect(state.dartsLeftAtTarget == 1)
        #expect(state.play(.single(20))?.points == 1)
        #expect(state.target == .triple(19))
        let third = state.play(.triple(19))
        #expect(third?.position.dartInVisit == 2)
        #expect(state.nextPosition?.visitIndex == 1, "Visits have 3 darts and do not follow the targets")
        #expect(state.lastVisit?.points == 7)
        #expect(state.play(.miss)?.event == .gameWon)
        #expect(state.isOver && state.isFinished && state.winnerIndices == [0])
        #expect(state.score == 7 && state.exactHits == 2 && state.numberHits == 1)
        #expect(state.play(.double(20)) == nil, "No darts after the end")
        #expect(state.target == nil && state.dartsLeft == 0)
    }

    @Test func invalidConfigs() {
        #expect(!DrillConfig(kind: .targetPractice, targets: [], dartsPerTarget: 3).isValid)
        #expect(!DrillConfig(kind: .targetPractice, targets: [.miss], dartsPerTarget: 3).isValid)
        #expect(!DrillConfig(kind: .targetPractice, targets: [.single(20)], dartsPerTarget: 0).isValid)
        #expect(!DrillConfig(kind: .targetPractice, targets: Array(repeating: .single(20), count: 31),
                             dartsPerTarget: 3).isValid, "At most 90 darts")
        let bad = #"{"kind":"daily","targets":["M"],"dartsPerTarget":3}"#
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(DrillConfig.self, from: Data(bad.utf8)) }
    }

    @Test func codableRoundTrip() throws {
        let config = DailyChallenge.config(forDay: 20261203)
        let data = try JSONEncoder().encode(config)
        #expect(try JSONDecoder().decode(DrillConfig.self, from: data) == config)
    }
}

// MARK: - Daily challenge

@Suite struct DailyChallengeTests {
    @Test func sameForADate() {
        #expect(DailyChallenge.config(forDay: 20261203) == DailyChallenge.config(forDay: 20261203))
    }

    @Test func differsBetweenDates() {
        let days = (1...28).map { 20261100 + $0 }
        let configs = days.map(DailyChallenge.config(forDay:))
        #expect(Set(configs).count == configs.count, "Each day of a month has its own drill")
        #expect(Set(configs.compactMap(\.challengeID)).count >= 4, "The days use different challenges")
    }

    /// Fixed values: a change of the generator or the catalog order changes the challenge of a stored day.
    /// Fixed values: a change of the generator or the catalog order changes the challenge of a stored day.
    /// Stored games keep their targets, but the history would show another challenge for the same date.
    @Test func stableOverVersions() {
        var rng = SeededRandom(seed: 1)
        #expect((0..<5).map { _ in rng.int(in: 0...99) } == [65, 19, 90, 35, 61])
        #expect(DailyChallenge.config(forDay: 20261203).challengeID == "clock-doubles")
        #expect(DailyChallenge.challenge(forDay: 20261203).id == "clock-doubles")
        #expect(TargetPractice.randomTargets(.doubles, seed: 1).prefix(3).map(\.code) == ["D7", "D5", "D13"])
        #expect(ThreeDartChallenge.config(.hard, seed: 1).targets.prefix(3).map(\.code) == ["T14", "D7", "D9"])
    }

    @Test func allChallengesAreValidAndShort() {
        for day in 20260101...20260131 {
            let config = DailyChallenge.config(forDay: day)
            #expect(config.isValid)
            #expect(config.totalDarts <= 30)
        }
        for challenge in DailyChallenge.catalog {
            var rng = SeededRandom(seed: 7)
            let (targets, darts) = challenge.make(&rng)
            let config = DrillConfig(kind: .daily, targets: targets, dartsPerTarget: darts, challengeID: challenge.id)
            #expect(config.isValid, "\(challenge.id)")
            #expect(config.totalDarts <= 30, "\(challenge.id)")
        }
    }

    @Test func dayKey() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        let date = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 23, minute: 59))!
        #expect(DailyChallenge.dayKey(for: date, calendar: calendar) == 20261203)
    }

    @Test func historyAndBest() {
        let config = DailyChallenge.config(forDay: 20261203)
        let all = [Segment](repeating: .miss, count: config.totalDarts)
        var hits = all
        hits[0] = config.targets[0]
        let first = GameAnalysis.analyze(input(DrillState.modeID, config, darts: all))!
        let second = GameAnalysis.analyze(input(DrillState.modeID, config, darts: hits))!
        let history = TrainingResults.dailyHistory(playerID: anna, analyses: [first, second])
        #expect(history.count == 1)
        #expect(history[0].attempts == 2)
        #expect(history[0].best.counters.score == 3)
        #expect(TrainingResults.dailyBest(challengeID: config.challengeID!, playerID: anna,
                                          analyses: [first, second]) == 3)
    }
}

// MARK: - Three-dart challenge and target practice

@Suite struct DrillGeneratorTests {
    @Test(arguments: TrainingDifficulty.allCases)
    func threeDartTargetsComeFromThePool(_ difficulty: TrainingDifficulty) {
        let config = ThreeDartChallenge.config(difficulty, seed: 42)
        #expect(config.isValid)
        #expect(config.targets.count == 30 && config.dartsPerTarget == 1)
        #expect(config.maximumScore == 90)
        let pool = Set(ThreeDartChallenge.pool(difficulty))
        #expect(config.targets.allSatisfy(pool.contains))
        #expect(ThreeDartChallenge.config(difficulty, seed: 42) == config)
    }

    @Test(arguments: TargetPractice.Ring.allCases)
    func randomPractice(_ ring: TargetPractice.Ring) {
        let config = TargetPractice.random(ring, seed: 3)
        #expect(config.isValid)
        #expect(Set(config.targets).count == 10, "No repeated targets")
        switch ring {
        case .singles: #expect(config.targets.allSatisfy { $0.multiplier == 1 })
        case .doubles: #expect(config.targets.allSatisfy { $0.isDouble })
        case .triples: #expect(config.targets.allSatisfy { $0.isTriple })
        case .mixed: break
        }
    }

    @Test func labels() {
        #expect(Segment(label: "20") == .single(20))
        #expect(Segment(label: "D16") == .double(16))
        #expect(Segment(label: "T19") == .triple(19))
        #expect(Segment(label: "25") == .outerBull)
        #expect(Segment(label: "Bull") == .bull)
        #expect(Segment(label: "Bull area") == nil)
        #expect(Segment(label: "0") == nil)
        #expect(Segment(label: "M") == nil)
    }

    @Test func weakTargetsNeedClearWeaknesses() {
        let empty = HotColdZones(playerID: anna, analyses: [])
        let aiming = AimingAdvice(playerID: anna, zones: empty, analyses: [], usualTarget: nil)
        #expect(TargetPractice.weakTargets(zones: empty, aiming: aiming).isEmpty)
    }

    @Test func weakTargetsFromKnownDoubles() {
        // Klockan "Doubles only" style data via drills: D20 hit often, D5 rarely.
        let strong = DrillConfig(kind: .targetPractice, targets: [.double(20)], dartsPerTarget: 30)
        let weak = DrillConfig(kind: .targetPractice, targets: [.double(5)], dartsPerTarget: 30)
        var games: [GameAnalysis] = []
        for _ in 0..<3 {
            games.append(GameAnalysis.analyze(input(DrillState.modeID, strong,
                                                    darts: (0..<30).map { $0 % 2 == 0 ? .double(20) : .single(20) }))!)
            games.append(GameAnalysis.analyze(input(DrillState.modeID, weak,
                                                    darts: (0..<30).map { $0 == 0 ? .double(5) : .single(5) }))!)
        }
        let zones = HotColdZones(playerID: anna, analyses: games)
        let aiming = AimingAdvice(playerID: anna, zones: zones, analyses: games, usualTarget: nil)
        let targets = TargetPractice.weakTargets(zones: zones, aiming: aiming)
        #expect(targets.first?.segment == .double(5))
        #expect(targets.first?.accuracy == Proportion(successes: 3, attempts: 90))
        #expect(!targets.contains { $0.segment == .double(20) })
        #expect(targets.count <= TargetPractice.maximumWeakTargets)
        #expect(TargetPractice.weaknesses(targets.map(\.segment)).isValid)
    }
}

// MARK: - Checkout trainer

@Suite struct CheckoutTrainerTests {
    @Test func neverAnImpossibleNumber() {
        for outRule in OutRule.allCases {
            for limit in CheckoutTrainerConfig.dartLimits {
                for difficulty in TrainingDifficulty.allCases {
                    for seed in 0..<20 as Range<UInt64> {
                        let numbers = CheckoutTrainer.numbers(in: CheckoutTrainer.range(difficulty), dartLimit: limit,
                                                              outRule: outRule, seed: seed)
                        #expect(numbers.count == 10)
                        #expect(Set(numbers).count == numbers.count)
                        for n in numbers {
                            #expect(CheckoutTrainer.range(difficulty).contains(n))
                            if limit == 3 {
                                #expect(CheckoutCalculator.route(remaining: n, dartsLeft: 3, outRule: outRule) != nil,
                                        "\(n) \(outRule)")
                            }
                        }
                    }
                }
            }
        }
    }

    @Test func bogeysNeverShowWithThreeDarts() {
        let bogeys = [169, 168, 166, 165, 163, 162, 159]
        let numbers = CheckoutTrainer.numbers(in: 101...170, count: 100, dartLimit: 3, outRule: .double, seed: 1)
        #expect(numbers.allSatisfy { !bogeys.contains($0) })
        #expect(bogeys.allSatisfy { CheckoutTrainer.isFinishable($0, dartLimit: 6, outRule: .double) })
        #expect(!CheckoutTrainer.isFinishable(171, dartLimit: 9, outRule: .double))
        #expect(!CheckoutTrainer.isFinishable(1, dartLimit: 9, outRule: .double))
        #expect(!CheckoutTrainer.isFinishable(1, dartLimit: 1, outRule: .straight), "X01 start scores begin at 2")
        #expect(!CheckoutTrainerConfig(numbers: [1], outRule: .straight).isValid)
        #expect(CheckoutTrainer.isFinishable(2, dartLimit: 1, outRule: .straight))
        #expect(!CheckoutTrainer.isFinishable(3, dartLimit: 1, outRule: .double))
        #expect(!CheckoutTrainerConfig(numbers: [169], dartLimit: 3).isValid)
    }

    @Test func finishBustAndLimit() {
        let config = CheckoutTrainerConfig(numbers: [40, 32, 50], dartLimit: 3, outRule: .double)
        var state = CheckoutTrainerState(config: config, playerCount: 1)
        #expect(state.number == 40)
        #expect(state.checkoutRoute() == [.double(20)])
        // 40: single 20, then D10 finishes.
        #expect(state.play(.single(20))?.event == .scored)
        #expect(state.play(.double(10))?.event == .legWon)
        #expect(state.attempts == [CheckoutAttempt(number: 40, darts: 2, finished: true)])
        #expect(state.number == 32)
        #expect(state.nextPosition?.legIndex == 1)
        #expect(state.nextPosition?.visitIndex == 0 && state.nextPosition?.dartInVisit == 0)
        // 32: a bust ends the visit; the 3-dart limit is not used yet, so the attempt goes on.
        #expect(state.play(.single(20))?.event == .scored)
        #expect(state.play(.triple(20))?.event == .bust)
        #expect(state.remaining == 32, "The score goes back to the start of the visit")
        #expect(state.dartsLeft == 1)
        #expect(state.checkoutRoute() == [.double(16)])
        #expect(state.play(.single(16))?.event == .attemptFailed, "The limit ends the attempt")
        #expect(state.attempts.last == CheckoutAttempt(number: 32, darts: 3, finished: false))
        // 50: the last number.
        #expect(state.play(.bull)?.event == .gameWon)
        #expect(state.isOver && state.winnerIndices == [0])
        #expect(state.finishedCount == 2)
        #expect(state.play(.bull) == nil)
    }

    @Test func bustOnTheLimitDart() {
        var state = CheckoutTrainerState(config: CheckoutTrainerConfig(numbers: [40, 81], dartLimit: 3), playerCount: 1)
        state.play(.single(20))
        state.play(.single(10))
        #expect(state.play(.single(20))?.event == .attemptFailed, "A bust on the last dart of the limit")
        #expect(state.attempts == [CheckoutAttempt(number: 40, darts: 3, finished: false)])
        #expect(state.number == 81 && state.remaining == 81 && state.dartsAtNumber == 0)
    }

    @Test func routeWithFewerDartsInTheLimitThanInTheVisit() {
        // Limit 6: a bust after 1 dart ends the visit. The next visit has 3 darts, but the limit has 5, then 2.
        var state = CheckoutTrainerState(config: CheckoutTrainerConfig(numbers: [50], dartLimit: 6), playerCount: 1)
        state.play(.triple(20)) // bust
        #expect(state.checkoutRoute() == [.single(10), .double(20)], "5 darts left: the 3-dart setup")
        state.play(.miss)
        state.play(.miss)
        state.play(.miss)
        #expect(state.dartsLeft == 2 && state.currentVisit.count == 0)
        #expect(state.checkoutRoute() == [.bull], "2 darts left in a new visit: a 2-dart route")
        state.play(.miss)
        #expect(state.checkoutRoute() == [.bull])
    }

    @Test func routeRespectsTheLimit() {
        let config = CheckoutTrainerConfig(numbers: [100], dartLimit: 3, outRule: .double)
        var state = CheckoutTrainerState(config: config, playerCount: 1)
        #expect(state.checkoutRoute() == [.triple(20), .double(20)])
        state.play(.miss)
        state.play(.miss)
        #expect(state.checkoutRoute() == nil, "1 dart cannot finish 100")
    }

    @Test func analysis() {
        let config = CheckoutTrainerConfig(numbers: [40, 32], dartLimit: 3, outRule: .double)
        let darts: [Segment] = [.single(20), .double(10), .single(16), .single(8), .miss]
        let game = GameAnalysis.analyze(input(CheckoutTrainerState.modeID, config, darts: darts))!
        let player = game.player(anna)!
        #expect(game.isTraining)
        #expect(player.place == 1)
        #expect(player.x01 == nil, "No X01 counters (§1.8)")
        let counters = player.training!
        #expect(counters.conversion == Proportion(successes: 1, attempts: 2))
        #expect(counters.dartsPerFinish == 2)
        // Targets: 40 (D20), 20 (D10), 32 (D16), 16 (D8), 8 (D4): every dart is at a one-dart finish.
        #expect(player.targetedDarts.map(\.target.label) == ["D20", "D10", "D16", "D8", "D4"])
        #expect(player.targetedDarts.allSatisfy { $0.level == .suggested && $0.source == .oneDartFinish })
    }

    @Test func analysisWithAShownRoute() {
        let config = CheckoutTrainerConfig(numbers: [50], dartLimit: 3, outRule: .double)
        let darts: [Segment] = [.single(10), .double(20)]
        let game = GameAnalysis.analyze(input(CheckoutTrainerState.modeID, config, darts: darts,
                                              suggested: [.single(10), .double(20)]))!
        let targeted = game.player(anna)!.targetedDarts
        #expect(targeted.map(\.source) == [.shownRoute, .oneDartFinish])
    }

    @Test func weakestRange() {
        var zones = HotColdZones(playerID: anna, analyses: [])
        zones.rangeConversion = [Proportion(successes: 30, attempts: 60), Proportion(successes: 5, attempts: 60),
                                 Proportion(successes: 0, attempts: 10)] + Array(repeating: Proportion(), count: 3)
        #expect(CheckoutTrainer.weakestRange(zones) == 41...60, "61–80 is below the gate")
        #expect(CheckoutTrainer.weakestRange(HotColdZones(playerID: anna, analyses: [])) == nil)
    }
}

// MARK: - Scoring drill

@Suite struct ScoringDrillTests {
    @Test func averageAndTarget() {
        var state = ScoringDrillState(config: ScoringDrillConfig(visits: 3, targetAverage: 60), playerCount: 1)
        #expect(state.neededAverage == 60)
        for dart in [Segment.triple(20), .single(20), .single(20)] { state.play(dart) }
        #expect(state.average == 100)
        #expect(state.neededAverage == 40)
        #expect(state.lastVisit?.points == 100)
        for _ in 0..<3 { state.play(.miss) }
        state.play(.single(20))
        state.play(.single(20))
        #expect(state.play(.single(20))?.event == .gameWon)
        #expect(state.visitTotals == [100, 0, 60])
        #expect(state.average == 160.0 / 9 * 3)
        #expect(!state.isBeaten == (160.0 / 3 < 60))
        #expect(state.neededAverage == nil)
    }

    @Test func noBustNoOutRule() {
        var state = ScoringDrillState(config: ScoringDrillConfig(visits: 3, targetAverage: 50), playerCount: 1)
        for _ in 0..<9 { state.play(.triple(20)) }
        #expect(state.points == 540)
        #expect(state.isBeaten)
    }

    @Test func invalidConfigs() {
        #expect(!ScoringDrillConfig(visits: 2, targetAverage: 50).isValid)
        #expect(!ScoringDrillConfig(visits: 10, targetAverage: 0).isValid)
        #expect(!ScoringDrillConfig(visits: 10, targetAverage: 181).isValid)
    }

    @Test func suggestedTargetNeedsTheGate() {
        // 101 straight out in 3 darts: T20, T7, D10. Average 101.
        let config = X01Config(startScore: 101, outRule: .straight)
        let darts: [Segment] = [.triple(20), .triple(7), .double(10)]
        #expect(X01State.replay(config: config, playerCount: 1, darts: darts).isFinished)
        func game(_ day: Int) -> GameAnalysis {
            GameAnalysis.analyze(StatsGameInput(id: UUID(), modeID: X01State.modeID,
                                                configData: try! JSONEncoder().encode(config), playerIDs: [anna],
                                                date: Date(timeIntervalSince1970: Double(day) * 86400), darts: darts))!
        }
        let few = (0..<10).map(game)
        #expect(ScoringDrillConfig.suggestedTarget(playerID: anna, analyses: few) == nil, "30 darts: below 90")
        // 40 sessions; only the last 10 count, and they have 30 darts: still below the gate.
        #expect(ScoringDrillConfig.suggestedTarget(playerID: anna, analyses: (0..<40).map(game)) == nil)
        // 3 games on each of the last 10 days: 90 darts.
        let many = (0..<10).flatMap { day in [game(day), game(day), game(day)] }
        let average = 101.0
        #expect(ScoringDrillConfig.suggestedTarget(playerID: anna, analyses: many) == (average * 1.05 * 10).rounded() / 10)
    }

    @Test func analysis() {
        let config = ScoringDrillConfig(visits: 3, targetAverage: 45)
        let game = GameAnalysis.analyze(input(ScoringDrillState.modeID, config,
                                              darts: Array(repeating: .single(20), count: 9)))!
        let counters = game.player(anna)!.training!
        #expect(counters.average == 60)
        #expect(counters.isTargetBeaten)
        #expect(game.player(anna)!.targetedDarts.isEmpty, "No known targets (U)")
        #expect(TrainingResults.scoringBest(playerID: anna, analyses: [game]) == 60)
    }
}

// MARK: - All training modes

@Suite struct TrainingModesTests {
    func check<G: DartGame>(_ config: G.Config, seed: UInt64, as _: G.Type) {
        var rng = SeededGenerator(seed: seed)
        let darts = randomDarts(count: 300, using: &rng)
        var incremental = G(config: config, playerCount: 1)
        var applied: [Segment] = []
        var history = [incremental]
        for dart in darts where !incremental.isOver {
            incremental = incremental.playing(dart)
            applied.append(dart)
            history.append(incremental)
        }
        #expect(incremental.isOver, "The random darts end the training")
        #expect(incremental == G.replay(config: config, playerCount: 1, darts: applied))
        for k in 0...applied.count {
            #expect(G.replay(config: config, playerCount: 1, darts: applied.prefix(k)) == history[k])
        }
        let log = G.visitLog(config: config, playerCount: 1, darts: applied)
        #expect(log.reduce(0) { $0 + $1.segments.count } == applied.count)
        #expect(log.allSatisfy { (1...3).contains($0.segments.count) })
    }

    @Test(arguments: 0..<5 as Range<UInt64>)
    func incrementalEqualsReplay(seed: UInt64) {
        check(DailyChallenge.config(forDay: 20261201 + Int(seed)), seed: seed, as: DrillState.self)
        check(ThreeDartChallenge.config(.hard, seed: seed), seed: seed, as: DrillState.self)
        check(TargetPractice.specific(.double(16)), seed: seed, as: DrillState.self)
        for outRule in OutRule.allCases {
            let numbers = CheckoutTrainer.numbers(in: 2...170, dartLimit: 6, outRule: outRule, seed: seed)
            check(CheckoutTrainerConfig(numbers: numbers, dartLimit: 6, outRule: outRule), seed: seed,
                  as: CheckoutTrainerState.self)
        }
        check(ScoringDrillConfig(visits: 10, targetAverage: 50), seed: seed, as: ScoringDrillState.self)
    }

    @Test func registry() {
        #expect(GameModes.type(for: "drill") == DrillState.self)
        #expect(GameModes.type(for: "checkoutTrainer") == CheckoutTrainerState.self)
        #expect(GameModes.type(for: "scoringDrill") == ScoringDrillState.self)
        #expect(TrainingModes.ids == ["drill", "checkoutTrainer", "scoringDrill"])
    }

    /// Every drill dart is K level with the ring of its target.
    @Test func drillDartsAreKnown() {
        let config = ThreeDartChallenge.config(.medium, seed: 9)
        var rng = SeededGenerator(seed: 9)
        let darts = randomDarts(count: config.totalDarts, using: &rng)
        let player = GameAnalysis.analyze(input(DrillState.modeID, config, darts: darts))!.player(anna)!
        #expect(player.targetedDarts.count == darts.count)
        for (i, dart) in player.targetedDarts.enumerated() {
            #expect(dart.level == .known)
            #expect(dart.target == Target(segment: config.targets[i]))
            #expect(dart.target.ring != nil)
            #expect(dart.segment == darts[i])
        }
        #expect(player.training?.mode == .threeDart(.medium))
        #expect(player.training?.darts == 30)
    }

    /// Training games are no games played and no wins; their darts count in the segment distribution (§1.8).
    @Test func trainingInTheOtherStatistics() {
        let drill = GameAnalysis.analyze(input(DrillState.modeID, TargetPractice.specific(.triple(20)),
                                               darts: Array(repeating: .triple(20), count: 30)))!
        let stats = StatsEngine.playerStats([drill], filter: StatsFilter(gameType: .all, playerIDs: [anna]))[0]
        #expect(stats.gamesPlayed == 0)
        #expect(stats.wins == 0)
        #expect(stats.darts == 30)
        #expect(stats.count(of: .triple(20)) == 30)
        #expect(stats.x01.darts == 0)
        #expect(StatsEngine.headToHead([drill], playerID: anna, filter: StatsFilter()).isEmpty)
        #expect(StatsEngine.allPlayerStats([drill], filter: StatsFilter()).isEmpty, "Not in the leaderboards")
        let summary = SessionSummary.calculate(day: drill.date, analyses: [drill])
        #expect(summary.first?.games == 0)
        #expect(summary.first?.trainingGames == 1)
        #expect(stats.trainingDarts == 30)
        #expect(stats.dartsPerMatch == nil, "Training darts are not darts of a game")
        #expect(Sessions.sessions(of: anna, in: [drill]).isEmpty, "A day with only training is no session")
    }

    @Test func targetPracticeTotals() {
        let config = TargetPractice.specific(.double(16))
        let darts = (0..<30).map { $0 < 6 ? Segment.double(16) : .single(16) }
        let game = GameAnalysis.analyze(input(DrillState.modeID, config, darts: darts))!
        let totals = TrainingResults.targetPracticeTotals(playerID: anna, analyses: [game])!
        #expect(totals.hitRate == Proportion(successes: 6, attempts: 30))
        #expect(totals.score == 6 * 3 + 24)
        #expect(TrainingResults.threeDartBest(.easy, playerID: anna, analyses: [game]) == nil)
    }
}

// MARK: - Overview

@Suite struct TrainingOverviewTests {
    @Test func emptyHistory() {
        let overview = TrainingOverview.calculate(playerID: anna, analyses: [], now: Date())
        #expect(overview.dailyBest == nil && overview.dailyToday == nil)
        #expect(overview.threeDartBests.isEmpty)
        #expect(overview.checkout == nil && overview.targetPractice == nil && overview.scoringBest == nil)
        #expect(overview.suggestedTarget == nil && overview.weakTargets.isEmpty && overview.weakestRange == nil)
    }

    @Test func dailyTodayAndEarlier() {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        let now = calendar.date(from: DateComponents(year: 2026, month: 12, day: 3, hour: 12))!
        let today = DailyChallenge.dayKey(for: now, calendar: calendar)
        let challenge = DailyChallenge.challenge(forDay: today)
        // An earlier day with the same challenge.
        let earlierDay = (20260101...20261202).last { DailyChallenge.challenge(forDay: $0) == challenge }!
        func play(_ day: Int, hits: Int, date: Date) -> GameAnalysis {
            let config = DailyChallenge.config(forDay: day)
            var darts = [Segment](repeating: .miss, count: config.totalDarts)
            for i in 0..<hits { darts[i] = DrillState(config: config, playerCount: 1).target(ofDart: i) }
            return GameAnalysis.analyze(input(DrillState.modeID, config, darts: darts, date: date))!
        }
        let games = [play(earlierDay, hits: 4, date: now.addingTimeInterval(-86400 * 30)),
                     play(today, hits: 2, date: now)]
        let overview = TrainingOverview.calculate(playerID: anna, analyses: games, now: now, calendar: calendar)
        #expect(overview.dailyBest == 12)
        #expect(overview.dailyToday == 6)
        // A better score today is the personal best.
        let better = games + [play(today, hits: 7, date: now.addingTimeInterval(60))]
        let after = TrainingOverview.calculate(playerID: anna, analyses: better, now: now, calendar: calendar)
        #expect(after.dailyToday == 21 && after.dailyBest == 21)
        // Only today: the personal best is today's score.
        let only = TrainingOverview.calculate(playerID: anna, analyses: [games[1]], now: now, calendar: calendar)
        #expect(only.dailyBest == 6)
    }

    @Test func zeroCounters() {
        let counters = TrainingCounters(mode: .scoring(targetAverage: 50))
        #expect(counters.hitRate == Proportion())
        #expect(counters.conversion == Proportion())
        #expect(counters.dartsPerFinish == nil)
        #expect(counters.average == nil)
        #expect(!counters.isTargetBeaten)
    }

    @Test func checkoutTotalsOverSessions() {
        func session(_ numbers: [Int], limit: Int, darts: [Segment]) -> GameAnalysis {
            GameAnalysis.analyze(input(CheckoutTrainerState.modeID,
                                       CheckoutTrainerConfig(numbers: numbers, dartLimit: limit), darts: darts))!
        }
        // Limit 3: 40 in 1 dart, 32 not finished. Limit 6: 50 in 2 darts.
        let a = session([40, 32], limit: 3, darts: [.double(20), .miss, .miss, .miss])
        let b = session([50], limit: 6, darts: [.miss, .bull])
        let all = TrainingResults.checkoutTotals(playerID: anna, analyses: [a, b])!
        #expect(all.conversion == Proportion(successes: 2, attempts: 3))
        #expect(all.dartsPerFinish == 1.5)
        let bySettings = TrainingResults.checkoutTotalsBySettings(playerID: anna, analyses: [a, b])
        #expect(bySettings[CheckoutTrainerSettings(dartLimit: 3, outRule: .double)]?.conversion
                == Proportion(successes: 1, attempts: 2))
        #expect(bySettings[CheckoutTrainerSettings(dartLimit: 6, outRule: .double)]?.dartsPerFinish == 2)
    }

    /// Training is not in the X01 parts of the profile: games, X01 numbers, records, insights, finish doubles.
    @Test func trainingStaysOutOfTheProfile() {
        let checkout = GameAnalysis.analyze(input(CheckoutTrainerState.modeID,
                                                  CheckoutTrainerConfig(numbers: [40], dartLimit: 3),
                                                  darts: [.miss, .miss, .double(20)]))!
        let report = PlayerProfileReport.calculate(analyses: [checkout], playerID: anna, period: .allTime, now: Date())
        #expect(report.games == 0)
        #expect(report.x01.x01.darts == 0)
        #expect(report.records.isEmpty)
        #expect(report.insights.isEmpty)
        #expect(HotColdZones(playerID: anna, analyses: [checkout]).largestDoubleSample == 0)
    }

    /// A drill at T19 does not change the number comparison of A2 (any-ring targets only).
    @Test func ringDrillsStayOutOfTheNumberComparison() {
        let drill = GameAnalysis.analyze(input(DrillState.modeID, TargetPractice.specific(.triple(19)),
                                               darts: [Segment](repeating: .single(7), count: 30)))!
        let (numbers, rings) = BoardData.knownAccuracy(playerID: anna, analyses: [drill], anyRingTargetsOnly: true)
        #expect(numbers.isEmpty)
        #expect(rings[Target(number: 19, ring: .triple)] == Proportion(successes: 0, attempts: 30))
        #expect(BoardData.knownAccuracy(playerID: anna, analyses: [drill]).numbers[19]?.attempts == 30, "HM-ACC keeps them")
        #expect(AdvancedStats(playerID: anna, analyses: [drill]).firstDartAccuracy.attempts == 0)
    }

    @Test func threeDartBests() {
        let config = ThreeDartChallenge.config(.easy, seed: 1)
        let darts = [config.targets[0]] + [Segment](repeating: .miss, count: 29)
        let game = GameAnalysis.analyze(input(DrillState.modeID, config, darts: darts))!
        let overview = TrainingOverview.calculate(playerID: anna, analyses: [game], now: Date())
        #expect(overview.threeDartBests == [.easy: 3])
    }
}
