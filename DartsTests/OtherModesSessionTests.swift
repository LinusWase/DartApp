import DartsCore
import Foundation
import SwiftData
import Testing
@testable import Darts

/// The shared game session with the Cricket, Shanghai, Klockan and Treben engines.
@MainActor
@Suite struct OtherModesSessionTests {
    let container: ModelContainer
    let context: ModelContext
    let ids: [UUID]

    init() throws {
        container = try ModelContainer.makeDarts(inMemory: true)
        context = container.mainContext
        let players = [Player(name: "A", colorName: "red"), Player(name: "B", colorName: "blue")]
        players.forEach(context.insert)
        try context.save()
        ids = players.map(\.id)
    }

    func reload<G: DartGame>(_ session: GameSession<G>) throws -> GameSession<G> {
        let fresh = ModelContext(container)
        let id = session.game.id
        let game = try #require(try fresh.fetch(FetchDescriptor<Game>(predicate: #Predicate { $0.id == id })).first)
        return try GameSession<G>(game: game, context: fresh)
    }

    @Test func cricketWinUndoAndReload() throws {
        let session = try GameSession<CricketState>.start(config: CricketConfig(), playerIDs: ids, context: context)
        #expect(session.game.modeRaw == "cricket")
        let misses: [Segment] = [.miss, .miss, .miss]
        for target: Segment in [.triple(20), .triple(19), .triple(18), .triple(17), .triple(16), .triple(15)] {
            for dart in [target, .miss, .miss] + misses { session.throwDart(dart) }
        }
        session.throwDart(.bull)
        session.throwDart(.outerBull)
        #expect(session.state.winnerIndices == [0])
        #expect(session.game.status == .completed)
        #expect(session.game.winnerIDs == [ids[0]])
        #expect(try reload(session).state == session.state)
        session.undo()
        #expect(session.game.status == .inProgress && session.game.winnerIDs.isEmpty)
        #expect(try reload(session).state == session.state)
    }

    @Test func shanghaiSharedWinStoresAllWinners() throws {
        let session = try GameSession<ShanghaiState>.start(config: ShanghaiConfig(), playerIDs: ids, context: context)
        for _ in 0..<(7 * 6) { session.throwDart(.miss) }
        #expect(session.state.winnerIndices == [0, 1])
        #expect(session.game.winnerIDs == ids)
        #expect(session.winnerNames == "A and B")
    }

    @Test func coloursKeepsItsColoursAfterReloadAndRematch() throws {
        let config = ColoursConfig.random(rounds: 2)
        let session = try GameSession<ColoursState>.start(config: config, playerIDs: ids, context: context)
        #expect(session.game.modeRaw == "colours")
        session.throwDart(.double(20))
        #expect(try reload(session).state == session.state)
        #expect(try reload(session).state.colours == config.colours)
        for _ in 0..<11 { session.throwDart(.miss) }
        #expect(session.game.status == .completed)
        session.undo()
        #expect(session.game.status == .inProgress)
        session.throwDart(.miss)
        // A rematch draws new colours with the same number of rounds.
        guard case .colours(let rematch) = try ActiveGame.rematch(of: session.game, context: context) else {
            Issue.record("The rematch is not a Colours game")
            return
        }
        #expect(rematch.state.config.rounds == 2)
        #expect(rematch.game.playerIDs == [ids[1], ids[0]])
    }

    @Test func klockanSessionAndActiveGameLoad() throws {
        let session = try GameSession<KlockanState>.start(config: KlockanConfig(variant: .skip), playerIDs: ids,
                                                          context: context)
        session.throwDart(.triple(1))
        #expect(session.state.players[0].target == 4)
        let loaded = try ActiveGame(game: session.game, context: ModelContext(container))
        guard case .klockan(let again) = loaded else {
            Issue.record("Wrong mode")
            return
        }
        #expect(again.state == session.state)
    }

    @Test func showdownKeepsItsTwistsAfterReloadAndRematch() throws {
        let config = ShowdownConfig.random()
        let session = try GameSession<ShowdownState>.start(config: config, playerIDs: ids, context: context)
        #expect(session.game.modeRaw == "showdown")
        for dart: Segment in [.double(1), .triple(2), .single(3), .miss] { session.throwDart(dart) }
        let again = try reload(session)
        #expect(again.state == session.state)
        #expect(again.state.twist == config.twist(round: 0))
        guard case .showdown(let loaded) = try ActiveGame(game: session.game, context: ModelContext(container)) else {
            Issue.record("Wrong mode")
            return
        }
        #expect(loaded.state == session.state)
        guard case .showdown(let rematch) = try ActiveGame.rematch(of: session.game, context: context) else {
            Issue.record("The rematch is not a Showdown game")
            return
        }
        #expect(rematch.game.playerIDs == [ids[1], ids[0]])
    }

    @Test func checkoutClashCompletesAndRematchKeepsTheLevel() throws {
        let config = CheckoutClashConfig.random(rounds: 1, level: .hard)
        let session = try GameSession<CheckoutClashState>.start(config: config, playerIDs: ids, context: context)
        #expect(session.game.modeRaw == "checkoutClash")
        for dart: Segment in [.triple(20), .miss, .miss, .miss, .miss] { session.throwDart(dart) }
        #expect(session.game.status == .inProgress)
        session.throwDart(.miss)
        #expect(session.game.status == .completed && session.game.winnerIDs == [ids[0]])
        #expect(try reload(session).state == session.state)
        session.undo()
        #expect(session.game.status == .inProgress)
        session.throwDart(.miss)
        guard case .checkoutClash(let rematch) = try ActiveGame.rematch(of: session.game, context: context) else {
            Issue.record("The rematch is not a Checkout Clash game")
            return
        }
        #expect(rematch.state.config.level == .hard && rematch.state.config.rounds == 1)
    }

    @Test func cartographerWinUndoAndReload() throws {
        let session = try GameSession<CartographerState>.start(config: CartographerConfig(), playerIDs: ids, context: context)
        #expect(session.game.modeRaw == "cartographer")
        session.throwDart(.double(20))
        #expect(session.feedback.kind == .claimed)
        for dart: Segment in [.double(1), .double(18), .miss, .miss, .miss, .double(4)] { session.throwDart(dart) }
        #expect(session.game.status == .completed && session.game.winnerIDs == [ids[0]])
        #expect(try reload(session).state == session.state)
        session.undo()
        #expect(session.game.status == .inProgress && session.state.owners[4] == nil)
        guard case .cartographer(let loaded) = try ActiveGame(game: session.game, context: ModelContext(container)) else {
            Issue.record("Wrong mode")
            return
        }
        #expect(loaded.state == session.state)
    }

    @Test func doubleOrNothingBankUndoAndReload() throws {
        let session = try GameSession<DoubleOrNothingState>.start(config: DoubleOrNothingConfig(rounds: 1),
                                                                  playerIDs: Array(ids.prefix(2)), context: context)
        #expect(session.game.modeRaw == "doubleOrNothing")
        session.throwDart(.triple(20))
        session.bank()
        #expect(session.feedback.kind == .claimed && session.state.players[0].total == 60)
        #expect(session.game.sortedDarts.map(\.bankedAfter) == [true])
        #expect(try reload(session).state == session.state, "The bank is part of the stored log")

        // Undo removes the bank first, then the dart.
        session.undo()
        #expect(session.feedback.undoneBank && session.state.pot == 60 && session.state.canBank)
        #expect(session.game.sortedDarts.map(\.bankedAfter) == [false] && session.dartCount == 1)
        session.bank()
        // Erik banks and ends the game.
        session.throwDart(.single(20))
        session.bank()
        #expect(session.game.status == .completed && session.showsResult)
        #expect(session.game.winnerIDs == [ids[0]])
        #expect(try reload(session).state == session.state)
        session.undo()
        #expect(session.game.status == .inProgress && session.game.winnerIDs.isEmpty && session.state.canBank)

        // Undo Last Visit removes Erik's dart and its bank together.
        session.bank()
        session.undoVisit()
        #expect(session.dartCount == 1 && session.state.currentPlayerIndex == 1 && session.state.pot == 0)
        #expect(session.game.status == .inProgress)
        #expect(try reload(session).state == session.state)
        session.throwDart(.single(20))

        // The statistics use the banks.
        session.bank()
        let analysis = try #require(GameAnalysis.analyze(session.statsInput()))
        #expect(analysis.players.map { $0.doubleOrNothing?.totalScore } == [60, 20])
    }

    @Test func heistLossCompletesWithoutWinners() throws {
        let session = try GameSession<HeistState>.start(config: HeistConfig(locks: 3, alarm: 10, seed: 1), playerIDs: ids,
                                                        context: context)
        #expect(session.game.modeRaw == "heist")
        for _ in 0..<9 { session.throwDart(.miss) }
        #expect(session.game.status == .inProgress && !session.showsResult)
        session.throwDart(.miss)
        #expect(session.game.status == .completed && session.game.winnerIDs.isEmpty && session.showsResult)
        #expect(session.winnerNames.isEmpty)
        #expect(try reload(session).state == session.state)
        session.undo()
        #expect(session.game.status == .inProgress && session.game.completedAt == nil)
        session.throwDart(.miss)
        guard case .heist(let rematch) = try ActiveGame.rematch(of: session.game, context: context) else {
            Issue.record("The rematch is not a Heist game")
            return
        }
        #expect(rematch.state.config.locks == 3 && rematch.state.config.alarm == 10)
    }

    @Test func trebenKnockOutCompletesTheGame() throws {
        let session = try GameSession<TrebenState>.start(config: TrebenConfig(lives: 1), playerIDs: ids, context: context)
        #expect(session.game.modeRaw == "treben")
        for dart: Segment in [.triple(20), .miss, .miss, .single(1), .miss, .miss] { session.throwDart(dart) }
        #expect(session.state.winnerIndices == [0])
        #expect(session.game.status == .completed)
        #expect(session.game.winnerIDs == [ids[0]])
        #expect(try reload(session).state == session.state)
        session.undo()
        #expect(session.game.status == .inProgress)
        let loaded = try ActiveGame(game: session.game, context: ModelContext(container))
        guard case .treben(let again) = loaded else {
            Issue.record("Wrong mode")
            return
        }
        #expect(again.state == session.state)
    }

    @Test func sessionRejectsWrongMode() throws {
        let session = try GameSession<ShanghaiState>.start(config: ShanghaiConfig(), playerIDs: ids, context: context)
        #expect(throws: GameDataError.self) { try GameSession<CricketState>(game: session.game, context: context) }
    }

    @Test func summaries() {
        #expect(CricketConfig().summary == "Cricket · 20 rounds")
        #expect(CricketConfig(cutThroat: true, roundLimit: nil).summary == "Cricket · Cut-throat · No round limit")
        #expect(ShanghaiConfig(rounds: 20).summary == "Shanghai · 20 rounds")
        #expect(KlockanConfig().summary == "Klockan")
        #expect(TrebenConfig().summary == "Treben · 3 lives")
        #expect(TrebenConfig(lives: 1).summary == "Treben · 1 life")
        #expect(KlockanConfig(variant: .doublesOnly).summary == "Klockan · Doubles only")
    }
}

/// The stored setup keys must never change, or the app forgets the last settings.
@MainActor
@Suite struct SettingsKeyTests {
    @Test func setupKeysKeepTheirStrings() {
        #expect(SettingsKeys.setup("x01", "lastConfig") == "setup.x01.lastConfig")
        #expect(SettingsKeys.setup("x01", "lastPlayers") == "setup.x01.lastPlayers")
        #expect(SettingsKeys.setup("x01", "randomOrder") == "setup.x01.randomOrder")
        #expect(SettingsKeys.setup(CricketState.modeID, "lastConfig") == "setup.cricket.lastConfig")
        #expect(SettingsKeys.hapticsEnabled == "settings.hapticsEnabled")
    }
}

/// Play on for places after the first winner.
@MainActor
@Suite struct PlayOnSessionTests {
    let container: ModelContainer
    let context: ModelContext
    let ids: [UUID]

    init() throws {
        container = try ModelContainer.makeDarts(inMemory: true)
        context = container.mainContext
        let players = ["A", "B", "C"].map { Player(name: $0, colorName: "red") }
        players.forEach(context.insert)
        try context.save()
        ids = players.map(\.id)
    }

    @Test func x01PlayOnKeepsTheWinnerAndShowsTheResultAtEachPlace() throws {
        let session = try GameSession<X01State>.start(config: X01Config(startScore: 101), playerIDs: ids, context: context)
        for dart: Segment in [.triple(20), .single(1), .double(20)] { session.throwDart(dart) }
        #expect(session.game.status == .completed)
        #expect(session.game.winnerIDs == [ids[0]])
        let completedAt = try #require(session.game.completedAt)
        #expect(session.showsResult)
        #expect(session.state.nextPlace == 2)

        session.continuePlaying()
        #expect(!session.showsResult)
        for dart: Segment in [.triple(20), .single(1), .double(20)] { session.throwDart(dart) }
        #expect(session.feedback.kind == .placed)
        #expect(session.lastPlacementText == "B takes 2nd place.", "Not C, who gets 3rd automatically")
        #expect(session.showsResult)
        #expect(session.state.isOver)
        #expect(session.state.placements == [[0], [1], [2]])
        #expect(session.game.winnerIDs == [ids[0]], "Only 1st place is the winner")
        #expect(session.game.completedAt == completedAt, "The completion time is the 1st place")

        // The backup accepts darts after the win.
        let backup = try BackupService.makeBackup(context: context)
        _ = try BackupService.read(try backup.encoded())

        // Undo a play-on dart: the game stays completed.
        session.undo()
        #expect(session.game.status == .completed)
        #expect(!session.showsResult)
        // Undo back to the winning dart, then once more: in progress again.
        session.undo(); session.undo()
        #expect(session.showsResult)
        session.undo()
        #expect(session.game.status == .inProgress)
        #expect(session.game.winnerIDs.isEmpty)
        #expect(!session.showsResult)
    }

    @Test func twoPlayersHaveNoContinue() throws {
        let session = try GameSession<X01State>.start(config: X01Config(startScore: 40), playerIDs: Array(ids.prefix(2)),
                                                      context: context)
        session.throwDart(.double(20))
        #expect(session.state.isOver)
        #expect(session.state.nextPlace == nil)
        #expect(session.showsResult)
    }
}
