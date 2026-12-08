/// A colour of the dartboard. The raw values are part of the colour draw (`ColoursConfig.colours`): never change
/// them or their order.
public enum BoardColour: String, CaseIterable, Hashable, Sendable, Codable {
    case white
    case dark
    case green
    case red

    /// The numbers with a dark single area. Their double and triple rings are red. The other numbers have a white
    /// single area and green rings (a standard board: 20 is dark at the top, then the colours alternate).
    public static let darkNumbers: Set<Int> = [20, 18, 13, 10, 2, 3, 7, 8, 14, 12]

    /// The colour of a segment, or `nil` for a miss and a bounce-out.
    /// Outer bull (25) is green, bull (50) is red.
    public init?(of segment: Segment) {
        switch segment {
        case .miss, .bounceOut: return nil
        case .single(let n): self = Self.darkNumbers.contains(n) ? .dark : .white
        case .double(let n), .triple(let n): self = Self.darkNumbers.contains(n) ? .red : .green
        case .outerBull: self = .green
        case .bull: self = .red
        }
    }
}

/// The configuration of a Colours game.
public struct ColoursConfig: GameConfig {
    /// The permitted numbers of rounds.
    public static let roundRange = 1...20
    /// The permitted seeds of the colour draw (a JSON number keeps them exact).
    public static let seedRange = 0...Int(UInt32.max)

    public var rounds: Int
    /// The seed of the colour draw. The app makes a random seed when the game starts.
    public var seed: Int

    public init(rounds: Int = 10, seed: Int = 0) {
        self.rounds = rounds
        self.seed = seed
    }

    /// A configuration with a random seed.
    public static func random(rounds: Int) -> ColoursConfig {
        ColoursConfig(rounds: rounds, seed: Int.random(in: seedRange))
    }

    public var isValid: Bool { Self.roundRange.contains(rounds) && Self.seedRange.contains(seed) }

    /// The colour of each round. The same seed always gives the same colours, so that a replay gives the same game.
    /// Each round draws `next() % 4` from `SeededRandom` in the order of `BoardColour.allCases`. Never change this.
    public var colours: [BoardColour] {
        var random = SeededRandom(seed: UInt64(seed))
        return (0..<rounds).map { _ in BoardColour.allCases[Int(random.next() % 4)] }
    }

    private enum CodingKeys: String, CodingKey { case rounds, seed }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rounds = try container.decode(Int.self, forKey: .rounds)
        seed = try container.decode(Int.self, forKey: .seed)
        guard isValid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid Colours configuration"))
        }
    }
}

/// The state of one player in Colours.
public struct ColoursPlayerState: Hashable, Sendable {
    /// The score of each round.
    public internal(set) var roundScores: [Int]
    public internal(set) var total = 0
    public internal(set) var darts = 0
    public internal(set) var lastVisit: Visit?
}

/// The state of a Colours game.
///
/// Rules:
/// - Each round has a colour from the draw: white, dark, green or red. All players throw at the same colour.
/// - A dart that hits a segment of the round's colour scores its face value. All other darts score 0.
/// - After the last round, the players get their places by total. Equal totals share a place.
public struct ColoursState: DartGame {
    public static let modeID = "colours"
    public static let playerCountRange = 1...8

    public let config: ColoursConfig
    /// The colour of each round (`config.colours`).
    public let colours: [BoardColour]
    public private(set) var players: [ColoursPlayerState]
    public private(set) var currentPlayerIndex = 0
    public private(set) var currentVisit = Visit()
    /// The current round, starting at 0.
    public private(set) var round = 0
    public private(set) var dartCount = 0
    public private(set) var placements: [[Int]] = []
    public private(set) var isOver = false
    public private(set) var dartCountAtLastPlacement: Int?

    public init(config: ColoursConfig, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "Colours needs 1 to 8 players")
        precondition(config.isValid, "Invalid Colours configuration")
        self.config = config
        colours = config.colours
        players = Array(repeating: ColoursPlayerState(roundScores: Array(repeating: 0, count: config.rounds)),
                        count: playerCount)
    }

    public var playerCount: Int { players.count }

    /// The colour of the current round (the last round after the end).
    public var colour: BoardColour { colours[min(round, config.rounds - 1)] }

    public var nextPosition: DartPosition? {
        guard !isOver else { return nil }
        return DartPosition(playerIndex: currentPlayerIndex, setIndex: 0, legIndex: 0, visitIndex: round,
                            dartInVisit: currentVisit.count)
    }

    /// The points of a segment: the face value if the segment has the colour, else 0.
    public static func points(of segment: Segment, colour: BoardColour) -> Int {
        BoardColour(of: segment) == colour ? segment.score : 0
    }

    /// The numbers 1–20 with an area of the colour: the dark or white singles, or the numbers with red or green rings.
    public static func numbers(with colour: BoardColour) -> [Int] {
        let dark = colour == .dark || colour == .red
        return (1...20).filter { BoardColour.darkNumbers.contains($0) == dark }
    }

    @discardableResult
    public mutating func play(_ segment: Segment) -> GameDartOutcome? {
        guard let position = nextPosition, segment.isValid else { return nil }
        let p = currentPlayerIndex
        dartCount += 1
        currentVisit.append(segment)
        players[p].darts += 1
        let points = Self.points(of: segment, colour: colour)
        players[p].roundScores[round] += points
        players[p].total += points
        currentVisit.points += points
        if currentVisit.isComplete { endVisit() }
        return GameDartOutcome(position: position, points: points, event: lastDartDecidedPlace ? .gameWon : .scored)
    }

    private mutating func endVisit() {
        players[currentPlayerIndex].lastVisit = currentVisit
        currentVisit = Visit()
        let current = currentPlayerIndex
        let next = (current + 1) % players.count
        currentPlayerIndex = next
        guard next <= current else { return }
        round += 1
        guard round >= config.rounds else { return }
        // The last round ended: all players get places by total.
        var remaining = Array(players.indices)
        while !remaining.isEmpty {
            let best = remaining.map { players[$0].total }.max() ?? 0
            let group = remaining.filter { players[$0].total == best }
            placements.append(group)
            remaining.removeAll { group.contains($0) }
        }
        dartCountAtLastPlacement = dartCount
        isOver = true
    }
}
