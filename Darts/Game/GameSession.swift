import DartsCore
import Foundation
import Observation
import SwiftData
import SwiftUI

/// A haptic or visual signal for one change in a game. `id` changes each time, so that
/// the same kind twice in a row also triggers.
struct GameFeedback: Equatable {
    enum Kind: Equatable { case dart, bust, legWon, setWon, playerFinished, lifeLost, knockedOut, attemptFailed, pointScored, claimed, matchWon, placed, undo }
    var id = 0
    var kind = Kind.dart
    /// The player who threw the dart (for undo: the player of the removed dart).
    var playerIndex = 0
    /// For undo: the removed darts, in throw order (1 dart, or the darts of the last visit).
    var undone: [Segment] = []
    /// For undo: true when the undo removed a bank (Double or Nothing), not a dart.
    var undoneBank = false
}

/// The view model of a running game of any mode.
///
/// The dart log in SwiftData is the only truth. The session applies each new dart to the cached
/// state and saves the dart at once. Undo deletes the last dart and replays the log.
@Observable
final class GameSession<State: DartGame>: Identifiable {
    let game: Game
    let config: State.Config
    /// The players in throw order.
    let players: [PlayerSnapshot]
    private(set) var state: State
    private(set) var feedback = GameFeedback()
    /// The last error of a save. The view shows it.
    var errorMessage: String?
    /// The dart count when the user chose to play on for the next place. The board shows again.
    private(set) var continuedAtDartCount: Int?
    /// The next dart of the checkout route that the game screen shows now, or `nil`. X01 and the checkout
    /// trainer only: the view
    /// keeps it equal to the shown route, and `throwDart` stores it with the dart (`DartThrow.suggestedTargetCode`).
    @ObservationIgnored var suggestedNextTarget: Segment?

    private let context: ModelContext
    private var darts: [DartThrow]
    private var segments: [Segment]
    /// The stored suggestion of each dart, as plain values (a SwiftData property read is slow).
    private var suggestions: [Segment?]
    /// The index of each dart that the player banked after (Double or Nothing).
    private var banks: Set<Int>

    var id: UUID { game.id }

    /// Loads a game and replays its dart log.
    init(game: Game, context: ModelContext) throws {
        guard game.modeRaw == State.modeID else { throw GameDataError.unknownMode(game.modeRaw) }
        self.game = game
        self.context = context
        let config: State.Config = try game.decodedConfig()
        guard config.isValid(playerCount: game.playerIDs.count), State.playerCountRange.contains(game.playerIDs.count) else {
            throw GameDataError.badConfig
        }
        self.config = config
        let stored = try context.fetch(FetchDescriptor<Player>())
        let byID = Dictionary(stored.map { ($0.id, PlayerSnapshot($0)) }, uniquingKeysWith: { first, _ in first })
        players = game.playerIDs.map { byID[$0] ?? .unknown(id: $0) }
        let sorted = game.sortedDarts
        let loaded = try game.segments(of: sorted)
        darts = sorted
        segments = loaded
        suggestions = sorted.map { $0.suggestedTargetCode.flatMap(Segment.init(code:)) }
        // Only Double or Nothing has banks, so the other modes do not read that property.
        let banked = State.modeID == DoubleOrNothingState.modeID ? Set(sorted.indices.filter { sorted[$0].bankedAfter }) : []
        banks = banked
        state = State.replay(config: config, playerCount: game.playerIDs.count, darts: loaded, banks: banked)
    }

    /// Makes, saves and loads a new game.
    static func start(config: State.Config, playerIDs: [UUID], context: ModelContext) throws -> GameSession<State> {
        let game = try Game(mode: State.modeID, config: config, playerIDs: playerIDs)
        context.insert(game)
        try context.save()
        return try GameSession(game: game, context: context)
    }

    var canUndo: Bool { !darts.isEmpty }

    /// The dart log as the input of the statistics, for the new records on the result screen.
    func statsInput() -> StatsGameInput {
        StatsGameInput(id: game.id, modeID: State.modeID, configData: game.configData, playerIDs: game.playerIDs,
                       date: game.completedAt ?? game.updatedAt, darts: segments, storedSuggestions: suggestions, banks: banks)
    }

    /// The number of darts in the log.
    var dartCount: Int { darts.count }

    /// The names of the winners, joined for display. Empty for a game without a winner (a lost Heist).
    var winnerNames: String {
        state.winnerIndices.map { players[$0].name }.formatted(.list(type: .and))
    }

    /// Applies a dart, adds it to the log and saves.
    func throwDart(_ segment: Segment) {
        placementsBeforeLastDart = state.placements.count
        var next = state
        guard let outcome = next.play(segment) else { return }
        let position = outcome.position
        let now = Date.now
        let dart = DartThrow(playerID: players[position.playerIndex].id, sequence: darts.count,
                             setIndex: position.setIndex, legIndex: position.legIndex,
                             visitIndex: position.visitIndex, dartInVisit: position.dartInVisit,
                             segmentCode: segment.code, timestamp: now,
                             suggestedTargetCode: suggestedNextTarget?.code)
        context.insert(dart)
        dart.game = game
        darts.append(dart)
        segments.append(segment)
        suggestions.append(suggestedNextTarget)
        game.updatedAt = now
        completeIfFinished(next, at: now)
        state = next
        feedback = GameFeedback(id: feedback.id + 1, kind: Self.feedbackKind(for: outcome.event),
                                playerIndex: position.playerIndex)
        save()
    }

    /// Marks the game as completed when `next` decided 1st place or ended the game.
    private func completeIfFinished(_ next: State, at now: Date) {
        guard next.isFinished, game.status != .completed else { return }
        game.status = .completed
        game.completedAt = now
        game.winnerIDs = next.winnerIndices.map { players[$0].id }
        TournamentService.refreshTournament(of: game, context: context)
    }

    /// Banks the pot (Double or Nothing): the last dart gets the bank, and the visit ends. Saves.
    func bank() {
        var next = state
        guard let last = darts.last, let event = next.bank() else { return }
        let now = Date.now
        last.bankedAfter = true
        banks.insert(darts.count - 1)
        game.updatedAt = now
        completeIfFinished(next, at: now)
        let player = state.currentPlayerIndex
        state = next
        feedback = GameFeedback(id: feedback.id + 1, kind: Self.feedbackKind(for: event), playerIndex: player)
        save()
    }

    /// Undoes the last step and saves: a bank after the last dart, else the last dart (with a replay).
    /// Reopens a completed game.
    func undo() {
        guard let last = darts.last, banks.contains(darts.count - 1) else { return removeLast(1) }
        let player = players.firstIndex { $0.id == last.playerID } ?? 0
        last.bankedAfter = false
        banks.remove(darts.count - 1)
        reload(feedback: GameFeedback(id: feedback.id + 1, kind: .undo, playerIndex: player, undoneBank: true))
    }

    /// The number of darts in the visit of the last dart (1 to 3), or 0 without darts.
    var lastVisitDartCount: Int {
        guard let last = darts.last else { return 0 }
        return darts.suffix(3).reversed().prefix { dart in
            dart.playerID == last.playerID && dart.setIndex == last.setIndex && dart.legIndex == last.legIndex
                && dart.visitIndex == last.visitIndex
        }.count
    }

    /// Deletes the darts of the last visit (G6): the same undo as for one dart, for each dart of the visit.
    func undoVisit() { removeLast(lastVisitDartCount) }

    /// Deletes the last `count` darts of the log, replays one time and saves. Reopens a completed game.
    private func removeLast(_ count: Int) {
        guard count > 0, count <= darts.count, let last = darts.last else { return }
        let removedPlayer = players.firstIndex { $0.id == last.playerID } ?? 0
        let removed = Array(segments.suffix(count))
        for dart in darts.suffix(count) { context.delete(dart) }
        darts.removeLast(count)
        segments.removeLast(count)
        suggestions.removeLast(count)
        banks = banks.filter { $0 < darts.count }
        reload(feedback: GameFeedback(id: feedback.id + 1, kind: .undo, playerIndex: removedPlayer, undone: removed))
    }

    /// Replays the log after an undo, reopens a game that is no longer finished, and saves.
    private func reload(feedback undoFeedback: GameFeedback) {
        game.updatedAt = .now
        state = State.replay(config: config, playerCount: players.count, darts: segments, banks: banks)
        continuedAtDartCount = nil
        placementsBeforeLastDart = nil
        if !state.isFinished, game.status == .completed {
            // Undo of the dart that decided 1st place: the game is in progress again.
            game.status = .inProgress
            game.completedAt = nil
            game.winnerIDs = []
            TournamentService.refreshTournament(of: game, context: context)
        }
        feedback = undoFeedback
        save()
    }

    /// True when the result screen shows: the game is over, or the last dart decided a place
    /// and the user did not choose to play on.
    var showsResult: Bool {
        state.isOver || (state.lastDartDecidedPlace && continuedAtDartCount != state.dartCount)
    }

    /// Shows the board again so that the remaining players play for the next place.
    func continuePlaying() {
        guard state.nextPlace != nil else { return }
        continuedAtDartCount = state.dartCount
    }

    /// The places that the last dart decided, for example "Erik takes 2nd place." `nil` if none.
    var lastPlacementText: String? {
        guard state.lastDartDecidedPlace, let groups = placementsBeforeLastDart.map({ Array(state.placements.dropFirst($0)) }),
              let group = groups.first else { return nil }
        let place = state.placements.prefix(state.placements.count - groups.count).reduce(1) { $0 + $1.count }
        return "\(group.map { players[$0].name }.formatted(.list(type: .and))) "
            + (group.count > 1 ? "share \(ordinal(place)) place." : "takes \(ordinal(place)) place.")
    }

    /// The number of place groups before the last dart.
    private var placementsBeforeLastDart: Int?

    /// The players of each place, in sequence.
    var placedPlayers: [[PlayerSnapshot]] {
        state.placements.map { group in group.map { players[$0] } }
    }

    /// True if all players of the game exist and none is archived, so that a rematch can start.
    /// A tournament match has no rematch: the next match comes from the bracket.
    var canRematch: Bool { game.tournamentID == nil && ActiveGame.playersAreActive(game.playerIDs, context: context) }

    /// Deletes the game and its darts. Returns false, and keeps the game, if the save fails.
    func discard() -> Bool {
        context.delete(game)
        do {
            try context.save()
            return true
        } catch {
            context.rollback()
            errorMessage = "The game was not discarded: \(error.localizedDescription)"
            return false
        }
    }

    private func save() {
        do {
            try context.save()
        } catch {
            errorMessage = "The last change was not saved: \(error.localizedDescription)"
        }
    }

    private static func feedbackKind(for event: GameEvent) -> GameFeedback.Kind {
        switch event {
        case .scored: .dart
        case .bust: .bust
        case .legWon: .legWon
        case .setWon: .setWon
        case .playerFinished: .playerFinished
        case .lifeLost: .lifeLost
        case .knockedOut: .knockedOut
        case .attemptFailed: .attemptFailed
        case .pointScored: .pointScored
        case .claimed: .claimed
        case .gameWon: .matchWon
        case .placed: .placed
        }
    }
}

typealias X01GameViewModel = GameSession<X01State>

/// A loaded game of any mode, for presentation.
enum ActiveGame: Identifiable {
    case x01(GameSession<X01State>)
    case cricket(GameSession<CricketState>)
    case shanghai(GameSession<ShanghaiState>)
    case klockan(GameSession<KlockanState>)
    case treben(GameSession<TrebenState>)
    case colours(GameSession<ColoursState>)
    case showdown(GameSession<ShowdownState>)
    case checkoutClash(GameSession<CheckoutClashState>)
    case cartographer(GameSession<CartographerState>)
    case heist(GameSession<HeistState>)
    case doubleOrNothing(GameSession<DoubleOrNothingState>)
    case drill(GameSession<DrillState>)
    case checkoutTrainer(GameSession<CheckoutTrainerState>)
    case scoringDrill(GameSession<ScoringDrillState>)

    var id: UUID {
        switch self {
        case .x01(let session): session.id
        case .cricket(let session): session.id
        case .shanghai(let session): session.id
        case .klockan(let session): session.id
        case .treben(let session): session.id
        case .colours(let session): session.id
        case .showdown(let session): session.id
        case .checkoutClash(let session): session.id
        case .cartographer(let session): session.id
        case .heist(let session): session.id
        case .doubleOrNothing(let session): session.id
        case .drill(let session): session.id
        case .checkoutTrainer(let session): session.id
        case .scoringDrill(let session): session.id
        }
    }

    /// Makes, saves and loads a new game with the mode, the configuration and the players of `game`.
    /// The throw order rotates by one, so that the next player starts.
    static func rematch(of game: Game, context: ModelContext) throws -> ActiveGame {
        let ids = game.playerIDs
        guard playersAreActive(ids, context: context) else { throw GameDataError.playersNotActive }
        let rotated = Array(ids.dropFirst()) + Array(ids.prefix(1))
        var configData = try againConfig(of: game).map { try JSONEncoder().encode($0) } ?? game.configData
        // The handicap start scores follow their players into the new throw order.
        if game.mode == .x01, var config = try? game.decodedConfig() as X01Config, let scores = config.startScores,
           !scores.isEmpty {
            config.startScores = Array(scores.dropFirst()) + Array(scores.prefix(1))
            configData = try JSONEncoder().encode(config)
        }
        // A Colours rematch draws new colours.
        if game.mode == .colours, let config = try? game.decodedConfig() as ColoursConfig {
            configData = try JSONEncoder().encode(ColoursConfig.random(rounds: config.rounds))
        }
        // A Showdown rematch draws new twists.
        if game.mode == .showdown {
            configData = try JSONEncoder().encode(ShowdownConfig.random())
        }
        // A Heist rematch draws new locks.
        if game.mode == .heist, let config = try? game.decodedConfig() as HeistConfig {
            configData = try JSONEncoder().encode(HeistConfig.random(locks: config.locks, alarm: config.alarm))
        }
        // A Checkout Clash rematch draws new targets of the same level.
        if game.mode == .checkoutClash, let config = try? game.decodedConfig() as CheckoutClashConfig {
            configData = try JSONEncoder().encode(CheckoutClashConfig.random(rounds: config.rounds, level: config.level))
        }
        let new = Game(modeRaw: game.modeRaw, configData: configData, playerIDs: rotated,
                       statusRaw: GameStatus.inProgress.rawValue)
        context.insert(new)
        do {
            try context.save()
        } catch {
            context.delete(new)
            throw error
        }
        return try ActiveGame(game: new, context: context)
    }

    /// The new drill configuration of a rematch, or `nil` to use the same configuration.
    /// A daily challenge again is the challenge of today, so that the result counts for today.
    /// A three-dart challenge again has a new random order of the targets.
    static func againConfig(of game: Game, now: Date = .now) -> DrillConfig? {
        guard game.mode == .drill, let config = try? game.decodedConfig() as DrillConfig else { return nil }
        switch config.kind {
        case .daily: return DailyChallenge.config(forDay: DailyChallenge.dayKey(for: now))
        case .threeDart: return config.difficulty.map { ThreeDartChallenge.config($0, seed: .random(in: .min ... .max)) }
        case .targetPractice: return nil
        }
    }

    /// True if each player exists and is not archived.
    static func playersAreActive(_ ids: [UUID], context: ModelContext) -> Bool {
        let found = (try? context.fetch(FetchDescriptor<Player>(predicate: #Predicate { ids.contains($0.id) }))) ?? []
        return found.count == Set(ids).count && !found.contains(where: \.isArchived)
    }

    /// Loads a stored game with the engine of its mode.
    init(game: Game, context: ModelContext) throws {
        switch game.mode {
        case .x01: self = .x01(try GameSession(game: game, context: context))
        case .cricket: self = .cricket(try GameSession(game: game, context: context))
        case .shanghai: self = .shanghai(try GameSession(game: game, context: context))
        case .klockan: self = .klockan(try GameSession(game: game, context: context))
        case .treben: self = .treben(try GameSession(game: game, context: context))
        case .colours: self = .colours(try GameSession(game: game, context: context))
        case .showdown: self = .showdown(try GameSession(game: game, context: context))
        case .checkoutClash: self = .checkoutClash(try GameSession(game: game, context: context))
        case .cartographer: self = .cartographer(try GameSession(game: game, context: context))
        case .heist: self = .heist(try GameSession(game: game, context: context))
        case .doubleOrNothing: self = .doubleOrNothing(try GameSession(game: game, context: context))
        case .drill: self = .drill(try GameSession(game: game, context: context))
        case .checkoutTrainer: self = .checkoutTrainer(try GameSession(game: game, context: context))
        case .scoringDrill: self = .scoringDrill(try GameSession(game: game, context: context))
        case nil: throw GameDataError.unknownMode(game.modeRaw)
        }
    }
}

/// An action in the environment, like `DismissAction`. Two actions are always equal, so that a new
/// closure does not update the views that read it. The closures only call stable state setters.
struct EnvironmentAction<Input>: Equatable {
    let run: (Input) -> Void

    init(_ run: @escaping (Input) -> Void) { self.run = run }

    func callAsFunction(_ input: Input) { run(input) }

    static func == (lhs: Self, rhs: Self) -> Bool { true }
}

extension EnvironmentValues {
    /// Starts a rematch of a game. The view that presents the game sets it.
    @Entry var startRematch: EnvironmentAction<Game>?
    /// Starts a rematch of the game on screen. The game screen sets it for the result screen.
    @Entry var rematchCurrentGame: EnvironmentAction<Void>?
}
