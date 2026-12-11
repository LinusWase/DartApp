import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple

/// Showdown: Klockan with a twist in each round.
@Suite struct ShowdownTests {
    /// A seed whose first twists are `twists`, found from `ShowdownConfig.twist(round:)`.
    private func config(startingWith twists: [KlockanConfig.Variant]) -> ShowdownConfig {
        let seed = (0...100_000).first { seed in
            twists.indices.allSatisfy { ShowdownConfig(seed: seed).twist(round: $0) == twists[$0] }
        }!
        return ShowdownConfig(seed: seed)
    }

    @Test func drawIsFrozen() {
        // The draw of stored games must never change. These values come from the first version of the draw.
        #expect((0..<8).map { ShowdownConfig(seed: 7).twist(round: $0).rawValue } == Self.frozenSeed7)
        #expect(ShowdownConfig.twists == [.standard, .skip, .doublesOnly, .triplesOnly])
    }

    /// The twists of `ShowdownConfig(seed: 7)`, rounds 1 to 8.
    static let frozenSeed7 = ["triplesOnly", "standard", "doublesOnly", "triplesOnly", "doublesOnly", "skip", "doublesOnly",
                               "doublesOnly"]

    @Test func theDrawGivesAllTwists() {
        let many = (0..<50).flatMap { seed in (0..<20).map { ShowdownConfig(seed: seed).twist(round: $0) } }
        #expect(Set(many) == Set(ShowdownConfig.twists))
        #expect((0..<30).map { ShowdownConfig(seed: 99).twist(round: $0) }
                == (0..<30).map { ShowdownConfig(seed: 99).twist(round: $0) })
    }

    @Test func theTwistChangesEachRound() {
        let config = config(startingWith: [.doublesOnly, .skip, .triplesOnly])
        var state = ShowdownState(config: config, playerCount: 2)
        #expect(state.twist == .doublesOnly)
        // Round 1, doubles only: a single 1 does not count, D1 does, then D2.
        for dart in [s(1), d(1), d(2)] { state.play(dart) }
        #expect(state.players[0].target == 3 && state.lastVisitHits[0] == [false, true, true])
        for dart in [s(1), s(1), t(1)] { state.play(dart) }
        #expect(state.players[1].target == 1, "Doubles only: singles and triples do not count")
        // Round 2, skip: T3 advances 3 targets.
        #expect(state.round == 1 && state.twist == .skip)
        state.play(t(3))
        #expect(state.players[0].target == 6 && state.currentVisitHits == [true])
        for dart in [Segment.miss, .miss] { state.play(dart) }
        for dart in [d(1), s(3), .miss] { state.play(dart) }
        #expect(state.players[1].target == 4, "D1 skips to 3, then a single 3 counts 1")
        // Round 3, triples only.
        #expect(state.twist == .triplesOnly)
        for dart in [s(6), d(6), t(6)] { state.play(dart) }
        #expect(state.players[0].target == 7)
    }

    @Test func bullAcceptsBothInAllTwists() {
        for twist in ShowdownConfig.twists {
            let config = KlockanConfig(variant: twist)
            #expect(KlockanState.advance(of: .outerBull, target: KlockanState.bullTarget, config: config) == 1)
            #expect(KlockanState.advance(of: .bull, target: KlockanState.bullTarget, config: config) == 1)
        }
    }

    @Test func finishAndPlaces() {
        var state = ShowdownState(config: ShowdownConfig(seed: 11), playerCount: 2)
        // Anna hits each target with a triple (counts in all twists: standard, skip, triples only, but not
        // doubles only), then the bull. Erik misses.
        var guardCount = 0
        while !state.isFinished, guardCount < 2_000 {
            guardCount += 1
            let p = state.currentPlayerIndex
            let target = state.players[p].target
            let dart: Segment = p == 1 ? .miss
                : target == KlockanState.bullTarget ? .bull
                : state.twist == .doublesOnly ? d(target) : t(target)
            state.play(dart)
        }
        #expect(state.isFinished && state.winnerIndices == [0])
        #expect(state.isOver, "2 players: the last player gets the last place")
        #expect(state.placements == [[0], [1]])
        #expect(state.players[1].darts == state.round * 3, "Equal turns: Erik throws the visit of the last round")
    }

    @Test func configValidation() throws {
        #expect(ShowdownConfig(seed: 5).isValid && !ShowdownConfig(seed: -1).isValid)
        let random = ShowdownConfig.random()
        #expect(random.isValid)
        #expect(try JSONDecoder().decode(ShowdownConfig.self, from: JSONEncoder().encode(random)) == random)
        let bad = Data(#"{"seed": -4}"#.utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(ShowdownConfig.self, from: bad) }
    }

    @Test func statistics() throws {
        let config = config(startingWith: [.doublesOnly])
        let anna = UUID()
        var state = ShowdownState(config: config, playerCount: 1)
        var darts: [Segment] = [s(1)]
        state.play(s(1))
        while !state.isFinished {
            let target = state.players[0].target
            let dart: Segment = target == KlockanState.bullTarget ? .bull : state.twist == .doublesOnly ? d(target) : t(target)
            darts.append(dart)
            state.play(dart)
        }
        let input = StatsGameInput(id: UUID(), modeID: ShowdownState.modeID, configData: try JSONEncoder().encode(config),
                                   playerIDs: [anna], date: Date(timeIntervalSinceReferenceDate: 800_000_000), darts: darts)
        let analysis = try #require(GameAnalysis.analyze(input))
        let stats = StatsEngine.playerStats([analysis], filter: StatsFilter(gameType: .showdown, playerIDs: [anna]))[0]
        #expect(stats.showdown.finishDarts == [darts.count])
        #expect(stats.showdownBestDarts == darts.count && stats.showdownAverageDarts == Double(darts.count))
        #expect(stats.showdown.attempts[1] == 2 && stats.showdown.hits[1] == 1, "The single 1 missed in doubles only")
        #expect(stats.wins == 1)
        // Round 1 is doubles only: the ring of the first darts is known (D1).
        let first = try #require(analysis.players[0].targetedDarts.first)
        #expect(first.target == Target(number: 1, ring: .double) && first.level == .known)
        let timeline = StatsEngine.timeline([analysis], filter: StatsFilter(gameType: .showdown, playerIDs: [anna]),
                                            granularity: .game)
        #expect(timeline.map(\.value) == [Double(darts.count)])
    }
}
