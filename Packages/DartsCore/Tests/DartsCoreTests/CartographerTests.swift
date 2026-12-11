import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple
private let misses: [Segment] = [.miss, .miss, .miss]

/// Dart Cartographer: claim wedges with 2 marks, connect neighbouring wedges to win.
@Suite struct CartographerTests {
    @Test func claimWithTwoMarks() {
        var state = CartographerState(config: CartographerConfig(), playerCount: 2)
        #expect(state.play(s(20))?.event == .scored)
        #expect(state.marks[0][20] == 1 && state.owners[20] == nil)
        let claim = state.play(s(20))
        #expect(claim?.event == .claimed && state.owners[20] == 0 && state.lastClaimedNumber == 20)
        // A double claims at once. A dart in a claimed wedge does nothing.
        state.play(d(1))
        #expect(state.owners[1] == 0 && state.currentPlayerIndex == 1)
        #expect(state.play(t(20))?.points == 0 && state.owners[20] == 0)
        // The bull and a miss do nothing.
        #expect(state.play(.bull)?.points == 0 && state.play(.miss)?.points == 0)
        #expect(state.lastVisits[1]?.points == 0)
    }

    @Test func marksAreOwnedByEachPlayer() {
        var state = CartographerState(config: CartographerConfig(), playerCount: 2)
        for dart in [s(5), .miss, .miss] { state.play(dart) }
        for dart in [s(5), s(5), .miss] { state.play(dart) }
        #expect(state.owners[5] == 1, "Erik claims 5: Anna's mark does not count for Erik")
        #expect(state.marks[0][5] == 1)
    }

    @Test func twoPlayersNeedFourInARow() {
        // Anna claims 20, 1, 18 and 4 (neighbours on the board). Erik misses.
        var state = CartographerState(config: CartographerConfig(), playerCount: 2)
        #expect(state.chainToWin == 4)
        for dart in [d(20), d(1), d(18)] { state.play(dart) }
        #expect(state.longestChain(of: 0) == 3 && !state.isFinished)
        for dart in misses { state.play(dart) }
        let win = state.play(t(4))
        #expect(win?.event == .gameWon && state.isOver && state.placements == [[0], [1]])
        #expect(state.play(.miss) == nil, "No darts after the end")
    }

    @Test func chainWrapsOverTwentyAndFive() {
        var state = CartographerState(config: CartographerConfig(), playerCount: 3)
        #expect(state.chainToWin == 3)
        for dart in [d(12), d(5), .miss] { state.play(dart) }
        for dart in misses + misses { state.play(dart) }
        #expect(state.longestChain(of: 0) == 2)
        state.play(d(20))
        #expect(state.longestChain(of: 0) == 3 && state.winnerIndices == [0])
        // The other players place by chain, then wedges: equal players share.
        #expect(state.placements == [[0], [1, 2]])
    }

    @Test func blockedBoardEndsTheGame() {
        // 2 players, chain of 4. The wedges alternate between Anna and Erik, so nobody can make 4 in a row.
        var state = CartographerState(config: CartographerConfig(), playerCount: 2)
        let order = DartboardLayout.order
        var anna = order.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)
        var erik = order.enumerated().filter { $0.offset % 2 == 1 }.map(\.element)
        while !state.isOver, !(anna.isEmpty && erik.isEmpty) {
            let list = state.currentPlayerIndex == 0 ? anna : erik
            let darts: [Segment] = list.prefix(3).map { d($0) } + Array(repeating: .miss, count: max(0, 3 - list.count))
            if state.currentPlayerIndex == 0 { anna = Array(anna.dropFirst(3)) } else { erik = Array(erik.dropFirst(3)) }
            for dart in darts where !state.isOver { state.play(dart) }
        }
        #expect(state.isOver)
        #expect(state.longestChain(of: 0) == 1 && state.longestChain(of: 1) == 1)
        // Both have 1 as the longest chain and the same wedges when the board is full, or the blocked check ended
        // the game earlier: the places follow chain, then wedges.
        #expect(state.placements.flatMap { $0 }.sorted() == [0, 1])
        #expect(!state.canStillConnect(0) && !state.canStillConnect(1))
    }

    @Test func canStillConnect() {
        var state = CartographerState(config: CartographerConfig(), playerCount: 3)
        #expect(state.canStillConnect(0))
        // Erik claims every third wedge: no run of 3 free wedges is left for Anna or Sara.
        for dart in misses { state.play(dart) }
        let order = DartboardLayout.order
        let erik = order.indices.filter { $0 % 3 == 0 }.map { order[$0] }  // 7 wedges
        var claimed = 0
        while claimed < erik.count, !state.isOver {
            if state.currentPlayerIndex == 1 {
                for _ in 0..<3 where !state.isOver {
                    let dart: Segment = claimed < erik.count ? d(erik[claimed]) : .miss
                    if claimed < erik.count { claimed += 1 }
                    state.play(dart)
                }
            } else {
                for dart in misses { state.play(dart) }
            }
        }
        // Positions 0, 3, 6, … 18 are Erik's: no two of them are neighbours. The free runs have 1 or 2 wedges.
        #expect(state.longestChain(of: 1) == 1)
        #expect(!state.canStillConnect(0) && !state.canStillConnect(2))
        #expect(state.canStillConnect(1), "Erik can still connect 3 over his own and free wedges")
        #expect(!state.isOver)
    }

    @Test func statistics() throws {
        let anna = UUID(), erik = UUID()
        let darts: [Segment] = [d(20), d(1), d(18)] + misses + [t(4)]
        let input = StatsGameInput(id: UUID(), modeID: CartographerState.modeID,
                                   configData: try JSONEncoder().encode(CartographerConfig()),
                                   playerIDs: [anna, erik], date: Date(timeIntervalSinceReferenceDate: 800_000_000), darts: darts)
        let analysis = try #require(GameAnalysis.analyze(input))
        let stats = StatsEngine.playerStats([analysis], filter: StatsFilter(gameType: .cartographer, playerIDs: [anna, erik]))
        #expect(stats[0].cartographer.wedges == 4 && stats[0].cartographerWedgesPerGame == 4)
        #expect(stats[0].cartographerDartsPerWedge == 1 && stats[0].cartographer.bestChain == 4)
        #expect(stats[1].cartographerWedgesPerGame == 0 && stats[1].cartographerDartsPerWedge == nil)
        #expect(stats[0].wins == 1 && stats[1].wins == 0)
    }
}
