import DartsCore
import Foundation
import SwiftData
import Testing
@testable import Darts

/// The shared game session with the training engines.
@MainActor
@Suite struct TrainingSessionTests {
    let container: ModelContainer
    let context: ModelContext
    let id: UUID

    init() throws {
        container = try ModelContainer.makeDarts(inMemory: true)
        context = container.mainContext
        let player = Player(name: "Anna", colorName: "red")
        context.insert(player)
        try context.save()
        id = player.id
    }

    func reload<G: DartGame>(_ session: GameSession<G>) throws -> GameSession<G> {
        let fresh = ModelContext(container)
        let gameID = session.game.id
        let game = try #require(try fresh.fetch(FetchDescriptor<Game>(predicate: #Predicate { $0.id == gameID })).first)
        return try GameSession<G>(game: game, context: fresh)
    }

    @Test func drillCompletesAndReloads() throws {
        let session = try GameSession<DrillState>.start(config: TargetPractice.specific(.double(16)), playerIDs: [id],
                                                        context: context)
        #expect(session.game.modeRaw == "drill")
        #expect(session.game.mode?.isTraining == true)
        for _ in 0..<29 { session.throwDart(.double(16)) }
        #expect(session.game.status == .inProgress)
        session.throwDart(.single(16))
        #expect(session.game.status == .completed)
        #expect(session.showsResult)
        #expect(session.state.score == 29 * 3 + 1)
        #expect(try reload(session).state == session.state)
        session.undo()
        #expect(session.game.status == .inProgress)
        let loaded = try ActiveGame(game: session.game, context: ModelContext(container))
        guard case .drill(let again) = loaded else {
            Issue.record("Wrong mode")
            return
        }
        #expect(again.state == session.state)
    }

    @Test func checkoutTrainerStoresTheShownSuggestion() throws {
        let config = CheckoutTrainerConfig(numbers: [50], dartLimit: 3)
        let session = try GameSession<CheckoutTrainerState>.start(config: config, playerIDs: [id], context: context)
        session.suggestedNextTarget = .single(10)
        session.throwDart(.single(10))
        session.suggestedNextTarget = .double(20)
        session.throwDart(.double(20))
        #expect(session.game.status == .completed)
        #expect(session.statsInput().suggestedTargets == [.single(10), .double(20)])
        let analysis = try #require(GameAnalysis.analyze(session.statsInput()))
        #expect(analysis.player(id)?.training?.conversion == Proportion(successes: 1, attempts: 1))
        let loaded = try ActiveGame(game: session.game, context: ModelContext(container))
        guard case .checkoutTrainer = loaded else {
            Issue.record("Wrong mode")
            return
        }
    }

    @Test func scoringDrillLoads() throws {
        let session = try GameSession<ScoringDrillState>.start(config: ScoringDrillConfig(visits: 3, targetAverage: 40),
                                                               playerIDs: [id], context: context)
        for _ in 0..<9 { session.throwDart(.single(20)) }
        #expect(session.state.isBeaten)
        #expect(session.game.status == .completed)
        let loaded = try ActiveGame(game: session.game, context: ModelContext(container))
        guard case .scoringDrill(let again) = loaded else {
            Issue.record("Wrong mode")
            return
        }
        #expect(again.state == session.state)
    }

    @Test func dailyAgainUsesToday() throws {
        let old = DailyChallenge.config(forDay: 20200101)
        let session = try GameSession<DrillState>.start(config: old, playerIDs: [id], context: context)
        let again = try ActiveGame.rematch(of: session.game, context: context)
        guard case .drill(let new) = again else {
            Issue.record("Wrong mode")
            return
        }
        #expect(new.config.day == DailyChallenge.dayKey(for: .now))
        // Other drills keep their targets.
        let practice = try GameSession<DrillState>.start(config: TargetPractice.specific(.triple(19)), playerIDs: [id],
                                                         context: context)
        guard case .drill(let repeated) = try ActiveGame.rematch(of: practice.game, context: context) else {
            Issue.record("Wrong mode")
            return
        }
        #expect(repeated.config == practice.config)
    }

    @Test func threeDartAgainHasANewOrder() throws {
        let first = ThreeDartChallenge.config(.hard, seed: 1)
        let session = try GameSession<DrillState>.start(config: first, playerIDs: [id], context: context)
        // A new random order can be equal by chance; 5 tries make this test stable.
        var configs: [DrillConfig] = []
        for _ in 0..<5 {
            guard case .drill(let again) = try ActiveGame.rematch(of: session.game, context: context) else {
                Issue.record("Wrong mode")
                return
            }
            configs.append(again.config)
        }
        #expect(configs.allSatisfy { $0.difficulty == .hard && $0.kind == .threeDart && $0.isValid })
        #expect(configs.contains { $0.targets != first.targets })
    }

    @Test func summaries() {
        #expect(TargetPractice.specific(.double(16)).summary == "Target Practice · D16")
        #expect(ThreeDartChallenge.config(.hard, seed: 1).summary == "Three-Dart Challenge · Hard")
        #expect(DailyChallenge.config(forDay: 20261203).summary == "Daily Challenge · Doubles Clock")
        #expect(CheckoutTrainerConfig(numbers: [40], dartLimit: 9, difficulty: .easy).summary
                == "Checkout Trainer · Easy · 9 darts")
        #expect(ScoringDrillConfig(visits: 10, targetAverage: 55.4).summary.hasPrefix("Beat Your Average · 10 visits"))
        #expect(GameMode.games.allSatisfy { !$0.isTraining })
        #expect(GameMode.allCases.filter(\.isTraining) == [.drill, .checkoutTrainer, .scoringDrill])
    }
}
