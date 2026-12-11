import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple

/// Checkout Clash: the same target for all players, the lowest score left wins the round.
@Suite struct CheckoutClashTests {
    /// A seed whose first targets are `targets`, found from `CheckoutClashConfig.targets`.
    private func config(rounds: Int, level: CheckoutClashLevel, startingWith targets: [Int]) -> CheckoutClashConfig {
        let seed = (0...1_000_000).first {
            CheckoutClashConfig(rounds: rounds, level: level, seed: $0).targets.starts(with: targets)
        }!
        return CheckoutClashConfig(rounds: rounds, level: level, seed: seed)
    }

    @Test func targetsOfTheLevels() {
        #expect(CheckoutClashLevel.easy.targets == Array(2...60))
        #expect(CheckoutClashLevel.normal.targets == Array(61...100))
        let hard = CheckoutClashLevel.hard.targets
        #expect(hard.first == 101 && hard.last == 170)
        for bogey in [159, 162, 163, 165, 166, 168, 169] { #expect(!hard.contains(bogey), "\(bogey)") }
        #expect(hard.count == 70 - 7)
    }

    @Test func drawIsFrozen() {
        // The draw of stored games must never change. These values come from the first version of the draw.
        #expect(CheckoutClashConfig(rounds: 6, level: .normal, seed: 7).targets == Self.frozenNormalSeed7)
        #expect(CheckoutClashConfig(rounds: 6, level: .hard, seed: 7).targets == Self.frozenHardSeed7)
    }

    static let frozenNormalSeed7 = [68, 65, 87, 64, 95, 86]
    static let frozenHardSeed7 = [131, 125, 101, 125, 167, 149]

    @Test func theDrawStaysInTheLevel() {
        for level in CheckoutClashLevel.allCases {
            let targets = (0..<30).flatMap { CheckoutClashConfig(rounds: 20, level: level, seed: $0).targets }
            #expect(targets.allSatisfy(level.targets.contains))
            #expect(Set(targets).count > 20, "The draw varies")
        }
    }

    @Test func busts() {
        #expect(CheckoutClashState.busts(s(20), remaining: 19), "Below 0")
        #expect(CheckoutClashState.busts(s(19), remaining: 20), "1 left")
        #expect(CheckoutClashState.busts(s(20), remaining: 20), "0 without a double")
        #expect(!CheckoutClashState.busts(d(10), remaining: 20))
        #expect(!CheckoutClashState.busts(.bull, remaining: 50), "The bull is a double")
        #expect(CheckoutClashState.busts(.outerBull, remaining: 25))
    }

    @Test func roundPointsAndBonus() {
        let config = config(rounds: 2, level: .normal, startingWith: [80, 64])
        var state = CheckoutClashState(config: config, playerCount: 3)
        #expect(state.target == 80 && state.checkoutRoute == [t(20), d(10)])
        // Anna: T20 (20 left), then D10 checks out. The visit ends after 2 darts.
        state.play(t(20))
        #expect(state.remaining == 20 && state.checkoutRoute == [d(10)])
        let checkout = state.play(d(10))
        #expect(checkout?.event == .playerFinished)
        #expect(state.currentPlayerIndex == 1 && state.players[0].results[0]?.left == 0)
        // Erik: 60, 10, then bust (S10 leaves 0 without a double): back to 80.
        state.play(t(20))
        #expect(state.play(s(10))?.event == .scored)
        #expect(state.play(s(10))?.event == .bust)
        #expect(state.players[1].results[0]?.left == 80)
        // Sara: 20 left after T20 and two misses.
        for dart in [t(20), .miss, .miss] { state.play(dart) }
        #expect(state.round == 1 && state.target == 64)
        #expect(state.players[0].total == 2 && state.players[1].total == 0 && state.players[2].total == 0)
        #expect(state.lastRoundScorers == [0])
        // Round 2: Erik and Sara leave 4 each, Anna leaves 64 (misses). Erik and Sara share the point.
        for dart in [Segment.miss, .miss, .miss] { state.play(dart) }
        for dart in [t(20), .miss, .miss] { state.play(dart) }
        for dart in [s(20), s(20)] { state.play(dart) }
        #expect(!state.isFinished)
        let last = state.play(s(20))
        #expect(last?.event == .gameWon && state.isOver)
        #expect(state.players.map(\.total) == [2, 1, 1])
        #expect(state.placements == [[0], [1, 2]])
        #expect(state.play(.miss) == nil, "No darts after the end")
    }

    @Test func noPointWhenNobodyScores() {
        let config = config(rounds: 1, level: .easy, startingWith: [40])
        let state = CheckoutClashState.replay(config: config, playerCount: 2,
                                              darts: [.miss, .miss, .miss, s(20), s(20), .miss])
        // Erik's S20 S20 busts (0 without a double): both have 40 left, nobody gets a point.
        #expect(state.players.map(\.total) == [0, 0])
        #expect(state.placements == [[0, 1]])
    }

    @Test func configValidation() throws {
        #expect(CheckoutClashConfig().isValid)
        #expect(!CheckoutClashConfig(rounds: 0).isValid && !CheckoutClashConfig(rounds: 21).isValid)
        #expect(!CheckoutClashConfig(seed: -1).isValid)
        let random = CheckoutClashConfig.random(rounds: 7, level: .hard)
        #expect(try JSONDecoder().decode(CheckoutClashConfig.self, from: JSONEncoder().encode(random)) == random)
        let bad = Data(#"{"rounds": 5, "level": "insane", "seed": 1}"#.utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(CheckoutClashConfig.self, from: bad) }
    }

    @Test func statistics() throws {
        let config = config(rounds: 2, level: .normal, startingWith: [80, 64])
        let anna = UUID(), erik = UUID()
        // Round 1: Anna checks out 80, Erik leaves 20. Round 2: Anna leaves 64 (bust), Erik leaves 4.
        let darts: [Segment] = [t(20), d(10), t(20), .miss, .miss, t(20), t(20), .miss, .miss, t(20)]
        let input = StatsGameInput(id: UUID(), modeID: CheckoutClashState.modeID, configData: try JSONEncoder().encode(config),
                                   playerIDs: [anna, erik], date: Date(timeIntervalSinceReferenceDate: 800_000_000),
                                   darts: darts + [.miss, .miss])
        let analysis = try #require(GameAnalysis.analyze(input))
        let stats = StatsEngine.playerStats([analysis], filter: StatsFilter(gameType: .checkoutClash, playerIDs: [anna, erik]))
        let a = stats[0], e = stats[1]
        #expect(a.checkoutClash.visits == 2 && a.checkoutClash.checkouts == 1 && a.checkoutClash.roundWins == 1)
        #expect(a.clashCheckoutPercentage == 50 && a.checkoutClash.highestCheckout == 80)
        #expect(a.clashAverageLeft == 32, "0 and 64 left")
        #expect(e.clashRoundWinPercentage == 50 && e.clashAverageLeft == 12)
        #expect(a.wins == 1 && e.wins == 0, "2 points against 1")
    }
}
