/// The configuration of Double or Nothing.
public struct DoubleOrNothingConfig: GameConfig {
    /// The permitted numbers of rounds.
    public static let roundRange = 1...20

    public var rounds: Int

    public init(rounds: Int = 5) {
        self.rounds = rounds
    }

    public var isValid: Bool { Self.roundRange.contains(rounds) }

    private enum CodingKeys: String, CodingKey { case rounds }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rounds = try container.decode(Int.self, forKey: .rounds)
        guard isValid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                   debugDescription: "Invalid Double or Nothing configuration"))
        }
    }
}

/// The state of one player in Double or Nothing.
public struct DoubleOrNothingPlayerState: Hashable, Sendable {
    /// The banked points of each round (0 when the pot was lost).
    public internal(set) var roundScores: [Int]
    public internal(set) var total = 0
    public internal(set) var darts = 0
    /// The last completed visit. `points` is the banked pot, `isBust` is true when the pot was lost.
    public internal(set) var lastVisit: Visit?
    /// The visits that banked a pot (with Bank or after 3 darts).
    public internal(set) var banks = 0
    /// The darts at a double to double the pot (dart 2 and 3 of a visit), and the darts of them that hit.
    public internal(set) var riskDarts = 0
    public internal(set) var riskHits = 0
    /// The highest banked pot.
    public internal(set) var bestBank = 0
}

/// The state of a Double or Nothing game.
///
/// Rules:
/// - Each round, each player throws one visit. Dart 1 starts the pot with its face value. A dart 1 that scores 0
///   ends the visit.
/// - Before dart 2 and dart 3, the player can bank (`bank()`): the visit ends and the pot goes onto the total.
/// - A dart after dart 1 that hits a double or the bull doubles the pot. Any other dart loses the pot (0 for the
///   round) and ends the visit.
/// - When dart 3 doubles the pot, the pot banks automatically.
/// - After the last round, the players get their places by total. Equal totals share a place.
///
/// The bank is not a dart. The app stores it with the dart before it (`DartThrow.bankedAfter`), and the replay
/// calls `bank()` after that dart.
public struct DoubleOrNothingState: DartGame {
    public static let modeID = "doubleOrNothing"
    public static let playerCountRange = 1...8

    public let config: DoubleOrNothingConfig
    public private(set) var players: [DoubleOrNothingPlayerState]
    public private(set) var currentPlayerIndex = 0
    /// The visit in progress. `points` is the pot.
    public private(set) var currentVisit = Visit()
    /// The current round, starting at 0.
    public private(set) var round = 0
    public private(set) var dartCount = 0
    public private(set) var placements: [[Int]] = []
    public private(set) var isOver = false
    public private(set) var dartCountAtLastPlacement: Int?
    /// The points that the last action banked (a bank, or dart 3), or `nil`.
    public private(set) var lastBanked: Int?

    public init(config: DoubleOrNothingConfig, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "Double or Nothing needs 1 to 8 players")
        precondition(config.isValid, "Invalid Double or Nothing configuration")
        self.config = config
        players = Array(repeating: DoubleOrNothingPlayerState(roundScores: Array(repeating: 0, count: config.rounds)),
                        count: playerCount)
    }

    public var playerCount: Int { players.count }

    /// The pot of the visit in progress.
    public var pot: Int { currentVisit.points }

    /// The pot after the next dart, if it hits a double.
    public var potIfDoubled: Int { pot * 2 }

    public var nextPosition: DartPosition? {
        guard !isOver else { return nil }
        return DartPosition(playerIndex: currentPlayerIndex, setIndex: 0, legIndex: 0, visitIndex: round,
                            dartInVisit: currentVisit.count)
    }

    /// True after dart 1 or dart 2 with a pot: the player can bank or throw again.
    public var canBank: Bool { !isOver && pot > 0 && (1...2).contains(currentVisit.count) }

    @discardableResult
    public mutating func play(_ segment: Segment) -> GameDartOutcome? {
        guard let position = nextPosition, segment.isValid else { return nil }
        let p = currentPlayerIndex
        dartCount += 1
        players[p].darts += 1
        lastBanked = nil
        currentVisit.append(segment)
        var event = GameEvent.scored
        var points = 0
        if currentVisit.count == 1 {
            currentVisit.points = segment.score
            if segment.score == 0 { endVisit() }
        } else {
            players[p].riskDarts += 1
            if segment.isDouble {
                players[p].riskHits += 1
                currentVisit.points *= 2
                if currentVisit.isComplete {
                    points = currentVisit.points
                    keepPot()
                    event = .claimed
                }
            } else {
                currentVisit.points = 0
                currentVisit.isBust = true
                event = .bust
                endVisit()
            }
        }
        if lastDartDecidedPlace { event = .gameWon }
        return GameDartOutcome(position: position, points: points, event: event)
    }

    /// Banks the pot and ends the visit. Returns `.claimed`, or `.gameWon` when the bank ends the game.
    /// Returns `nil` and changes nothing when `canBank` is false.
    @discardableResult
    public mutating func bank() -> GameEvent? {
        guard canBank else { return nil }
        keepPot()
        return isOver ? .gameWon : .claimed
    }

    /// Adds the pot to the total of the current player and ends the visit.
    private mutating func keepPot() {
        let p = currentPlayerIndex
        let pot = currentVisit.points
        players[p].roundScores[round] = pot
        players[p].total += pot
        players[p].banks += 1
        players[p].bestBank = max(players[p].bestBank, pot)
        lastBanked = pot
        endVisit()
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
