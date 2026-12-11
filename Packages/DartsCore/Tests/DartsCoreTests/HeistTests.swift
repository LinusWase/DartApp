import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple

/// The Heist: the team opens the locks before the alarm goes off.
@Suite struct HeistTests {
    /// A seed whose first locks are `targets`, found from `HeistConfig.targets`.
    private func config(locks: Int, alarm: Int, startingWith targets: [Int]) -> HeistConfig {
        let seed = (0...1_000_000).first { HeistConfig(locks: locks, alarm: alarm, seed: $0).targets.starts(with: targets) }!
        return HeistConfig(locks: locks, alarm: alarm, seed: seed)
    }

    @Test func drawIsFrozen() {
        // The draw of stored games must never change. These values come from the first version of the draw.
        #expect(HeistConfig(locks: 8, alarm: 25, seed: 7).targets == Self.frozenSeed7)
    }

    static let frozenSeed7 = [10, 4, 1, 4, 20, 7, 20, 1]

    @Test func theDrawHasNoRepeatsInARow() {
        let all = (0..<200).map { HeistConfig(locks: 10, alarm: 25, seed: $0).targets }
        for targets in all {
            #expect(targets.count == 10)
            #expect(zip(targets, targets.dropFirst()).allSatisfy { $0 != $1 })
            #expect(targets.allSatisfy { (1...20).contains($0) || $0 == 25 })
        }
        #expect(Set(all.flatMap { $0 }).count == 21, "All numbers and the bull occur")
    }

    @Test func marks() {
        #expect(HeistState.marks(of: t(19), target: 19) == 3 && HeistState.marks(of: d(19), target: 19) == 2)
        #expect(HeistState.marks(of: s(3), target: 19) == 0)
        #expect(HeistState.marks(of: .bull, target: 25) == 2 && HeistState.marks(of: .outerBull, target: 25) == 1)
        #expect(HeistState.marks(of: s(25 - 5), target: 25) == 0)
    }

    @Test func marksStayForTheNextPlayer() {
        let config = config(locks: 3, alarm: 10, startingWith: [20, 5])
        var state = HeistState(config: config, playerCount: 2)
        for dart in [s(20), .miss, s(1)] { state.play(dart) }
        #expect(state.lockMarks == 1 && state.alarm == 2 && state.currentPlayerIndex == 1)
        #expect(state.lastVisitHits[0] == [true, false, false])
        // Erik finishes the lock that Anna started. Extra marks are lost.
        let open = state.play(t(20))
        #expect(open?.event == .claimed && state.lastOpenedLock == 0)
        #expect(state.lockIndex == 1 && state.lockMarks == 0 && state.currentTarget == 5)
    }

    @Test func crackTheVault() {
        let config = config(locks: 3, alarm: 10, startingWith: [20, 5])
        let third = config.targets[2]
        var state = HeistState(config: config, playerCount: 2)
        state.play(t(20))
        state.play(t(5))
        let last: Segment = third == 25 ? .bull : t(third)
        if third == 25 { state.play(.outerBull) }
        let outcome = state.play(last)
        #expect(outcome?.event == .gameWon)
        #expect(state.isCracked && state.isOver && state.isFinished)
        #expect(state.placements == [[0, 1]], "The team shares 1st place")
        #expect(state.play(.miss) == nil)
    }

    @Test func theAlarmEndsTheGame() {
        var state = HeistState(config: HeistConfig(locks: 3, alarm: 10, seed: 1), playerCount: 2)
        for _ in 0..<9 { state.play(.miss) }
        #expect(!state.isOver && state.alarmLeft == 1)
        let outcome = state.play(.miss)
        #expect(outcome?.event == .gameWon)
        #expect(state.isOver && state.isFinished && !state.isCracked)
        #expect(state.placements.isEmpty && state.winnerIndices.isEmpty)
        #expect(state.lastDartDecidedPlace, "The result screen shows")
        #expect(state.nextPlace == nil)
    }

    @Test func configValidation() throws {
        #expect(HeistConfig().isValid)
        #expect(!HeistConfig(locks: 2).isValid && !HeistConfig(locks: 11).isValid)
        #expect(!HeistConfig(alarm: 9).isValid && !HeistConfig(alarm: 61).isValid && !HeistConfig(seed: -1).isValid)
        let random = HeistConfig.random(locks: 4, alarm: 30)
        #expect(try JSONDecoder().decode(HeistConfig.self, from: JSONEncoder().encode(random)) == random)
        let bad = Data(#"{"locks": 5, "alarm": 5, "seed": 1}"#.utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(HeistConfig.self, from: bad) }
    }

    @Test func statisticsAndNoHeadToHead() throws {
        let anna = UUID(), erik = UUID()
        func game(_ darts: [Segment], config: HeistConfig, day: Double) throws -> GameAnalysis {
            let input = StatsGameInput(id: UUID(), modeID: HeistState.modeID, configData: try JSONEncoder().encode(config),
                                       playerIDs: [anna, erik], date: Date(timeIntervalSinceReferenceDate: 800_000_000 + day * 86_400),
                                       darts: darts)
            return try #require(GameAnalysis.analyze(input))
        }
        let config = config(locks: 3, alarm: 10, startingWith: [20, 5])
        let third = config.targets[2]
        let won = try game([t(20), t(5)] + (third == 25 ? [.bull, .outerBull] : [t(third)]), config: config, day: 0)
        let lost = try game(Array(repeating: .miss, count: 10), config: config, day: 1)
        let filter = StatsFilter(gameType: .heist, playerIDs: [anna, erik])
        let stats = StatsEngine.playerStats([won, lost], filter: filter)
        #expect(stats[0].heist.games == 2 && stats[0].heistCrackedPercentage == 50)
        #expect(stats[1].heistCrackedPercentage == 50, "The team shares the result")
        #expect(stats[0].wins == 0 && stats[0].gamesPlayed == 2 && stats[0].winPercentage == nil, "A team result is no win")
        #expect(stats[0].heistLocksPercentage == 50, "3 of 6 locks")
        // Anna: 3 darts with a mark in the won game, 6 of the 10 misses in the lost game.
        #expect(stats[0].heist.markDarts == 3 && stats[0].heist.darts == 9)
        // In All Modes, The Heist counts in the games, not in the wins or the win %.
        let all = StatsEngine.playerStats([won, lost], filter: StatsFilter(gameType: .all, playerIDs: [anna]))
        #expect(all[0].gamesPlayed == 2 && all[0].wins == 0 && all[0].winPercentage == nil)
        // The Heist is co-operative: no head-to-head record.
        #expect(StatsEngine.headToHead([won, lost], playerID: anna, filter: filter).isEmpty)
        // The lock is a known target.
        #expect(won.players[0].targetedDarts.first?.target == Target(number: 20, ring: nil))
    }
}
