import DartsCore
import Foundation
import SwiftData
import Testing
@testable import Darts

/// Tests for the persistence of X01 games: the dart log is the only truth.
@MainActor
@Suite struct X01GameViewModelTests {
    let container: ModelContainer
    let context: ModelContext
    let players: [Player]

    init() throws {
        container = try ModelContainer.makeDarts(inMemory: true)
        context = container.mainContext
        players = [Player(name: "A", colorName: "red"), Player(name: "B", colorName: "blue")]
        players.forEach(context.insert)
        try context.save()
    }

    func start(_ config: X01Config) throws -> X01GameViewModel {
        try X01GameViewModel.start(config: config, playerIDs: players.map(\.id), context: context)
    }

    /// Loads the game again from a new context, as after a restart of the app.
    func reload(_ model: X01GameViewModel) throws -> X01GameViewModel {
        let fresh = ModelContext(container)
        let id = model.game.id
        let game = try #require(try fresh.fetch(FetchDescriptor<Game>(predicate: #Predicate { $0.id == id })).first)
        return try X01GameViewModel(game: game, context: fresh)
    }

    @Test func dartIsSavedWithItsPosition() throws {
        let model = try start(X01Config())
        model.throwDart(.triple(20))
        model.throwDart(.single(20))
        model.throwDart(.single(1))
        model.throwDart(.double(5))
        let fresh = ModelContext(container)
        let darts = try fresh.fetch(FetchDescriptor<DartThrow>(sortBy: [SortDescriptor(\.sequence)]))
        #expect(darts.map(\.segmentCode) == ["T20", "S20", "S1", "D5"])
        #expect(darts.map(\.sequence) == [0, 1, 2, 3])
        #expect(darts.map(\.playerID) == [players[0].id, players[0].id, players[0].id, players[1].id])
        #expect(darts.map(\.dartInVisit) == [0, 1, 2, 0])
        #expect(darts.allSatisfy { $0.game?.id == model.game.id })
    }

    @Test func shownSuggestionIsSavedWithTheDart() throws {
        let model = try start(X01Config(startScore: 101))
        #expect(model.suggestedNextTarget == nil)
        model.suggestedNextTarget = .triple(20)
        model.throwDart(.triple(19))
        model.suggestedNextTarget = nil
        model.throwDart(.single(1))
        let darts = try ModelContext(container).fetch(FetchDescriptor<DartThrow>(sortBy: [SortDescriptor(\.sequence)]))
        #expect(darts.map(\.suggestedTargetCode) == ["T20", nil])
    }

    @Test func reloadGivesTheSameState() throws {
        let model = try start(X01Config(startScore: 301, inRule: .double, format: MatchFormat(legs: .firstTo(2))))
        let darts: [Segment] = [.single(20), .double(10), .triple(20), .triple(19), .miss, .bounceOut, .bull, .single(5)]
        for dart in darts { model.throwDart(dart) }
        #expect(try reload(model).state == model.state)
    }

    @Test func undoRemovesTheLastDartAcrossVisits() throws {
        let model = try start(X01Config())
        for dart: Segment in [.triple(20), .triple(20), .triple(20), .single(1)] { model.throwDart(dart) }
        #expect(model.state.currentPlayerIndex == 1)
        model.undo()
        #expect(model.state.currentPlayerIndex == 1)
        #expect(model.state.currentVisit.count == 0)
        model.undo()
        #expect(model.state.currentPlayerIndex == 0)
        #expect(model.state.players[0].remaining == 381)
        #expect(model.dartCount == 2)
        #expect(try reload(model).state == model.state)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<DartThrow>()) == 2)
    }

    @Test func undoVisitRemovesTheDartsOfTheLastVisit() throws {
        let model = try start(X01Config())
        for dart: Segment in [.triple(20), .triple(20), .triple(20), .single(1), .single(5)] { model.throwDart(dart) }
        // The last visit is the open visit of player B: 2 darts.
        #expect(model.lastVisitDartCount == 2)
        model.undoVisit()
        #expect(model.dartCount == 3 && model.state.currentPlayerIndex == 1 && model.state.currentVisit.count == 0)
        #expect(model.feedback.undone == [.single(1), .single(5)])
        // Now the last visit is the complete 180 of player A.
        #expect(model.lastVisitDartCount == 3)
        model.undoVisit()
        #expect(model.dartCount == 0 && model.state.players[0].remaining == 501)
        #expect(!model.canUndo && model.lastVisitDartCount == 0)
        model.undoVisit()
        #expect(model.dartCount == 0)
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<DartThrow>()) == 0)
    }

    @Test func undoVisitReopensACompletedGame() throws {
        let model = try start(X01Config(startScore: 60))
        for dart: Segment in [.single(20), .double(20)] { model.throwDart(dart) }
        #expect(model.game.status == .completed && model.showsResult)
        model.undoVisit()
        #expect(model.dartCount == 0 && model.game.status == .inProgress && model.game.winnerIDs.isEmpty)
        #expect(model.game.completedAt == nil)
    }

    @Test func undoVisitOfThreeDartsGivesTheReloadedState() throws {
        let model = try start(X01Config())
        for dart: Segment in [.triple(20), .triple(19), .single(5), .single(1), .single(1), .single(1)] { model.throwDart(dart) }
        model.undoVisit()
        #expect(model.dartCount == 3 && model.state.currentPlayerIndex == 1)
        #expect(try reload(model).state == model.state)
    }

    @Test func undoVisitInCricket() throws {
        let cricket = try GameSession<CricketState>.start(config: CricketConfig(), playerIDs: players.map(\.id),
                                                          context: context)
        for dart: Segment in [.triple(20), .single(20), .miss, .single(19)] { cricket.throwDart(dart) }
        #expect(cricket.lastVisitDartCount == 1)
        cricket.undoVisit()
        #expect(cricket.dartCount == 3 && cricket.state.currentPlayerIndex == 1)
        #expect(cricket.lastVisitDartCount == 3)
        cricket.undoVisit()
        #expect(cricket.dartCount == 0 && cricket.state.currentPlayerIndex == 0)
    }

    @Test func undoVisitStopsAtTheLegStart() throws {
        // A won leg, then 1 dart of the next leg: the visit is only that dart.
        let model = try start(X01Config(startScore: 40, format: MatchFormat(legs: .firstTo(2))))
        model.throwDart(.double(20))
        model.throwDart(.single(20))
        #expect(model.lastVisitDartCount == 1)
        model.undoVisit()
        #expect(model.dartCount == 1)
        #expect(try reload(model).state == model.state)
    }

    @Test func winningCompletesTheGameAndUndoReopensIt() throws {
        let model = try start(X01Config(startScore: 40))
        model.throwDart(.double(20))
        #expect(model.state.isFinished)
        #expect(model.game.status == .completed)
        #expect(model.game.winnerIDs == [players[0].id])
        #expect(model.game.completedAt != nil)
        model.undo()
        #expect(!model.state.isFinished)
        #expect(model.game.status == .inProgress)
        #expect(model.game.winnerIDs.isEmpty)
        #expect(model.game.completedAt == nil)
        #expect(try reload(model).game.status == .inProgress)
    }

    @Test func dartsAfterTheWinAreIgnored() throws {
        let model = try start(X01Config(startScore: 40))
        model.throwDart(.double(20))
        model.throwDart(.single(1))
        #expect(model.dartCount == 1)
    }

    @Test func discardDeletesTheGameAndItsDarts() throws {
        let model = try start(X01Config())
        model.throwDart(.single(20))
        model.throwDart(.single(19))
        #expect(model.discard())
        let fresh = ModelContext(container)
        #expect(try fresh.fetchCount(FetchDescriptor<Game>()) == 0)
        #expect(try fresh.fetchCount(FetchDescriptor<DartThrow>()) == 0)
        #expect(try fresh.fetchCount(FetchDescriptor<Player>()) == 2)
    }

    @Test func unknownSegmentCodeFailsToLoadWithoutDataLoss() throws {
        let model = try start(X01Config())
        model.throwDart(.single(20))
        let dart = try #require(try context.fetch(FetchDescriptor<DartThrow>()).first)
        dart.segmentCode = "X99"
        try context.save()
        #expect(throws: GameDataError.self) { try reload(model) }
        #expect(try ModelContext(container).fetchCount(FetchDescriptor<DartThrow>()) == 1)
    }

    @Test func legWonBannerShowsUntilTheNextDart() throws {
        let model = try start(X01Config(startScore: 40, format: MatchFormat(legs: .firstTo(2), sets: .firstTo(2))))
        #expect(LegWonBanner.text(for: model.state, players: model.players) == nil)
        model.throwDart(.double(20))
        #expect(LegWonBanner.text(for: model.state, players: model.players) == "Leg to A · 40 checkout · 1 dart")
        model.throwDart(.single(1))
        #expect(LegWonBanner.text(for: model.state, players: model.players) == nil)
        model.undo()
        #expect(LegWonBanner.text(for: model.state, players: model.players) != nil)
        model.undo()
        #expect(LegWonBanner.text(for: model.state, players: model.players) == nil, "Undo of the winning dart")
        // A won set: A wins leg 1, B wins leg 2 (B starts), A wins leg 3 and the set.
        for dart: Segment in [.double(20), .double(20), .double(20)] { model.throwDart(dart) }
        #expect(LegWonBanner.text(for: model.state, players: model.players) == "Set to A · 40 checkout · 1 dart")
    }

    @Test func summaryText() {
        let config = X01Config(startScore: 501, inRule: .double, outRule: .double,
                               format: MatchFormat(legs: .bestOf(5), sets: .firstTo(2)))
        #expect(config.summary == "501 · Double In · Double Out · First to 2 sets · Best of 5 legs")
        #expect(X01Config().summary == "501 · Double Out · First to 1 leg")
    }
}
