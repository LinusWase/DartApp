/// The configuration of a Klockan (Around the Clock) game.
public struct KlockanConfig: GameConfig {
    public enum Variant: String, Hashable, Sendable, Codable, CaseIterable {
        /// Single, double and triple of the target are one hit.
        case standard
        /// A single advances 1 target, a double 2, a triple 3. The player cannot skip from below 20 to Bull.
        case skip
        /// Only a double of the target is a hit.
        case doublesOnly
        /// Only a triple of the target is a hit.
        case triplesOnly
    }

    public var variant: Variant
    /// True if only the bull (50) finishes. False: the outer bull (25) also finishes.
    public var innerBullOnly: Bool

    public init(variant: Variant = .standard, innerBullOnly: Bool = false) {
        self.variant = variant
        self.innerBullOnly = innerBullOnly
    }

    public var isValid: Bool { true }

    private enum CodingKeys: String, CodingKey { case variant, innerBullOnly }

    /// Decodes a config. Configs from before `innerBullOnly` existed decode with `false`.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        variant = try container.decode(Variant.self, forKey: .variant)
        innerBullOnly = try container.decodeIfPresent(Bool.self, forKey: .innerBullOnly) ?? false
    }
}

/// The state of one player in Klockan.
public struct KlockanPlayerState: Hashable, Sendable {
    /// The current target: 1...20, then 21 for Bull, then 22 when the player finished.
    public internal(set) var target = 1
    public internal(set) var darts = 0
    /// The darts that the player used to finish, or `nil`.
    public internal(set) var finishedAfterDarts: Int?
    public internal(set) var lastVisit: Visit?

    public var hasFinished: Bool { finishedAfterDarts != nil }
}

/// The state of a Klockan (Around the Clock) game.
///
/// Rules:
/// - Hit 1 to 20 in sequence, then Bull to finish. The Bull target accepts the outer bull and the bull,
///   or only the bull with `innerBullOnly`.
/// - After a hit, the player continues at the next target with the darts left of the visit.
/// - The variant sets which darts are hits (see `KlockanConfig.Variant`).
/// - Equal turns: when a player finishes, the round continues to its end. All players who finished in
///   that round share the place, listed by darts used (fewest first).
/// - Play on for places: players with a place throw no more darts. The others continue until the
///   next round with a finisher. The last player gets the last place.
public struct KlockanState: DartGame {
    public static let modeID = "klockan"
    public static let playerCountRange = 1...8
    /// The target number of the Bull.
    public static let bullTarget = 21

    /// The configuration. Showdown changes the variant at the start of each round (`ShowdownState`).
    public internal(set) var config: KlockanConfig
    public private(set) var players: [KlockanPlayerState]
    public private(set) var currentPlayerIndex = 0
    public private(set) var currentVisit = Visit()
    /// The current round, starting at 0.
    public private(set) var round = 0
    public private(set) var dartCount = 0
    public private(set) var placements: [[Int]] = []
    public private(set) var isOver = false
    public private(set) var dartCountAtLastPlacement: Int?
    /// The players who finished in the current round.
    private var finishedThisRound: [Int] = []

    public init(config: KlockanConfig, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "Klockan needs 1 to 8 players")
        self.config = config
        players = Array(repeating: KlockanPlayerState(), count: playerCount)
    }

    public var playerCount: Int { players.count }

    public var nextPosition: DartPosition? {
        guard !isOver else { return nil }
        return DartPosition(playerIndex: currentPlayerIndex, setIndex: 0, legIndex: 0, visitIndex: round,
                            dartInVisit: currentVisit.count)
    }

    /// For each dart of `visit`, true when the dart hit the target of that moment.
    /// `endTarget` is the target of the player after the visit; `visit.points` is the number of targets
    /// that the visit advanced, so the visit started at `endTarget - visit.points`.
    public static func hits(in visit: Visit, endTarget: Int, config: KlockanConfig) -> [Bool] {
        var target = endTarget - visit.points
        return visit.segments.map { segment in
            let steps = advance(of: segment, target: target, config: config)
            target += steps
            return steps > 0
        }
    }

    /// The hits of the last completed visit of player `index`. While the player throws, the darts of the
    /// current visit moved the target after the last visit.
    public func lastVisitHits(of index: Int) -> [Bool] {
        guard let visit = players[index].lastVisit else { return [] }
        let current = index == currentPlayerIndex ? currentVisit.points : 0
        return Self.hits(in: visit, endTarget: players[index].target - current, config: config)
    }

    /// The hits of the current visit.
    public var currentVisitHits: [Bool] {
        Self.hits(in: currentVisit, endTarget: players[currentPlayerIndex].target, config: config)
    }

    /// The number of targets that `segment` advances a player on `target` (0 for a miss of the target).
    public static func advance(of segment: Segment, target: Int, config: KlockanConfig) -> Int {
        if target == bullTarget {
            return segment == .bull || (!config.innerBullOnly && segment == .outerBull) ? 1 : 0
        }
        guard segment.number == target else { return 0 }
        let steps: Int = switch config.variant {
        case .standard: 1
        case .skip: segment.multiplier
        case .doublesOnly: segment.isDouble ? 1 : 0
        case .triplesOnly: segment.isTriple ? 1 : 0
        }
        guard steps > 0 else { return 0 }
        return target < 20 ? min(target + steps, 20) - target : 1
    }

    private var activeIndices: [Int] { players.indices.filter { !hasPlace($0) } }

    @discardableResult
    public mutating func play(_ segment: Segment) -> GameDartOutcome? {
        guard let position = nextPosition, segment.isValid else { return nil }
        let p = currentPlayerIndex
        let hadWinner = isFinished
        dartCount += 1
        currentVisit.append(segment)
        players[p].darts += 1
        let steps = Self.advance(of: segment, target: players[p].target, config: config)
        players[p].target += steps
        currentVisit.points += steps

        let finished = players[p].target > Self.bullTarget
        if finished {
            players[p].finishedAfterDarts = players[p].darts
            finishedThisRound.append(p)
            endVisit()
        } else if currentVisit.isComplete {
            endVisit()
        }
        let event: GameEvent = lastDartDecidedPlace ? (hadWinner ? .placed : .gameWon)
            : (finished ? .playerFinished : .scored)
        return GameDartOutcome(position: position, points: steps, event: event)
    }

    private mutating func endVisit() {
        players[currentPlayerIndex].lastVisit = currentVisit
        currentVisit = Visit()
        let n = players.count
        let current = currentPlayerIndex
        // The next player who has no place and did not finish in this round.
        var next = (current + 1) % n
        var steps = 0
        while (hasPlace(next) || players[next].hasFinished), steps < n {
            next = (next + 1) % n
            steps += 1
        }
        let wrapped = next <= current || steps >= n
        if wrapped { endRound() }
        guard !isOver else { return }
        if wrapped {
            // The round ended: start again with the first player without a place.
            next = 0
            while hasPlace(next) { next += 1 }
        }
        currentPlayerIndex = next
    }

    private mutating func endRound() {
        round += 1
        guard !finishedThisRound.isEmpty else { return }
        let group = finishedThisRound.sorted {
            (players[$0].finishedAfterDarts!, $0) < (players[$1].finishedAfterDarts!, $1)
        }
        finishedThisRound = []
        placements.append(group)
        dartCountAtLastPlacement = dartCount
        let remaining = activeIndices
        if remaining.count <= 1 {
            if let last = remaining.first { placements.append([last]) }
            isOver = true
        }
    }
}
