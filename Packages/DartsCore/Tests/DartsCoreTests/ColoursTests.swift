import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple

/// The Colours mode: only darts on the colour of the round score.
@Suite struct ColoursTests {
    /// A seed and the colours that it gives, found from `ColoursConfig.colours`.
    private func config(rounds: Int, startingWith colours: [BoardColour]) -> ColoursConfig {
        let seed = (0...10_000).first { ColoursConfig(rounds: rounds, seed: $0).colours.starts(with: colours) }!
        return ColoursConfig(rounds: rounds, seed: seed)
    }

    @Test func boardColours() {
        #expect(BoardColour(of: s(20)) == .dark && BoardColour(of: t(20)) == .red && BoardColour(of: d(20)) == .red)
        #expect(BoardColour(of: s(19)) == .white && BoardColour(of: d(19)) == .green && BoardColour(of: t(19)) == .green)
        #expect(BoardColour(of: d(8)) == .red && BoardColour(of: s(1)) == .white)
        #expect(BoardColour(of: .outerBull) == .green && BoardColour(of: .bull) == .red)
        #expect(BoardColour(of: .miss) == nil && BoardColour(of: .bounceOut) == nil)
        // The colours alternate around the board: 10 dark and 10 white numbers.
        let order = [20, 1, 18, 4, 13, 6, 10, 15, 2, 17, 3, 19, 7, 16, 8, 11, 14, 9, 12, 5]
        for (index, number) in order.enumerated() {
            #expect(BoardColour.darkNumbers.contains(number) == index.isMultiple(of: 2), "\(number)")
        }
        #expect(ColoursState.numbers(with: .white) == ColoursState.numbers(with: .green))
        #expect(ColoursState.numbers(with: .red) == BoardColour.darkNumbers.sorted())
    }

    @Test func examplesOfTheOwner() {
        // Red round: 19 (white) and D19 (green) do not count, D8 (red) gives 16.
        #expect([s(19), d(19), d(8)].map { ColoursState.points(of: $0, colour: .red) }.reduce(0, +) == 16)
        // White round: 19, T19 and D19 give 19.
        #expect([s(19), t(19), d(19)].map { ColoursState.points(of: $0, colour: .white) }.reduce(0, +) == 19)
        #expect(ColoursState.points(of: .bull, colour: .red) == 50)
        #expect(ColoursState.points(of: .outerBull, colour: .green) == 25)
        #expect(ColoursState.points(of: .outerBull, colour: .red) == 0)
    }

    @Test func theSameSeedGivesTheSameColours() {
        let a = ColoursConfig(rounds: 20, seed: 1234)
        #expect(a.colours == ColoursConfig(rounds: 20, seed: 1234).colours)
        #expect(a.colours.count == 20)
        let many = (0..<200).flatMap { ColoursConfig(rounds: 20, seed: $0).colours }
        #expect(Set(many) == Set(BoardColour.allCases), "All colours occur")
    }

    @Test func drawIsFrozen() {
        // The draw of stored games must never change. These values come from the first version of the draw.
        #expect(ColoursConfig(rounds: 8, seed: 7).colours.map(\.rawValue) == Self.frozenSeed7)
    }

    /// The colours of `ColoursConfig(rounds: 8, seed: 7)`.
    static let frozenSeed7 = ["red", "white", "green", "red", "green", "dark", "green", "green"]

    @Test func roundsAndPlaces() {
        let config = config(rounds: 2, startingWith: [.red, .white])
        var state = ColoursState(config: config, playerCount: 2)
        #expect(state.colour == .red)
        for dart in [s(19), d(19), d(8)] { state.play(dart) }     // Anna: 16
        for dart in [Segment.bull, .miss, t(20)] { state.play(dart) } // Erik: 50 + 60
        #expect(state.players[0].total == 16 && state.players[1].total == 110)
        #expect(state.round == 1 && state.colour == .white && !state.isFinished)
        for dart in [s(19), t(19), d(19)] { state.play(dart) }    // Anna: 19
        for dart in [Segment.miss, .miss] { state.play(dart) }
        #expect(!state.isFinished)
        let outcome = state.play(s(1))                             // Erik: 1
        #expect(outcome?.event == .gameWon)
        #expect(state.isOver && state.placements == [[1], [0]])
        #expect(state.players[0].roundScores == [16, 19] && state.players[1].roundScores == [110, 1])
        #expect(state.play(s(1)) == nil, "No darts after the end")
    }

    @Test func equalTotalsShareThePlace() {
        let state = ColoursState.replay(config: ColoursConfig(rounds: 1, seed: 3), playerCount: 3,
                                        darts: Array(repeating: .miss, count: 9))
        #expect(state.placements == [[0, 1, 2]])
    }

    @Test func configValidation() throws {
        #expect(ColoursConfig(rounds: 10, seed: 5).isValid)
        #expect(!ColoursConfig(rounds: 0, seed: 5).isValid && !ColoursConfig(rounds: 21, seed: 5).isValid)
        #expect(!ColoursConfig(rounds: 10, seed: -1).isValid)
        let random = ColoursConfig.random(rounds: 7)
        #expect(random.isValid && random.rounds == 7)
        let data = try JSONEncoder().encode(random)
        #expect(try JSONDecoder().decode(ColoursConfig.self, from: data) == random)
        let bad = Data(#"{"rounds": 30, "seed": 1}"#.utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(ColoursConfig.self, from: bad) }
    }

    /// Points per round compare games with different round counts: 100 in 5 rounds and 200 in 20 rounds.
    @Test func pointsPerRoundOverGames() throws {
        let anna = UUID()
        func game(rounds: Int, bulls: Int, day: Double) throws -> GameAnalysis {
            // A red first round: `bulls` bulls (50 each), then misses to the end.
            let config = config(rounds: rounds, startingWith: [.red])
            let darts = Array(repeating: Segment.bull, count: bulls) + Array(repeating: .miss, count: rounds * 3 - bulls)
            let input = StatsGameInput(id: UUID(), modeID: ColoursState.modeID, configData: try JSONEncoder().encode(config),
                                       playerIDs: [anna], date: Date(timeIntervalSinceReferenceDate: 800_000_000 + day * 86_400),
                                       darts: darts)
            return try #require(GameAnalysis.analyze(input))
        }
        let short = try game(rounds: 5, bulls: 2, day: 0)   // 100 in 5 rounds: 20 per round
        let long = try game(rounds: 20, bulls: 3, day: 1)   // 150 in 20 rounds: 7.5 per round
        let filter = StatsFilter(gameType: .colours, playerIDs: [anna])
        let stats = StatsEngine.playerStats([short, long], filter: filter)[0]
        #expect(stats.colours.games == 2 && stats.colours.rounds == 25 && stats.colours.totalScore == 250)
        #expect(stats.coloursPointsPerRound == 10)
        #expect(stats.colours.bestScore == 150)
        // The timeline shows points per round for each game.
        let timeline = StatsEngine.timeline([short, long], filter: filter, granularity: .game)
        #expect(timeline.map(\.value) == [20, 7.5])
    }

    @Test func statistics() throws {
        let config = config(rounds: 1, startingWith: [.red])
        let anna = UUID(), erik = UUID()
        let input = StatsGameInput(id: UUID(), modeID: ColoursState.modeID, configData: try JSONEncoder().encode(config),
                                   playerIDs: [anna, erik], date: Date(timeIntervalSinceReferenceDate: 800_000_000),
                                   darts: [s(19), d(19), d(8), .bull, .miss, t(20)])
        let analysis = try #require(GameAnalysis.analyze(input))
        let stats = StatsEngine.playerStats([analysis], filter: StatsFilter(gameType: .colours, playerIDs: [anna, erik]))
        #expect(stats[0].colours.totalScore == 16 && stats[0].coloursHitPercentage.map { abs($0 - 100.0 / 3) < 0.001 } == true)
        #expect(stats[1].coloursPointsPerRound == 110 && stats[1].colours.bestScore == 110)
        #expect(stats[1].wins == 1 && stats[0].wins == 0 && stats[0].gamesPlayed == 1)
    }
}
