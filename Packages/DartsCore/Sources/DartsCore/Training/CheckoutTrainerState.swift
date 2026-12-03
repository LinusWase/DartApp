/// The configuration of a checkout trainer session: start numbers, a dart limit for each number and the out rule.
public struct CheckoutTrainerConfig: GameConfig {
    public static let numberCountRange = 1...30
    public static let dartLimitRange = 1...30
    /// The dart limits that the setup offers.
    public static let dartLimits = [3, 6, 9]
    /// The numbers of a session.
    public static let sessionNumbers = 10

    public var numbers: [Int]
    public var dartLimit: Int
    public var outRule: OutRule
    /// The difficulty that made the numbers, or `nil` for "My weakest range".
    public var difficulty: TrainingDifficulty?

    public init(numbers: [Int], dartLimit: Int = 9, outRule: OutRule = .double, difficulty: TrainingDifficulty? = nil) {
        self.numbers = numbers
        self.dartLimit = dartLimit
        self.outRule = outRule
        self.difficulty = difficulty
    }

    public var isValid: Bool {
        Self.numberCountRange.contains(numbers.count) && Self.dartLimitRange.contains(dartLimit)
            && numbers.allSatisfy { CheckoutTrainer.isFinishable($0, dartLimit: dartLimit, outRule: outRule) }
    }

    private enum CodingKeys: String, CodingKey { case numbers, dartLimit, outRule, difficulty }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        numbers = try container.decode([Int].self, forKey: .numbers)
        dartLimit = try container.decode(Int.self, forKey: .dartLimit)
        outRule = try container.decode(OutRule.self, forKey: .outRule)
        difficulty = try container.decodeIfPresent(TrainingDifficulty.self, forKey: .difficulty)
        guard isValid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "Invalid checkout trainer configuration"))
        }
    }
}

/// The result of one number of the checkout trainer.
public struct CheckoutAttempt: Hashable, Sendable {
    public var number: Int
    /// The darts that the player threw at the number.
    public var darts: Int
    public var finished: Bool
}

/// The state of a checkout trainer session (one player, `TR-COTR`).
///
/// Rules:
/// - Each number is one X01 leg with the out rule of the config and Straight In. The X01 bust rule applies:
///   a bust ends the visit, and the score goes back to the start of the visit.
/// - The attempt at a number ends at the finish or when the player used the dart limit. Then the next number starts.
/// - The session ends after the last number. The player takes 1st place.
public struct CheckoutTrainerState: DartGame {
    public static let modeID = "checkoutTrainer"
    public static let playerCountRange = 1...1

    public let config: CheckoutTrainerConfig
    /// The X01 leg of the current number.
    public private(set) var leg: X01State
    /// The index of the current number.
    public private(set) var numberIndex = 0
    /// The results of the numbers that ended, in sequence.
    public private(set) var attempts: [CheckoutAttempt] = []
    public private(set) var dartCount = 0
    public private(set) var placements: [[Int]] = []
    public private(set) var isOver = false
    public private(set) var dartCountAtLastPlacement: Int?
    /// The darts of the last complete visit, for the dart boxes. A new number clears it.
    public private(set) var lastVisit: Visit?

    public init(config: CheckoutTrainerConfig, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "The checkout trainer has 1 player")
        precondition(config.isValid, "Invalid checkout trainer configuration")
        self.config = config
        leg = Self.leg(for: config.numbers[0], outRule: config.outRule)
    }

    private static func leg(for number: Int, outRule: OutRule) -> X01State {
        X01State(config: X01Config(startScore: number, inRule: .straight, outRule: outRule, format: MatchFormat(legs: .firstTo(1))),
                 playerCount: 1)
    }

    public var playerCount: Int { 1 }
    public var currentPlayerIndex: Int { 0 }
    public var currentVisit: Visit { leg.currentVisit }

    /// The current number, or `nil` when the session is over.
    public var number: Int? { isOver ? nil : config.numbers[numberIndex] }
    /// The score left of the current number.
    public var remaining: Int { leg.players[0].remaining }
    /// The darts thrown at the current number.
    public var dartsAtNumber: Int { leg.players[0].matchDarts }
    /// The darts left for the current number.
    public var dartsLeft: Int { isOver ? 0 : config.dartLimit - dartsAtNumber }
    /// The numbers finished so far.
    public var finishedCount: Int { attempts.filter(\.finished).count }

    public var nextPosition: DartPosition? {
        guard !isOver, let p = leg.nextPosition else { return nil }
        return DartPosition(playerIndex: 0, setIndex: 0, legIndex: numberIndex, visitIndex: p.visitIndex,
                            dartInVisit: p.dartInVisit)
    }

    /// The checkout route for the rest of the visit, or `nil` if the darts left of the visit and of the limit
    /// cannot finish. `planner` gives personal routes (`CheckoutPlanner`). The route of the X01 leg stays stable
    /// in a visit. When the limit has fewer darts than the visit, the route is planned for the darts of the limit.
    public func checkoutRoute(planner: CheckoutPlanner? = nil) -> [Segment]? {
        guard !isOver else { return nil }
        let darts = min(3 - leg.currentVisit.count, dartsLeft)
        if darts == 3 - leg.currentVisit.count {
            // The limit does not cut the visit: the stable route of the X01 leg.
            return leg.checkoutRoute(forPlayer: 0, planner: planner)
        }
        let planner = planner.flatMap { $0.outRule == config.outRule ? $0 : nil }
        return planner?.route(remaining: remaining, dartsLeft: darts)
            ?? CheckoutCalculator.route(remaining: remaining, dartsLeft: darts, outRule: config.outRule)
    }

    @discardableResult
    public mutating func play(_ segment: Segment) -> GameDartOutcome? {
        guard let position = nextPosition, let outcome = leg.apply(segment) else { return nil }
        dartCount += 1
        let finished = leg.isFinished
        if finished || dartsAtNumber >= config.dartLimit {
            attempts.append(CheckoutAttempt(number: config.numbers[numberIndex], darts: dartsAtNumber, finished: finished))
            lastVisit = nil
            numberIndex += 1
            if numberIndex == config.numbers.count {
                placements = [[0]]
                dartCountAtLastPlacement = dartCount
                isOver = true
                return GameDartOutcome(position: position, points: outcome.points, event: .gameWon)
            }
            leg = Self.leg(for: config.numbers[numberIndex], outRule: config.outRule)
            return GameDartOutcome(position: position, points: outcome.points, event: finished ? .legWon : .attemptFailed)
        }
        if leg.currentVisit.count == 0 { lastVisit = leg.players[0].lastVisit }
        return GameDartOutcome(position: position, points: outcome.points, event: outcome.event == .bust ? .bust : .scored)
    }
}

/// The number generators of the checkout trainer (B3).
public enum CheckoutTrainer {
    /// The ranges of the difficulties.
    public static func range(_ difficulty: TrainingDifficulty) -> ClosedRange<Int> {
        switch difficulty {
        case .easy: 2...40
        case .medium: 41...100
        case .hard: 101...170
        }
    }

    /// True if a player can finish `number` within `dartLimit` darts under `outRule`. With 3 darts or fewer,
    /// a route must exist. With more darts, all numbers from the lowest finish to 170 are possible.
    public static func isFinishable(_ number: Int, dartLimit: Int, outRule: OutRule) -> Bool {
        // Each number is an X01 leg, so it needs a valid X01 start score (2 or more).
        guard number >= X01Config.startScoreRange.lowerBound, number <= CheckoutCalculator.maximumFinish, dartLimit >= 1
        else { return false }
        if CheckoutCalculator.route(remaining: number, dartsLeft: min(dartLimit, 3), outRule: outRule) != nil { return true }
        // More than 3 darts: score down to a finish. Double Out and Master Out need at least 2.
        return dartLimit > 3 && (outRule == .straight || number >= 2)
    }

    /// `count` different random numbers of `range` that are finishable (fewer if the range has fewer).
    public static func numbers(in range: ClosedRange<Int>, count: Int = CheckoutTrainerConfig.sessionNumbers,
                               dartLimit: Int, outRule: OutRule, seed: UInt64) -> [Int] {
        var rng = SeededRandom(seed: seed)
        let candidates = range.filter { isFinishable($0, dartLimit: dartLimit, outRule: outRule) }
        return Array(rng.shuffled(candidates).prefix(count))
    }

    /// The range of `HotColdZones.ranges` with the lowest conversion that passes `G-CO`, or `nil`.
    public static func weakestRange(_ zones: HotColdZones) -> ClosedRange<Int>? {
        zip(HotColdZones.ranges, zones.rangeConversion)
            .filter { Gate.checkoutRange.passes($0.1.attempts) && $0.1.rate != nil }
            .min { ($0.1.rate ?? 0) < ($1.1.rate ?? 0) }?.0
    }
}
