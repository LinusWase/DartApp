import Foundation

/// The configuration of "Beat your average" (B4): a number of visits and a target average.
public struct ScoringDrillConfig: GameConfig {
    public static let visitRange = 3...30
    public static let defaultVisits = 10
    public static let targetRange = 1.0...180.0
    /// The suggested target is the recent average × this factor (`TR-BEAT`).
    public static let targetFactor = 1.05

    public var visits: Int
    /// The 3-dart average to beat.
    public var targetAverage: Double

    public init(visits: Int = defaultVisits, targetAverage: Double) {
        self.visits = visits
        self.targetAverage = targetAverage
    }

    public var isValid: Bool { Self.visitRange.contains(visits) && Self.targetRange.contains(targetAverage) }

    /// The darts of the whole drill.
    public var totalDarts: Int { visits * 3 }

    private enum CodingKeys: String, CodingKey { case visits, targetAverage }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        visits = try container.decode(Int.self, forKey: .visits)
        targetAverage = try container.decode(Double.self, forKey: .targetAverage)
        guard isValid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "Invalid scoring drill configuration"))
        }
    }

    /// The suggested target (`TR-BEAT`): the 3-dart average of the last 10 X01 sessions × 1.05, rounded to 0.1.
    /// `nil` when those sessions have fewer darts than `Gate.trendX01Darts`: then the player enters the target.
    public static func suggestedTarget(playerID: UUID, analyses: [GameAnalysis], calendar: Calendar = .current) -> Double? {
        let x01 = analyses.filter { $0.modeID == X01State.modeID }
        let sessions = Sessions.sessions(of: playerID, in: x01, calendar: calendar).suffix(10)
        var stats = PlayerStats(playerID: playerID)
        for game in sessions.flatMap(\.games) {
            if let player = game.player(playerID) { stats.add(player) }
        }
        guard Gate.trendX01Darts.passes(stats.x01.darts), let average = stats.threeDartAverage else { return nil }
        let target = (average * targetFactor * 10).rounded() / 10
        return min(max(target, targetRange.lowerBound), targetRange.upperBound)
    }
}

/// The state of "Beat your average" (one player, `TR-BEAT`).
///
/// Rules:
/// - The player throws `visits` visits of 3 darts. Each dart scores its face value. There is no bust and no out rule.
/// - The drill ends after the last visit. The player takes 1st place. The target is beaten when the average
///   is at least the target average.
public struct ScoringDrillState: DartGame {
    public static let modeID = "scoringDrill"
    public static let playerCountRange = 1...1

    public let config: ScoringDrillConfig
    public private(set) var currentVisit = Visit()
    public private(set) var dartCount = 0
    public private(set) var placements: [[Int]] = []
    public private(set) var isOver = false
    public private(set) var dartCountAtLastPlacement: Int?
    public private(set) var points = 0
    /// The totals of the complete visits.
    public private(set) var visitTotals: [Int] = []
    public private(set) var lastVisit: Visit?

    public init(config: ScoringDrillConfig, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "The scoring drill has 1 player")
        precondition(config.isValid, "Invalid scoring drill configuration")
        self.config = config
    }

    public var playerCount: Int { 1 }
    public var currentPlayerIndex: Int { 0 }

    public var nextPosition: DartPosition? {
        guard !isOver else { return nil }
        return DartPosition(playerIndex: 0, setIndex: 0, legIndex: 0, visitIndex: visitTotals.count,
                            dartInVisit: currentVisit.count)
    }

    /// The 3-dart average so far, or `nil` before the first dart.
    public var average: Double? { dartCount == 0 ? nil : Double(points) / Double(dartCount) * 3 }

    /// True when the average is at least the target.
    public var isBeaten: Bool { (average ?? 0) >= config.targetAverage }

    /// The 3-dart average that the darts left need to reach the target, or `nil` when no darts are left.
    /// It can be 0 (the target is safe) or above 180 (the target is out of reach).
    public var neededAverage: Double? {
        let left = config.totalDarts - dartCount
        guard left > 0 else { return nil }
        let needed = config.targetAverage / 3 * Double(config.totalDarts) - Double(points)
        return max(0, needed / Double(left) * 3)
    }

    @discardableResult
    public mutating func play(_ segment: Segment) -> GameDartOutcome? {
        guard let position = nextPosition, segment.isValid else { return nil }
        dartCount += 1
        currentVisit.append(segment)
        let value = segment.score
        currentVisit.points += value
        points += value
        if currentVisit.isComplete {
            visitTotals.append(currentVisit.points)
            lastVisit = currentVisit
            currentVisit = Visit()
            if visitTotals.count == config.visits {
                placements = [[0]]
                dartCountAtLastPlacement = dartCount
                isOver = true
                return GameDartOutcome(position: position, points: value, event: .gameWon)
            }
        }
        return GameDartOutcome(position: position, points: value, event: .scored)
    }
}
