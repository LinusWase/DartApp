/// The state of one player in an X01 game.
public struct X01PlayerState: Hashable, Sendable {
    /// The score that the player must still reach in the current leg.
    public internal(set) var remaining: Int
    /// True when the player satisfied the in rule in the current leg.
    public internal(set) var hasOpened: Bool
    /// Legs won in the current set. In a match without sets, legs won in the match.
    public internal(set) var legsWon = 0
    /// Sets won in the match. Always 0 in a match without sets.
    public internal(set) var setsWon = 0
    /// All legs won in the match.
    public internal(set) var totalLegsWon = 0
    /// Darts thrown in the current leg, busted darts included.
    public internal(set) var dartsThisLeg = 0
    /// Points scored in the match. Busted visits and darts before the opening score 0.
    public internal(set) var matchPoints = 0
    /// Darts thrown in the match, busted darts and darts before the opening included.
    public internal(set) var matchDarts = 0
    /// The last completed visit of the player in the current leg, or `nil` before the first visit
    /// of the leg ends. A new leg clears it. `X01State.legResults` keeps the finished legs.
    public internal(set) var lastVisit: Visit?

    /// 3-dart average of the match = points scored ÷ darts thrown × 3. `nil` before the first dart.
    public var threeDartAverage: Double? {
        matchDarts == 0 ? nil : Double(matchPoints) / Double(matchDarts) * 3
    }
}

/// The result of one leg.
public struct X01LegResult: Hashable, Sendable {
    public var setIndex: Int
    public var legIndex: Int
    /// The player who threw first in the leg.
    public var starterIndex: Int
    public var winnerIndex: Int
    /// The darts that the winner used in the leg.
    public var winnerDarts: Int
    /// The points of the winning visit.
    public var checkout: Int
}

/// What happened when the engine applied one dart.
public enum X01DartEvent: Hashable, Sendable {
    /// The dart counted (a miss scores 0 and also gives this event).
    case scored
    /// The player did not open yet, and the dart did not open. The dart scores 0.
    case notOpened
    /// The dart busted the visit.
    case bust
    /// The dart won a leg, and the match continues.
    case legWon
    /// The dart won a set, and the match continues.
    case setWon
    /// The dart won the match (1st place).
    case matchWon
    /// The dart won a later place while the others play on (2nd, 3rd, ...).
    case placed
}

/// The result of applying one dart.
public struct X01DartOutcome: Hashable, Sendable {
    /// The position of the applied dart.
    public var position: DartPosition
    /// The points that the dart scored. 0 for a bust and for a dart before the opening.
    public var points: Int
    public var event: X01DartEvent
}

/// The complete state of an X01 game. The state comes only from the dart log:
/// apply the darts one by one in throw order, from `init(config:playerCount:)`.
///
/// Rules:
/// - Before a player opens (Double In, Master In), darts score 0 but count.
/// - Bust: the score goes below 0, the score is exactly 0 and the dart does not satisfy the out rule,
///   or 1 is left with Double Out or Master Out. The visit ends, scores 0, and the score and the
///   opened status go back to the values at the start of the visit.
/// - A visit ends after 3 darts, a bust or a finish.
/// - Leg starter: set `s` starts with player `s mod n`. Leg `l` of a set starts with player
///   `(s + l) mod n`. Without sets, leg `l` starts with player `l mod n`.
/// - Play on for places: when a player wins the match, the others can continue. The current leg
///   continues without the winner, and later legs and sets go on among the remaining players.
///   Each new leg starts with the next remaining player after the previous leg starter
///   (each new set: after the previous set starter). When one player is left,
///   that player takes the last place and the game is over.
public struct X01State: Hashable, Sendable {
    public let config: X01Config
    public private(set) var players: [X01PlayerState]
    /// The player who throws the next dart.
    public private(set) var currentPlayerIndex: Int
    /// The darts of the visit in progress. Empty at the start of a visit.
    public private(set) var currentVisit = Visit()
    /// The current set, starting at 0.
    public private(set) var setIndex = 0
    /// The current leg in the set, starting at 0.
    public private(set) var legIndex = 0
    /// The current round in the leg, starting at 0.
    public private(set) var visitIndex = 0
    /// The player who threw first in the current leg.
    public private(set) var legStarterIndex = 0
    /// The player who threw first in the first leg of the current set.
    private var setStarterIndex = 0
    /// The results of all completed legs, in sequence.
    public private(set) var legResults: [X01LegResult] = []
    /// The places in sequence: 1st, 2nd, ... Each entry holds the players of that place.
    public private(set) var placements: [[Int]] = []
    /// True when no more darts can be thrown.
    public private(set) var isOver = false
    /// The dart count when the last place was decided.
    public private(set) var dartCountAtLastPlacement: Int?
    /// The number of darts that the state applied.
    public private(set) var dartCount = 0

    /// The player who won the match (1st place), or `nil` while the match continues.
    public var winnerIndex: Int? { placements.first?.first }

    private var visitStartRemaining: Int
    private var visitStartOpened: Bool

    /// The supported number of players.
    public static let playerCountRange = 1...8

    public init(config: X01Config, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "X01 needs 1 to 8 players")
        precondition(config.isValid(playerCount: playerCount), "Invalid X01 configuration")
        self.config = config
        let opened = config.inRule == .straight
        players = (0..<playerCount).map { X01PlayerState(remaining: config.startScore(forPlayer: $0), hasOpened: opened) }
        currentPlayerIndex = 0
        visitStartRemaining = config.startScore(forPlayer: 0)
        visitStartOpened = opened
    }

    /// True when a player won the match. The others can still play on for places (see `isOver`).
    public var isFinished: Bool { winnerIndex != nil }

    /// True if the player has a place and throws no more darts.
    public func isPlaced(_ index: Int) -> Bool { placements.contains { $0.contains(index) } }

    /// The position of the next dart, or `nil` when the game is over.
    public var nextPosition: DartPosition? {
        guard !isOver else { return nil }
        return DartPosition(playerIndex: currentPlayerIndex, setIndex: setIndex, legIndex: legIndex,
                            visitIndex: visitIndex, dartInVisit: currentVisit.count)
    }

    /// Returns a copy of the state with `segment` applied.
    public func applying(_ segment: Segment) -> X01State {
        var copy = self
        copy.apply(segment)
        return copy
    }

    /// Applies the next dart of the log. Returns `nil` and changes nothing when the match ended
    /// or when the segment is not valid.
    @discardableResult
    public mutating func apply(_ segment: Segment) -> X01DartOutcome? {
        guard let position = nextPosition, segment.isValid else { return nil }
        let p = currentPlayerIndex
        dartCount += 1
        currentVisit.append(segment)
        players[p].dartsThisLeg += 1
        players[p].matchDarts += 1

        if !players[p].hasOpened {
            guard config.inRule.opens(with: segment) else {
                if currentVisit.isComplete { endVisit() }
                return X01DartOutcome(position: position, points: 0, event: .notOpened)
            }
            players[p].hasOpened = true
        }

        let value = segment.score
        let newRemaining = players[p].remaining - value
        let isBust = newRemaining < 0
            || (newRemaining == 0 && !config.outRule.finishes(with: segment))
            || (newRemaining > 0 && newRemaining < config.outRule.lowestOpenScore)
        if isBust {
            players[p].remaining = visitStartRemaining
            players[p].hasOpened = visitStartOpened
            players[p].matchPoints -= currentVisit.points
            currentVisit.points = 0
            currentVisit.isBust = true
            endVisit()
            return X01DartOutcome(position: position, points: 0, event: .bust)
        }

        players[p].remaining = newRemaining
        players[p].matchPoints += value
        currentVisit.points += value
        if newRemaining == 0 {
            return X01DartOutcome(position: position, points: value, event: winLeg(by: p))
        }
        if currentVisit.isComplete { endVisit() }
        return X01DartOutcome(position: position, points: value, event: .scored)
    }

    /// The suggested checkout route for a player, or `nil` if the player cannot finish in the
    /// darts left of the visit. The current player has the darts left of the current visit,
    /// other players have 3. Before the player opened, only a route whose first dart opens.
    ///
    /// The route stays stable in a visit: while the darts of the current visit follow the route
    /// suggested at the start of the visit, the rest of that route is returned (101: `T20 1 D20`,
    /// after T20 still `1 D20`). After another dart, a new route is calculated.
    ///
    /// `planner` gives personal routes for the player (`CheckoutPlanner`). `nil` gives the standard routes.
    /// The planner must have the out rule of the game.
    public func checkoutRoute(forPlayer index: Int, planner: CheckoutPlanner? = nil) -> [Segment]? {
        guard !isOver, !isPlaced(index) else { return nil }
        let planner = planner.flatMap { $0.outRule == config.outRule ? $0 : nil }
        guard index == currentPlayerIndex else {
            return route(remaining: players[index].remaining, dartsLeft: 3, opened: players[index].hasOpened,
                         planner: planner)
        }
        let thrown = currentVisit.count
        if thrown > 0,
           let plan = route(remaining: visitStartRemaining, dartsLeft: 3, opened: visitStartOpened, planner: planner),
           plan.count > thrown, Array(plan.prefix(thrown)) == currentVisit.segments {
            return Array(plan.dropFirst(thrown))
        }
        return route(remaining: players[index].remaining, dartsLeft: 3 - thrown, opened: players[index].hasOpened,
                     planner: planner)
    }

    /// The personal route if it opens (when the player did not open yet), else the standard route if it opens.
    private func route(remaining: Int, dartsLeft: Int, opened: Bool, planner: CheckoutPlanner?) -> [Segment]? {
        let candidates = [
            planner?.route(remaining: remaining, dartsLeft: dartsLeft),
            CheckoutCalculator.route(remaining: remaining, dartsLeft: dartsLeft, outRule: config.outRule),
        ]
        return candidates.lazy.compactMap { $0 }.first { route in
            opened || route.first.map(config.inRule.opens(with:)) ?? false
        }
    }

    // MARK: - Transitions

    private mutating func endVisit() {
        players[currentPlayerIndex].lastVisit = currentVisit
        currentVisit = Visit()
        moveToNextPlayer(after: currentPlayerIndex)
    }

    /// The players without a place, in throw order.
    private var activeIndices: [Int] { players.indices.filter { !isPlaced($0) } }

    /// Gives the turn to the next player without a place. A new round starts when the turn passes the leg starter.
    private mutating func moveToNextPlayer(after current: Int) {
        let n = players.count
        var next = (current + 1) % n
        while isPlaced(next) { next = (next + 1) % n }
        func offset(_ i: Int) -> Int { (i - legStarterIndex + n) % n }
        if offset(next) <= offset(current) { visitIndex += 1 }
        beginVisit(of: next)
    }

    private mutating func beginVisit(of player: Int) {
        currentPlayerIndex = player
        visitStartRemaining = players[player].remaining
        visitStartOpened = players[player].hasOpened
    }

    private mutating func winLeg(by p: Int) -> X01DartEvent {
        legResults.append(X01LegResult(setIndex: setIndex, legIndex: legIndex, starterIndex: legStarterIndex,
                                       winnerIndex: p, winnerDarts: players[p].dartsThisLeg,
                                       checkout: currentVisit.points))
        players[p].lastVisit = currentVisit
        currentVisit = Visit()
        players[p].legsWon += 1
        players[p].totalLegsWon += 1
        guard players[p].legsWon >= config.format.legs.winsNeeded else {
            legIndex += 1
            startLeg(newSet: false)
            return .legWon
        }
        guard let sets = config.format.sets else { return place(p) }
        players[p].setsWon += 1
        if players[p].setsWon >= sets.winsNeeded { return place(p) }
        for i in players.indices { players[i].legsWon = 0 }
        setIndex += 1
        legIndex = 0
        startLeg(newSet: true)
        return .setWon
    }

    /// Gives the player the next place. The current leg continues among the remaining players.
    private mutating func place(_ p: Int) -> X01DartEvent {
        let isFirst = placements.isEmpty
        placements.append([p])
        dartCountAtLastPlacement = dartCount
        let remaining = activeIndices
        if remaining.count <= 1 {
            if let last = remaining.first { placements.append([last]) }
            isOver = true
        } else {
            moveToNextPlayer(after: p)
        }
        return isFirst ? .matchWon : .placed
    }

    private mutating func startLeg(newSet: Bool) {
        let opened = config.inRule == .straight
        for i in players.indices {
            players[i].remaining = config.startScore(forPlayer: i)
            players[i].hasOpened = opened
            players[i].dartsThisLeg = 0
            players[i].lastVisit = nil
        }
        visitIndex = 0
        if placements.isEmpty {
            // All players active: set s starts with player s mod n, leg l of the set with (s + l) mod n.
            legStarterIndex = (setIndex + legIndex) % players.count
            if newSet { setStarterIndex = legStarterIndex }
        } else if newSet {
            // Play on: the next remaining player after the previous set starter starts the set.
            setStarterIndex = nextActive(after: setStarterIndex)
            legStarterIndex = setStarterIndex
        } else {
            // Play on: the next remaining player after the previous leg starter starts the leg.
            legStarterIndex = nextActive(after: legStarterIndex)
        }
        beginVisit(of: legStarterIndex)
    }

    private func nextActive(after index: Int) -> Int {
        var next = (index + 1) % players.count
        while isPlaced(next) { next = (next + 1) % players.count }
        return next
    }
}

/// The X01 rules engine.
public enum X01Engine {
    /// Calculates the game state from the dart log. Darts after the end of the match have no effect.
    public static func replay(config: X01Config, playerCount: Int, darts: some Sequence<Segment>) -> X01State {
        var state = X01State(config: config, playerCount: playerCount)
        for segment in darts { state.apply(segment) }
        return state
    }
}
