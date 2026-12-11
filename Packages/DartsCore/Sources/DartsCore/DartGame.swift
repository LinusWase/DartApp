/// What happened when a game applied one dart. The app uses it for haptics and announcements.
public enum GameEvent: Hashable, Sendable {
    /// The dart counted. A miss also gives this event.
    case scored
    /// The dart busted the visit (X01).
    case bust
    /// The dart won a leg, and the match continues (X01).
    case legWon
    /// The dart won a set, and the match continues (X01).
    case setWon
    /// The player finished, and the round continues for the others (Klockan).
    case playerFinished
    /// The visit did not beat the score, and the player lost a life (Treben).
    case lifeLost
    /// The player lost the last life and is out of the game (Treben).
    case knockedOut
    /// The attempt at a number ended without a finish: the dart limit is used (checkout trainer).
    case attemptFailed
    /// The visit beat the score and won a point (King of the Hill).
    case pointScored
    /// The dart claimed or opened something for the player or the team: a wedge (Dart Cartographer), a lock
    /// (The Heist), or a banked pot (Double or Nothing).
    case claimed
    /// The dart decided 1st place. `winnerIndices` of the state has the winners.
    /// With 3 or more players, the others can play on for the next places.
    case gameWon
    /// The dart decided a later place (2nd, 3rd, ...) while the others play on.
    case placed
}

/// The result of applying one dart to a game.
public struct GameDartOutcome: Hashable, Sendable {
    public var position: DartPosition
    /// The points of the dart under the rules of the mode (0 if it did not score).
    public var points: Int
    public var event: GameEvent

    public init(position: DartPosition, points: Int, event: GameEvent) {
        self.position = position
        self.points = points
        self.event = event
    }
}

/// The configuration of a game mode.
public protocol GameConfig: Hashable, Sendable, Codable {
    /// False for a configuration that the engine cannot play.
    var isValid: Bool { get }
    /// False for a configuration that the engine cannot play with `playerCount` players
    /// (for example X01 start scores for another number of players).
    func isValid(playerCount: Int) -> Bool
}

extension GameConfig {
    public func isValid(playerCount: Int) -> Bool { isValid }
}

/// The state of a game of one mode. The state comes only from the dart log:
/// start with `init(config:playerCount:)` and apply the darts in throw order.
public protocol DartGame: Hashable, Sendable {
    associatedtype Config: GameConfig

    /// The stored mode ID: `x01`, `cricket`, `shanghai`, `klockan`, `treben`, `colours`, `showdown`, `checkoutClash`, `cartographer`, `heist`, `doubleOrNothing`, `drill`, `checkoutTrainer` or
    /// `scoringDrill`. Never change it.
    static var modeID: String { get }
    /// The supported number of players.
    static var playerCountRange: ClosedRange<Int> { get }

    /// Makes the state before the first dart. The config must be valid.
    init(config: Config, playerCount: Int)

    var config: Config { get }
    var playerCount: Int { get }
    /// The player who throws the next dart.
    var currentPlayerIndex: Int { get }
    /// The darts of the visit in progress.
    var currentVisit: Visit { get }
    /// The number of darts that the state applied.
    var dartCount: Int { get }
    /// The position of the next dart, or `nil` when the game is over.
    var nextPosition: DartPosition? { get }
    /// The places in sequence: 1st, 2nd, ... Each entry holds the players of that place
    /// (more than one for a shared place). Empty until 1st place is decided.
    var placements: [[Int]] { get }
    /// True when no more darts can be thrown: all places are decided, or the game reached its end.
    var isOver: Bool { get }
    /// The dart count when the last place was decided, or `nil`.
    var dartCountAtLastPlacement: Int? { get }

    /// Applies the next dart. Returns `nil` and changes nothing when the game ended or the segment is not valid.
    mutating func play(_ segment: Segment) -> GameDartOutcome?

    /// True when the current player can bank now (Double or Nothing). False in the other modes.
    var canBank: Bool { get }

    /// Banks the pot and ends the visit (Double or Nothing). The bank is not a dart: the dart log stores it with the
    /// dart before it. Returns the event, or `nil` and changes nothing when `canBank` is false.
    mutating func bank() -> GameEvent?
}

extension DartGame {
    public var canBank: Bool { false }

    public mutating func bank() -> GameEvent? { nil }

    /// The players in 1st place. Empty until 1st place is decided.
    public var winnerIndices: [Int] { placements.first ?? [] }

    /// True when 1st place is decided, or the game ended without a winner (a lost game of The Heist).
    /// The game counts as completed from this dart.
    public var isFinished: Bool { !placements.isEmpty || isOver }

    /// True if the player has a place and throws no more darts.
    public func hasPlace(_ index: Int) -> Bool { placements.contains { $0.contains(index) } }

    /// The place of the player (1 for 1st), or `nil`.
    public func place(of index: Int) -> Int? {
        var place = 1
        for group in placements {
            if group.contains(index) { return place }
            place += group.count
        }
        return nil
    }

    /// The place that the remaining players play for next (2 for "2nd"), or `nil` when the game is over.
    public var nextPlace: Int? {
        guard isFinished, !isOver else { return nil }
        return placements.reduce(1) { $0 + $1.count }
    }

    /// True when the last applied dart decided a place.
    public var lastDartDecidedPlace: Bool { dartCountAtLastPlacement == dartCount }

    /// Returns a copy of the state with `segment` applied.
    public func playing(_ segment: Segment) -> Self {
        var copy = self
        _ = copy.play(segment)
        return copy
    }

    /// Calculates the state from the dart log. Darts after the end of the game have no effect.
    public static func replay(config: Config, playerCount: Int, darts: some Sequence<Segment>) -> Self {
        var state = Self(config: config, playerCount: playerCount)
        for segment in darts { _ = state.play(segment) }
        return state
    }

    /// Calculates the state from the dart log with the banks (Double or Nothing): `banks` has the index of each
    /// dart that the player banked after.
    public static func replay(config: Config, playerCount: Int, darts: some Sequence<Segment>, banks: Set<Int>) -> Self {
        guard !banks.isEmpty else { return replay(config: config, playerCount: playerCount, darts: darts) }
        var state = Self(config: config, playerCount: playerCount)
        for (index, segment) in darts.enumerated() {
            _ = state.play(segment)
            if banks.contains(index) { _ = state.bank() }
        }
        return state
    }

    /// All visits of a game in throw order. The points are the sum of the dart points of the mode.
    public static func visitLog(config: Config, playerCount: Int, darts: some Sequence<Segment>) -> [GameVisitRecord] {
        var state = Self(config: config, playerCount: playerCount)
        var records: [GameVisitRecord] = []
        for segment in darts {
            guard let outcome = state.play(segment) else { break }
            let p = outcome.position
            if p.dartInVisit == 0 || records.isEmpty {
                records.append(GameVisitRecord(playerIndex: p.playerIndex, setIndex: p.setIndex, legIndex: p.legIndex,
                                               visitIndex: p.visitIndex, segments: [], points: 0))
            }
            records[records.count - 1].segments.append(segment)
            records[records.count - 1].points += outcome.points
        }
        return records
    }
}

/// One visit of a game, for the history.
public struct GameVisitRecord: Hashable, Sendable {
    public var playerIndex: Int
    public var setIndex: Int
    public var legIndex: Int
    /// The round, starting at 0.
    public var visitIndex: Int
    public var segments: [Segment]
    public var points: Int
}

/// All game modes, for code that works with the stored mode ID.
public enum GameModes {
    public static let all: [any DartGame.Type] = [X01State.self, CricketState.self, ShanghaiState.self, KlockanState.self,
                                                  TrebenState.self, ColoursState.self, ShowdownState.self, CheckoutClashState.self, CartographerState.self, HeistState.self, DoubleOrNothingState.self, DrillState.self, CheckoutTrainerState.self,
                                                  ScoringDrillState.self]

    public static func type(for modeID: String) -> (any DartGame.Type)? {
        all.first { $0.modeID == modeID }
    }
}

// MARK: - X01

extension X01Config: GameConfig {}

extension X01State: DartGame {
    public static let modeID = "x01"

    public var playerCount: Int { players.count }

    @discardableResult
    public mutating func play(_ segment: Segment) -> GameDartOutcome? {
        guard let outcome = apply(segment) else { return nil }
        let event: GameEvent = switch outcome.event {
        case .scored, .notOpened: .scored
        case .bust: .bust
        case .legWon: .legWon
        case .setWon: .setWon
        case .matchWon: .gameWon
        case .placed: .placed
        }
        return GameDartOutcome(position: outcome.position, points: outcome.points, event: event)
    }
}
