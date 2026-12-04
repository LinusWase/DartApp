/// The configuration of a Cricket game.
public struct CricketConfig: GameConfig {
    /// The permitted round limits.
    public static let roundLimitRange = 5...99

    /// Cut-throat: extra marks give points to the opponents who have the number open. The lowest score wins.
    public var cutThroat: Bool
    /// The number of rounds, or `nil` for no limit. At the limit, the game ends after the round.
    public var roundLimit: Int?

    public init(cutThroat: Bool = false, roundLimit: Int? = 20) {
        self.cutThroat = cutThroat
        self.roundLimit = roundLimit
    }

    public var isValid: Bool { roundLimit.map(Self.roundLimitRange.contains) ?? true }

    private enum CodingKeys: String, CodingKey { case cutThroat, roundLimit }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        cutThroat = try container.decode(Bool.self, forKey: .cutThroat)
        roundLimit = try container.decodeIfPresent(Int.self, forKey: .roundLimit)
        guard isValid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid Cricket configuration"))
        }
    }
}

/// The Cricket targets in display order: 20, 19, 18, 17, 16, 15, Bull (25).
public enum CricketTarget {
    public static let numbers = [20, 19, 18, 17, 16, 15, 25]

    /// The index in `numbers` of the segment's number, or `nil` if the segment is not a target.
    public static func index(of segment: Segment) -> Int? {
        guard let number = segment.number else { return nil }
        return numbers.firstIndex(of: number)
    }

    /// The marks of a segment: single and outer bull 1, double and bull 2, triple 3. 0 for other numbers.
    public static func marks(of segment: Segment) -> Int {
        index(of: segment) == nil ? 0 : segment.multiplier
    }
}

/// The state of one player in Cricket.
public struct CricketPlayerState: Hashable, Sendable {
    /// The marks on each target (0...3), in the order of `CricketTarget.numbers`.
    public internal(set) var marks = [Int](repeating: 0, count: 7)
    public internal(set) var points = 0
    /// All marks on targets, extra marks included.
    public internal(set) var totalMarks = 0
    public internal(set) var darts = 0
    public internal(set) var lastVisit: Visit?

    /// The marks on the board, at most 3 for each target.
    public var closingMarks: Int { marks.reduce(0, +) }
    public var hasClosedAll: Bool { marks.allSatisfy { $0 >= 3 } }

    /// MPR of the game = all marks ÷ darts × 3 (extra marks count), or `nil` before the first dart.
    public var marksPerRound: Double? { darts == 0 ? nil : Double(totalMarks) / Double(darts) * 3 }
}

/// The state of a Cricket game.
///
/// Rules:
/// - Targets 15–20 and Bull. Single (and outer bull) 1 mark, double (and bull) 2, triple 3.
/// - Three marks close a number. Extra marks score the number's value (Bull 25) only while at least one
///   opponent has the number open. Cut-throat: the points go to each opponent with the number open.
/// - Win: all seven closed and points ≥ each opponent without a place (cut-throat: ≤). The game checks
///   all players after each dart, because in cut-throat another player's dart can make a player the lowest.
/// - Round limit: after the last round, the remaining players get their places by points (highest,
///   cut-throat lowest), then by the most marks on the board. Equal players share a place.
/// - Play on for places: players with a place throw no more darts. The others continue.
public struct CricketState: DartGame {
    public static let modeID = "cricket"
    public static let playerCountRange = 1...8

    public let config: CricketConfig
    public private(set) var players: [CricketPlayerState]
    public private(set) var currentPlayerIndex = 0
    public private(set) var currentVisit = Visit()
    /// The current round, starting at 0.
    public private(set) var round = 0
    public private(set) var dartCount = 0
    public private(set) var placements: [[Int]] = []
    public private(set) var isOver = false
    public private(set) var dartCountAtLastPlacement: Int?

    public init(config: CricketConfig, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "Cricket needs 1 to 8 players")
        precondition(config.isValid, "Invalid Cricket configuration")
        self.config = config
        players = Array(repeating: CricketPlayerState(), count: playerCount)
    }

    public var playerCount: Int { players.count }

    public var nextPosition: DartPosition? {
        guard !isOver else { return nil }
        return DartPosition(playerIndex: currentPlayerIndex, setIndex: 0, legIndex: 0, visitIndex: round,
                            dartInVisit: currentVisit.count)
    }

    /// True if all players closed the target (index in `CricketTarget.numbers`). A dead target scores nothing.
    public func isDead(target: Int) -> Bool { players.allSatisfy { $0.marks[target] >= 3 } }

    private var activeIndices: [Int] { players.indices.filter { !hasPlace($0) } }

    @discardableResult
    public mutating func play(_ segment: Segment) -> GameDartOutcome? {
        guard let position = nextPosition, segment.isValid else { return nil }
        let p = currentPlayerIndex
        let hadWinner = isFinished
        dartCount += 1
        currentVisit.append(segment)
        players[p].darts += 1

        var points = 0
        if let target = CricketTarget.index(of: segment) {
            let hit = segment.multiplier
            let closing = min(hit, max(0, 3 - players[p].marks[target]))
            let extra = hit - closing
            players[p].marks[target] += closing
            players[p].totalMarks += hit
            if extra > 0 {
                let value = CricketTarget.numbers[target] * extra
                let open = players.indices.filter { $0 != p && players[$0].marks[target] < 3 }
                if config.cutThroat {
                    for o in open { players[o].points += value }
                } else if !open.isEmpty {
                    players[p].points += value
                    points = value
                }
            }
        }
        currentVisit.points += points

        placeWinners()
        if isOver || hasPlace(p) || currentVisit.isComplete {
            endVisit()
        }
        let event: GameEvent = lastDartDecidedPlace ? (hadWinner ? .placed : .gameWon) : .scored
        return GameDartOutcome(position: position, points: points, event: event)
    }

    /// Gives places to all players who meet the win condition, until no more do.
    private mutating func placeWinners() {
        while !isOver {
            let eligible = activeIndices.filter(hasWon)
            guard !eligible.isEmpty else { break }
            addPlacement(eligible)
        }
    }

    private func hasWon(_ p: Int) -> Bool {
        guard players[p].hasClosedAll else { return false }
        let mine = players[p].points
        return activeIndices.allSatisfy { o in
            o == p || (config.cutThroat ? mine <= players[o].points : mine >= players[o].points)
        }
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
        if let limit = config.roundLimit, round >= limit { finishAtRoundLimit() }
    }

    private mutating func finishAtRoundLimit() {
        func better(_ a: CricketPlayerState, _ b: CricketPlayerState) -> Bool {
            if a.points != b.points { return config.cutThroat ? a.points < b.points : a.points > b.points }
            return a.closingMarks > b.closingMarks
        }
        var remaining = activeIndices
        while !remaining.isEmpty, !isOver {
            let best = remaining.filter { i in !remaining.contains { better(players[$0], players[i]) } }
            addPlacement(best)
            remaining = activeIndices
        }
        isOver = true
    }
}
