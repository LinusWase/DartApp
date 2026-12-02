/// The configuration of a Shanghai game.
public struct ShanghaiConfig: GameConfig {
    /// The permitted numbers of rounds. Round N targets number N.
    public static let roundRange = 1...20

    public var rounds: Int

    public init(rounds: Int = 7) {
        self.rounds = rounds
    }

    public var isValid: Bool { Self.roundRange.contains(rounds) }

    private enum CodingKeys: String, CodingKey { case rounds }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rounds = try container.decode(Int.self, forKey: .rounds)
        guard isValid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid Shanghai configuration"))
        }
    }
}

/// The state of one player in Shanghai.
public struct ShanghaiPlayerState: Hashable, Sendable {
    /// The score of each round.
    public internal(set) var roundScores: [Int]
    public internal(set) var total = 0
    public internal(set) var darts = 0
    public internal(set) var lastVisit: Visit?
}

/// The state of a Shanghai game.
///
/// Rules:
/// - Round N targets number N. Only that number scores: single N, double 2N, triple 3N.
/// - Single, double and triple of the round's number in one visit (any order) is a Shanghai: the player
///   takes the next place at once. With 3 or more players, the others can play on.
/// - After the last round, the remaining players get their places by total. Equal totals share a place.
public struct ShanghaiState: DartGame {
    public static let modeID = "shanghai"
    public static let playerCountRange = 1...8

    public let config: ShanghaiConfig
    public private(set) var players: [ShanghaiPlayerState]
    public private(set) var currentPlayerIndex = 0
    public private(set) var currentVisit = Visit()
    /// The current round, starting at 0. The target is `round + 1`.
    public private(set) var round = 0
    public private(set) var dartCount = 0
    public private(set) var placements: [[Int]] = []
    public private(set) var isOver = false
    public private(set) var dartCountAtLastPlacement: Int?
    /// The players who won a place with a Shanghai, in sequence.
    public private(set) var shanghaiPlayerIndices: [Int] = []

    public init(config: ShanghaiConfig, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "Shanghai needs 1 to 8 players")
        precondition(config.isValid, "Invalid Shanghai configuration")
        self.config = config
        players = Array(repeating: ShanghaiPlayerState(roundScores: Array(repeating: 0, count: config.rounds)),
                        count: playerCount)
    }

    public var playerCount: Int { players.count }

    /// The player who won 1st place with a Shanghai, or `nil`.
    public var shanghaiPlayerIndex: Int? {
        guard let first = shanghaiPlayerIndices.first, winnerIndices == [first] else { return nil }
        return first
    }

    /// The number of the current round.
    public var target: Int { min(round, config.rounds - 1) + 1 }

    public var nextPosition: DartPosition? {
        guard !isOver else { return nil }
        return DartPosition(playerIndex: currentPlayerIndex, setIndex: 0, legIndex: 0, visitIndex: round,
                            dartInVisit: currentVisit.count)
    }

    /// The points of a segment in a round: the face value if the number is the round's number, else 0.
    public static func points(of segment: Segment, target: Int) -> Int {
        guard case let number? = segment.number, number == target, segment.isHit else { return 0 }
        return segment.score
    }

    /// True if the darts contain a single, a double and a triple of `target`.
    public static func isShanghai(_ darts: [Segment], target: Int) -> Bool {
        darts.contains(.single(target)) && darts.contains(.double(target)) && darts.contains(.triple(target))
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
        let points = Self.points(of: segment, target: target)
        players[p].roundScores[round] += points
        players[p].total += points
        currentVisit.points += points

        if Self.isShanghai(currentVisit.segments, target: target) {
            shanghaiPlayerIndices.append(p)
            addPlacement([p])
            endVisit()
        } else if currentVisit.isComplete {
            endVisit()
        }
        let event: GameEvent = lastDartDecidedPlace ? (hadWinner ? .placed : .gameWon) : .scored
        return GameDartOutcome(position: position, points: points, event: event)
    }

    private mutating func addPlacement(_ group: [Int]) {
        placements.append(group)
        dartCountAtLastPlacement = dartCount
        let remaining = activeIndices
        if remaining.count <= 1 {
            if let last = remaining.first { placements.append([last]) }
            isOver = true
        }
    }

    private mutating func endVisit() {
        players[currentPlayerIndex].lastVisit = currentVisit
        currentVisit = Visit()
        guard !isOver else { return }
        let n = players.count
        let current = currentPlayerIndex
        var next = (current + 1) % n
        while hasPlace(next) { next = (next + 1) % n }
        currentPlayerIndex = next
        guard next <= current else { return }
        round += 1
        guard round >= config.rounds else { return }
        // The last round ended: the remaining players get places by total.
        var remaining = activeIndices
        while !remaining.isEmpty, !isOver {
            let best = remaining.map { players[$0].total }.max() ?? 0
            addPlacement(remaining.filter { players[$0].total == best })
            remaining = activeIndices
        }
        isOver = true
    }
}
