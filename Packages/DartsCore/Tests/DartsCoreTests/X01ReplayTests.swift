import Testing
@testable import DartsCore

/// A small seeded random generator (SplitMix64), so that failures can be reproduced.
struct SeededGenerator: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Random darts that are weighted to high segments, so that legs finish now and then.
func randomDarts(count: Int, using rng: inout SeededGenerator) -> [Segment] {
    (0..<count).map { _ in
        switch Int.random(in: 0..<10, using: &rng) {
        case 0: .miss
        case 1: .bounceOut
        case 2...4: .triple(Int.random(in: 1...20, using: &rng))
        case 5...6: .double(Int.random(in: 1...20, using: &rng))
        case 7: Bool.random(using: &rng) ? .bull : .outerBull
        default: .single(Int.random(in: 1...20, using: &rng))
        }
    }
}

let replayConfigs: [X01Config] = [
    X01Config(startScore: 501, inRule: .straight, outRule: .double, format: MatchFormat(legs: .firstTo(3))),
    X01Config(startScore: 301, inRule: .double, outRule: .double, format: MatchFormat(legs: .bestOf(3), sets: .bestOf(3))),
    X01Config(startScore: 101, inRule: .master, outRule: .master, format: MatchFormat(legs: .firstTo(2), sets: .firstTo(2))),
    X01Config(startScore: 201, inRule: .straight, outRule: .straight, format: MatchFormat(legs: .firstTo(5))),
]

@Suite struct X01ReplayTests {
    @Test(arguments: 0..<replayConfigs.count, 1...4)
    func incrementalEqualsReplay(configIndex: Int, players: Int) {
        let config = replayConfigs[configIndex]
        var rng = SeededGenerator(seed: UInt64(configIndex * 100 + players))
        let darts = randomDarts(count: 600, using: &rng)
        var incremental = X01State(config: config, playerCount: players)
        var applied: [Segment] = []
        for dart in darts {
            guard !incremental.isFinished else { break }
            incremental = incremental.applying(dart)
            applied.append(dart)
        }
        #expect(incremental == X01Engine.replay(config: config, playerCount: players, darts: applied))
        #expect(incremental.dartCount == applied.count)
    }

    /// Handicap: each player has an own start score, also in each new leg.
    @Test(arguments: 2...4)
    func handicapIncrementalEqualsReplay(players: Int) {
        let config = X01Config(startScore: 501, format: MatchFormat(legs: .firstTo(2), sets: .firstTo(2)),
                               startScores: Array([501, 401, 301, 201].prefix(players)))
        var rng = SeededGenerator(seed: UInt64(700 + players))
        var incremental = X01State(config: config, playerCount: players)
        var applied: [Segment] = []
        for dart in randomDarts(count: 600, using: &rng) {
            guard !incremental.isFinished else { break }
            incremental = incremental.applying(dart)
            applied.append(dart)
        }
        #expect(incremental == X01Engine.replay(config: config, playerCount: players, darts: applied))
    }

    /// Undo = remove the last dart and replay. The result must equal the state before that dart.
    @Test(arguments: 0..<replayConfigs.count)
    func undoByReplayRestoresEveryEarlierState(configIndex: Int) {
        let config = replayConfigs[configIndex]
        var rng = SeededGenerator(seed: UInt64(42 + configIndex))
        let darts = randomDarts(count: 300, using: &rng)
        var history = [X01State(config: config, playerCount: 3)]
        var applied: [Segment] = []
        for dart in darts where !history.last!.isFinished {
            history.append(history.last!.applying(dart))
            applied.append(dart)
        }
        for k in stride(from: applied.count, through: 0, by: -1) {
            #expect(X01Engine.replay(config: config, playerCount: 3, darts: applied.prefix(k)) == history[k])
        }
    }

    @Test func someRandomMatchesFinish() {
        var finished = 0
        for seed in 0..<20 {
            var rng = SeededGenerator(seed: UInt64(seed))
            let state = X01Engine.replay(config: replayConfigs[2], playerCount: 2, darts: randomDarts(count: 1000, using: &rng))
            if state.isFinished { finished += 1 }
        }
        #expect(finished > 0, "The random tests must also cover the end of a match")
    }

    /// The random logs of each config must reach leg changes (and set changes where sets exist).
    @Test(arguments: 0..<replayConfigs.count)
    func randomLogsReachLegAndSetChanges(configIndex: Int) {
        let config = replayConfigs[configIndex]
        var rng = SeededGenerator(seed: UInt64(configIndex * 100 + 2))
        let state = X01Engine.replay(config: config, playerCount: 2, darts: randomDarts(count: 3000, using: &rng))
        #expect(!state.legResults.isEmpty)
        if config.format.sets != nil {
            #expect(state.legResults.contains { $0.setIndex > 0 })
        }
    }

    /// The specification requires a replay of about 1,000 darts in well under 1 ms (release build).
    /// The debug build is much slower, so this test only checks a loose limit of 10 ms.
    @Test func replayPerformance() {
        var rng = SeededGenerator(seed: 7)
        let config = X01Config(startScore: 501, format: MatchFormat(legs: .firstTo(50)))
        let darts = randomDarts(count: 1000, using: &rng)
        let clock = ContinuousClock()
        var best = Duration.seconds(1)
        for _ in 0..<20 {
            let elapsed = clock.measure { _ = X01Engine.replay(config: config, playerCount: 4, darts: darts) }
            best = min(best, elapsed)
        }
        print("Replay of 1,000 darts: \(best)")
        #expect(best < .milliseconds(10))
    }
}
