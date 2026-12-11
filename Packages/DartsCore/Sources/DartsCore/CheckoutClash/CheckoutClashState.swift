/// The level of the Checkout Clash targets. The raw value is stored in the configuration: never change it.
public enum CheckoutClashLevel: String, CaseIterable, Hashable, Sendable, Codable {
    case easy
    case normal
    case hard

    /// The range of the targets. The draw uses only the numbers that 3 darts can finish (Double Out).
    public var range: ClosedRange<Int> {
        switch self {
        case .easy: 2...60
        case .normal: 61...100
        case .hard: 101...170
        }
    }

    /// The targets of the level in ascending order: the numbers of `range` that 3 darts can finish with Double Out
    /// (no bogey numbers). The draw uses the index in this list: never change it.
    public var targets: [Int] {
        range.filter { CheckoutCalculator.route(remaining: $0, dartsLeft: 3, outRule: .double) != nil }
    }
}

/// The configuration of a Checkout Clash game.
public struct CheckoutClashConfig: GameConfig {
    /// The permitted numbers of rounds.
    public static let roundRange = 1...20
    /// The permitted seeds of the target draw (a JSON number keeps them exact).
    public static let seedRange = 0...Int(UInt32.max)

    public var rounds: Int
    public var level: CheckoutClashLevel
    /// The seed of the target draw. The app makes a random seed when the game starts.
    public var seed: Int

    public init(rounds: Int = 5, level: CheckoutClashLevel = .normal, seed: Int = 0) {
        self.rounds = rounds
        self.level = level
        self.seed = seed
    }

    /// A configuration with a random seed.
    public static func random(rounds: Int, level: CheckoutClashLevel) -> CheckoutClashConfig {
        CheckoutClashConfig(rounds: rounds, level: level, seed: Int.random(in: seedRange))
    }

    public var isValid: Bool { Self.roundRange.contains(rounds) && Self.seedRange.contains(seed) }

    /// The target of each round. The same seed always gives the same targets, so that a replay gives the same game.
    /// Round `r` uses value `r + 1` of `SeededRandom(seed:)`, modulo the number of targets of the level, as an index
    /// into `level.targets`. Never change this.
    public var targets: [Int] {
        let pool = level.targets
        var random = SeededRandom(seed: UInt64(seed))
        return (0..<rounds).map { _ in pool[Int(random.next() % UInt64(pool.count))] }
    }

    private enum CodingKeys: String, CodingKey { case rounds, level, seed }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rounds = try container.decode(Int.self, forKey: .rounds)
        level = try container.decode(CheckoutClashLevel.self, forKey: .level)
        seed = try container.decode(Int.self, forKey: .seed)
        guard isValid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "Invalid Checkout Clash configuration"))
        }
    }
}

/// The result of one player in one round of Checkout Clash.
public struct CheckoutClashResult: Hashable, Sendable {
    /// The score left after the visit. The target after a bust or a visit that scored nothing.
    public var left: Int
    /// True if the visit finished the target exactly with a double (or the bull).
    public var isCheckout: Bool { left == 0 }
    /// The points of the round: 1 for the lowest score left (if lower than the target), 1 more for a checkout.
    /// 0 until the round ends.
    public var points = 0
}

/// The state of one player in Checkout Clash.
public struct CheckoutClashPlayerState: Hashable, Sendable {
    /// The result of each round, `nil` before the player threw the visit of the round.
    public internal(set) var results: [CheckoutClashResult?]
    public internal(set) var total = 0
    public internal(set) var darts = 0
    public internal(set) var lastVisit: Visit?
}

/// The state of a Checkout Clash game.
///
/// Rules:
/// - Each round has one target from the draw. All players throw one visit at the same target.
/// - X01 Double Out rules: a visit finishes on 0 with a double or the bull. A dart that leaves less than 0, 1, or 0
///   without a double busts: the visit ends and the score goes back to the target.
/// - At the end of the round, the players with the lowest score left get 1 point, if that score is lower than the
///   target. A checkout (0 left) gets 1 bonus point.
/// - After the last round, the players get their places by points. Equal points share a place. There is no play on.
public struct CheckoutClashState: DartGame {
    public static let modeID = "checkoutClash"
    public static let playerCountRange = 2...8

    public let config: CheckoutClashConfig
    /// The target of each round (`config.targets`).
    public let targets: [Int]
    public private(set) var players: [CheckoutClashPlayerState]
    public private(set) var currentPlayerIndex = 0
    public private(set) var currentVisit = Visit()
    /// The current round, starting at 0.
    public private(set) var round = 0
    /// The score left of the current player in the visit.
    public private(set) var remaining: Int
    public private(set) var dartCount = 0
    public private(set) var placements: [[Int]] = []
    public private(set) var isOver = false
    public private(set) var dartCountAtLastPlacement: Int?

    public init(config: CheckoutClashConfig, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "Checkout Clash needs 2 to 8 players")
        precondition(config.isValid, "Invalid Checkout Clash configuration")
        self.config = config
        targets = config.targets
        remaining = targets[0]
        players = Array(repeating: CheckoutClashPlayerState(results: Array(repeating: nil, count: config.rounds)),
                        count: playerCount)
    }

    public var playerCount: Int { players.count }

    /// The target of the current round (the last round after the end).
    public var target: Int { targets[min(round, config.rounds - 1)] }

    public var nextPosition: DartPosition? {
        guard !isOver else { return nil }
        return DartPosition(playerIndex: currentPlayerIndex, setIndex: 0, legIndex: 0, visitIndex: round,
                            dartInVisit: currentVisit.count)
    }

    /// The players with points in the last completed round, or empty before the end of the first round.
    public var lastRoundScorers: [Int] {
        guard round > 0 else { return [] }
        return players.indices.filter { (players[$0].results[round - 1]?.points ?? 0) > 0 }
    }

    /// The standard Double Out route for the score left with the darts left of the visit, or `nil`.
    public var checkoutRoute: [Segment]? {
        guard !isOver else { return nil }
        return CheckoutCalculator.route(remaining: remaining, dartsLeft: 3 - currentVisit.count, outRule: .double)
    }

    /// True if `segment` busts with `remaining` left: below 0, 1 left, or 0 without a double (the bull is a double).
    public static func busts(_ segment: Segment, remaining: Int) -> Bool {
        let left = remaining - segment.score
        return left < 0 || left == 1 || (left == 0 && !segment.isDouble)
    }

    @discardableResult
    public mutating func play(_ segment: Segment) -> GameDartOutcome? {
        guard let position = nextPosition, segment.isValid else { return nil }
        let p = currentPlayerIndex
        dartCount += 1
        currentVisit.append(segment)
        players[p].darts += 1
        var event = GameEvent.scored
        var points = segment.score
        if Self.busts(segment, remaining: remaining) {
            remaining = target
            currentVisit.isBust = true
            points = 0
            event = .bust
        } else {
            remaining -= segment.score
            if remaining == 0 { event = .playerFinished }
        }
        currentVisit.points = target - remaining
        if event != .scored || currentVisit.isComplete { endVisit() }
        if lastDartDecidedPlace { event = .gameWon }
        return GameDartOutcome(position: position, points: points, event: event)
    }

    private mutating func endVisit() {
        let current = currentPlayerIndex
        players[current].results[round] = CheckoutClashResult(left: remaining)
        players[current].lastVisit = currentVisit
        currentVisit = Visit()
        let next = (current + 1) % players.count
        currentPlayerIndex = next
        if next <= current { endRound() }
        remaining = target
    }

    private mutating func endRound() {
        let lefts = players.map { $0.results[round]?.left ?? target }
        if let best = lefts.min(), best < target {
            for i in players.indices where lefts[i] == best {
                let points = best == 0 ? 2 : 1
                players[i].results[round]?.points = points
                players[i].total += points
            }
        }
        round += 1
        guard round >= config.rounds else { return }
        // The last round ended: all players get places by points.
        var remainingPlayers = Array(players.indices)
        while !remainingPlayers.isEmpty {
            let best = remainingPlayers.map { players[$0].total }.max() ?? 0
            let group = remainingPlayers.filter { players[$0].total == best }
            placements.append(group)
            remainingPlayers.removeAll { group.contains($0) }
        }
        dartCountAtLastPlacement = dartCount
        isOver = true
    }
}
