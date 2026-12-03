import DartsCore
import Foundation
import SwiftData
import Testing
@testable import Darts

/// Tests for the rematch: same mode, same configuration, the throw order rotated by one.
@MainActor
@Suite struct RematchTests {
    let container: ModelContainer
    let context: ModelContext
    let players: [Player]

    init() throws {
        container = try ModelContainer.makeDarts(inMemory: true)
        context = container.mainContext
        players = ["Anna", "Erik", "Sara"].map { Player(name: $0, colorName: "blue") }
        players.forEach(context.insert)
        try context.save()
    }

    @Test func rematchRotatesThePlayersAndKeepsTheConfig() throws {
        let config = X01Config(startScore: 301, outRule: .straight)
        let first = try GameSession<X01State>.start(config: config, playerIDs: players.map(\.id), context: context)
        first.throwDart(.triple(20))

        let rematch = try ActiveGame.rematch(of: first.game, context: context)
        guard case .x01(let session) = rematch else {
            Issue.record("The rematch is not an X01 game")
            return
        }
        #expect(session.game.id != first.game.id)
        #expect(session.game.playerIDs == [players[1].id, players[2].id, players[0].id])
        #expect(session.config == config)
        #expect(session.game.status == .inProgress)
        #expect(session.dartCount == 0)
        #expect(first.dartCount == 1, "The first game does not change")
    }

    @Test func handicapFollowsThePlayers() throws {
        let config = X01Config(startScore: 501, startScores: [501, 401, 301])
        let first = try GameSession<X01State>.start(config: config, playerIDs: players.map(\.id), context: context)
        #expect(first.state.players.map(\.remaining) == [501, 401, 301])
        guard case .x01(let session) = try ActiveGame.rematch(of: first.game, context: context) else {
            Issue.record("The rematch is not an X01 game")
            return
        }
        // Erik (401), Sara (301), Anna (501).
        #expect(session.config.startScores == [401, 301, 501])
        #expect(session.state.players.map(\.remaining) == [401, 301, 501])
    }

    @Test func rematchOfTheRematchRotatesAgain() throws {
        let first = try GameSession<CricketState>.start(config: CricketConfig(), playerIDs: players.map(\.id),
                                                        context: context)
        let second = try ActiveGame.rematch(of: first.game, context: context)
        guard case .cricket(let secondSession) = second else {
            Issue.record("The rematch is not a Cricket game")
            return
        }
        let third = try ActiveGame.rematch(of: secondSession.game, context: context)
        guard case .cricket(let thirdSession) = third else {
            Issue.record("The rematch is not a Cricket game")
            return
        }
        #expect(thirdSession.game.playerIDs == [players[2].id, players[0].id, players[1].id])
    }

    @Test func rematchWithAnArchivedPlayerIsRefused() throws {
        let first = try GameSession<X01State>.start(config: X01Config(), playerIDs: players.map(\.id), context: context)
        #expect(first.canRematch)
        players[1].isArchived = true
        try context.save()
        #expect(!first.canRematch)
        #expect(throws: GameDataError.self) { try ActiveGame.rematch(of: first.game, context: context) }
    }
}
