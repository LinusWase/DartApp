/// The kind of a drill: the training that made its targets.
public enum DrillKind: String, Hashable, Sendable, Codable, CaseIterable {
    /// B1: the daily challenge of the date.
    case daily
    /// B2: target practice (weaknesses, random or one target).
    case targetPractice
    /// B5: the three-dart challenge.
    case threeDart
}

/// The difficulty of a three-dart challenge or a checkout trainer session. Never change the raw values.
public enum TrainingDifficulty: String, Hashable, Sendable, Codable, CaseIterable {
    case easy, medium, hard
}

/// The configuration of a drill: a list of targets with a fixed number of darts at each target.
public struct DrillConfig: GameConfig {
    /// The permitted numbers of targets.
    public static let targetCountRange = 1...60
    /// The permitted numbers of darts at each target.
    public static let dartsPerTargetRange = 1...30
    /// The maximum number of darts of a drill.
    public static let maximumDarts = 90

    public var kind: DrillKind
    /// The targets in sequence. Each target is a scoring segment (`S20`, `D16`, `T19`, `S25`, `D25`).
    public var targets: [Segment]
    public var dartsPerTarget: Int
    /// The ID of the daily challenge in `DailyChallenge.catalog` (`daily` only).
    public var challengeID: String?
    /// The day key year × 10000 + month × 100 + day (`daily` only).
    public var day: Int?
    /// The difficulty (`threeDart` only).
    public var difficulty: TrainingDifficulty?

    public init(kind: DrillKind, targets: [Segment], dartsPerTarget: Int, challengeID: String? = nil, day: Int? = nil,
                difficulty: TrainingDifficulty? = nil) {
        self.kind = kind
        self.targets = targets
        self.dartsPerTarget = dartsPerTarget
        self.challengeID = challengeID
        self.day = day
        self.difficulty = difficulty
    }

    /// The darts of the whole drill.
    public var totalDarts: Int { targets.count * dartsPerTarget }

    /// The maximum score: 3 points for each dart (`TR-SCORE`).
    public var maximumScore: Int { totalDarts * DrillState.exactHitPoints }

    public var isValid: Bool {
        Self.targetCountRange.contains(targets.count) && Self.dartsPerTargetRange.contains(dartsPerTarget)
            && totalDarts <= Self.maximumDarts && targets.allSatisfy { $0.isHit && $0.isValid }
    }

    private enum CodingKeys: String, CodingKey { case kind, targets, dartsPerTarget, challengeID, day, difficulty }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = try container.decode(DrillKind.self, forKey: .kind)
        targets = try container.decode([Segment].self, forKey: .targets)
        dartsPerTarget = try container.decode(Int.self, forKey: .dartsPerTarget)
        challengeID = try container.decodeIfPresent(String.self, forKey: .challengeID)
        day = try container.decodeIfPresent(Int.self, forKey: .day)
        difficulty = try container.decodeIfPresent(TrainingDifficulty.self, forKey: .difficulty)
        guard isValid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid drill configuration"))
        }
    }
}

/// The state of a drill (one player).
///
/// Rules:
/// - The player throws `dartsPerTarget` darts at each target, in sequence. Visits have 3 darts.
/// - Each dart scores by the drill table (`TR-SCORE`): 3 points for the target segment, 1 point for the target
///   number in another ring (the outer bull and the bull are the same number), else 0.
/// - The drill ends after the last dart. The player takes 1st place.
public struct DrillState: DartGame {
    public static let modeID = "drill"
    public static let playerCountRange = 1...1

    /// The points of a dart that hits the target segment.
    public static let exactHitPoints = 3
    /// The points of a dart that hits the target number in another ring.
    public static let numberHitPoints = 1

    public let config: DrillConfig
    public private(set) var currentVisit = Visit()
    public private(set) var dartCount = 0
    public private(set) var placements: [[Int]] = []
    public private(set) var isOver = false
    public private(set) var dartCountAtLastPlacement: Int?
    /// The sum of the drill points.
    public private(set) var score = 0
    /// Darts that hit the target segment.
    public private(set) var exactHits = 0
    /// Darts that hit the target number in another ring.
    public private(set) var numberHits = 0
    /// The darts of the last complete visit, for the dart boxes.
    public private(set) var lastVisit: Visit?
    private var visitIndex = 0

    public init(config: DrillConfig, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "A drill has 1 player")
        precondition(config.isValid, "Invalid drill configuration")
        self.config = config
    }

    public var playerCount: Int { 1 }
    public var currentPlayerIndex: Int { 0 }

    public var nextPosition: DartPosition? {
        guard !isOver else { return nil }
        return DartPosition(playerIndex: 0, setIndex: 0, legIndex: 0, visitIndex: visitIndex,
                            dartInVisit: currentVisit.count)
    }

    /// The index of the target of the next dart, or `nil` when the drill is over.
    public var targetIndex: Int? { isOver ? nil : dartCount / config.dartsPerTarget }

    /// The target of the next dart, or `nil` when the drill is over.
    public var target: Segment? { targetIndex.map { config.targets[$0] } }

    /// The darts left at the current target, this dart included.
    public var dartsLeftAtTarget: Int { isOver ? 0 : config.dartsPerTarget - dartCount % config.dartsPerTarget }

    /// The darts left in the drill.
    public var dartsLeft: Int { config.totalDarts - dartCount }

    /// The target of the dart with index `dartIndex` (0 for the first dart).
    public func target(ofDart dartIndex: Int) -> Segment {
        config.targets[min(dartIndex / config.dartsPerTarget, config.targets.count - 1)]
    }

    /// The drill points of `segment` at `target` (`TR-SCORE`).
    public static func points(of segment: Segment, target: Segment) -> Int {
        guard segment.isHit, let number = segment.number, number == target.number else { return 0 }
        return segment == target ? exactHitPoints : numberHitPoints
    }

    @discardableResult
    public mutating func play(_ segment: Segment) -> GameDartOutcome? {
        guard let position = nextPosition, let target, segment.isValid else { return nil }
        dartCount += 1
        currentVisit.append(segment)
        let points = Self.points(of: segment, target: target)
        currentVisit.points += points
        score += points
        if points == Self.exactHitPoints { exactHits += 1 } else if points > 0 { numberHits += 1 }

        if dartCount == config.totalDarts {
            placements = [[0]]
            dartCountAtLastPlacement = dartCount
            isOver = true
            endVisit()
            return GameDartOutcome(position: position, points: points, event: .gameWon)
        }
        if currentVisit.isComplete { endVisit() }
        return GameDartOutcome(position: position, points: points, event: .scored)
    }

    private mutating func endVisit() {
        lastVisit = currentVisit
        currentVisit = Visit()
        if !isOver { visitIndex += 1 }
    }
}
