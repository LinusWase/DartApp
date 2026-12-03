/// The variant of Treben. The raw value is stored; do not change it.
public enum TrebenVariant: String, Hashable, Sendable, Codable, CaseIterable {
    /// Lose a life when a visit does not beat the score. The last player with lives wins.
    case lives
    /// King of the Hill (C3): no lives. A visit that beats the score wins a point. The first to the points target
    /// wins at the end of the round.
    case kingOfTheHill
}

/// The configuration of a Treben game.
public struct TrebenConfig: GameConfig {
    /// The permitted numbers of lives for each player.
    public static let livesRange = 1...9
    /// The permitted points targets of King of the Hill.
    public static let pointsRange = 1...20

    /// The lives of each player at the start (variant `lives`).
    public var lives: Int
    /// If true, an equal score is enough when the score to beat is 100 or more (Swedish rules).
    /// If false, a player must always score more.
    public var equalIsEnoughFrom100: Bool
    public var variant: TrebenVariant
    /// The points that win King of the Hill.
    public var pointsToWin: Int

    public init(lives: Int = 3, equalIsEnoughFrom100: Bool = true, variant: TrebenVariant = .lives, pointsToWin: Int = 5) {
        self.lives = lives
        self.equalIsEnoughFrom100 = equalIsEnoughFrom100
        self.variant = variant
        self.pointsToWin = pointsToWin
    }

    public var isValid: Bool { Self.livesRange.contains(lives) && Self.pointsRange.contains(pointsToWin) }

    private enum CodingKeys: String, CodingKey { case lives, equalIsEnoughFrom100, variant, pointsToWin }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        lives = try container.decode(Int.self, forKey: .lives)
        equalIsEnoughFrom100 = try container.decode(Bool.self, forKey: .equalIsEnoughFrom100)
        // Configs from before King of the Hill have no variant.
        variant = try container.decodeIfPresent(TrebenVariant.self, forKey: .variant) ?? .lives
        pointsToWin = try container.decodeIfPresent(Int.self, forKey: .pointsToWin) ?? 5
        guard isValid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid Treben configuration"))
        }
    }
}

/// The result of a complete Treben visit.
public enum TrebenVisitResult: Hashable, Sendable {
    /// The first visit of the game. It sets the score to beat and cannot lose a life.
    case setTarget
    /// The visit beat the score to beat (or was equal, when equal is enough).
    case beat
    /// The visit did not beat the score. The player lost a life.
    case lostLife
    /// King of the Hill: the visit did not beat the score. The player loses nothing.
    case notBeaten
}

/// The state of one player in Treben.
public struct TrebenPlayerState: Hashable, Sendable {
    public internal(set) var lives: Int
    public internal(set) var darts = 0
    public internal(set) var lastVisit: Visit?
    /// The result of the last complete visit, or `nil` before the first one.
    public internal(set) var lastResult: TrebenVisitResult?
    /// King of the Hill: the points (visits that beat the score).
    public internal(set) var points = 0
    /// King of the Hill: the visits in sequence that beat the score, up to the last visit.
    public internal(set) var streak = 0
    /// King of the Hill: the longest streak of the game.
    public internal(set) var bestStreak = 0

    /// True when the player has no lives left.
    public var isOut: Bool { lives == 0 }
}

/// The state of a Treben game ("Legs" or "Beat the Score" in English).
///
/// Rules (Swedish rules):
/// - Each player starts with `config.lives` lives. Each visit has 3 darts and scores the face values.
/// - The first visit of the game sets the score to beat. It cannot lose a life.
/// - Each later visit must score more than the visit just before it. When `equalIsEnoughFrom100`
///   is on and the score to beat is 100 or more, an equal score is enough.
/// - A visit that does not beat the score loses a life. Its score is the next score to beat all the same.
/// - A player with no lives is out, and the turn skips the player. The last player with lives wins.
///   The other places go in the reverse order of the knock-outs.
///
/// King of the Hill (`TrebenVariant.kingOfTheHill`, SPEC §6.5):
/// - No lives. A visit that beats the score to beat (the same rule, also "equal is enough") wins 1 point, and the
///   player becomes the king. A visit that does not beat it wins nothing. Each visit is the next score to beat.
/// - When a player has `pointsToWin` points, the round ends (so that all players have the same visits). Then the
///   players place by points; equal points share a place.
public struct TrebenState: DartGame {
    public static let modeID = "treben"
    public static let playerCountRange = 2...8

    public let config: TrebenConfig
    public private(set) var players: [TrebenPlayerState]
    public private(set) var currentPlayerIndex = 0
    public private(set) var currentVisit = Visit()
    /// The current round, starting at 0. A round ends when the turn goes back to the start of the throw order.
    public private(set) var round = 0
    public private(set) var dartCount = 0
    public private(set) var placements: [[Int]] = []
    public private(set) var isOver = false
    public private(set) var dartCountAtLastPlacement: Int?
    /// The score that the current visit must beat, or `nil` before the first complete visit.
    public private(set) var scoreToBeat: Int?
    /// The players who are out, in the sequence of the knock-outs.
    public private(set) var knockedOut: [Int] = []
    /// King of the Hill: the player who beat the score last, or `nil`.
    public private(set) var king: Int?

    /// King of the Hill: the players with the most points (more than 0), or empty.
    public var leaders: [Int] {
        guard let top = players.map(\.points).max(), top > 0 else { return [] }
        return players.indices.filter { players[$0].points == top }
    }

    public init(config: TrebenConfig, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "Treben needs 2 to 8 players")
        precondition(config.isValid, "Invalid Treben configuration")
        self.config = config
        players = Array(repeating: TrebenPlayerState(lives: config.lives), count: playerCount)
    }

    public var playerCount: Int { players.count }

    /// True when an equal score is enough to keep the life against `score`.
    public func equalIsEnough(against score: Int) -> Bool {
        config.equalIsEnoughFrom100 && score >= 100
    }

    /// True when a visit total of `total` keeps the life against the current score to beat.
    public func keepsLife(with total: Int) -> Bool {
        guard let target = scoreToBeat else { return true }
        return total > target || (total == target && equalIsEnough(against: target))
    }

    public var nextPosition: DartPosition? {
        guard !isOver else { return nil }
        return DartPosition(playerIndex: currentPlayerIndex, setIndex: 0, legIndex: 0, visitIndex: round,
                            dartInVisit: currentVisit.count)
    }

    @discardableResult
    public mutating func play(_ segment: Segment) -> GameDartOutcome? {
        guard let position = nextPosition, segment.isValid else { return nil }
        let p = currentPlayerIndex
        dartCount += 1
        currentVisit.append(segment)
        currentVisit.points += segment.score
        players[p].darts += 1
        var event = GameEvent.scored
        if currentVisit.isComplete { event = endVisit() }
        return GameDartOutcome(position: position, points: segment.score, event: event)
    }

    private mutating func endVisit() -> GameEvent {
        if config.variant == .kingOfTheHill { return endHillVisit() }
        let p = currentPlayerIndex
        let total = currentVisit.points
        var event = GameEvent.scored
        if scoreToBeat == nil {
            players[p].lastResult = .setTarget
        } else if keepsLife(with: total) {
            players[p].lastResult = .beat
        } else {
            players[p].lastResult = .lostLife
            players[p].lives -= 1
            event = .lifeLost
            if players[p].lives == 0 {
                knockedOut.append(p)
                event = .knockedOut
            }
        }
        scoreToBeat = total
        players[p].lastVisit = currentVisit
        currentVisit = Visit()

        let alive = players.indices.filter { !players[$0].isOut }
        if alive.count <= 1 {
            placements = alive.map { [$0] } + knockedOut.reversed().map { [$0] }
            dartCountAtLastPlacement = dartCount
            isOver = true
            return .gameWon
        }
        let n = players.count
        var next = (p + 1) % n
        while players[next].isOut { next = (next + 1) % n }
        if next <= p { round += 1 }
        currentPlayerIndex = next
        return event
    }

    private mutating func endHillVisit() -> GameEvent {
        let p = currentPlayerIndex
        let total = currentVisit.points
        var event = GameEvent.scored
        if scoreToBeat == nil {
            players[p].lastResult = .setTarget
        } else if keepsLife(with: total) {
            players[p].lastResult = .beat
            players[p].points += 1
            players[p].streak += 1
            players[p].bestStreak = max(players[p].bestStreak, players[p].streak)
            king = p
            event = .pointScored
        } else {
            players[p].lastResult = .notBeaten
            players[p].streak = 0
        }
        scoreToBeat = total
        players[p].lastVisit = currentVisit
        currentVisit = Visit()

        let next = (p + 1) % players.count
        let roundEnds = next == 0
        if roundEnds, players.contains(where: { $0.points >= config.pointsToWin }) {
            let byPoints = Dictionary(grouping: players.indices, by: { players[$0].points })
            placements = byPoints.keys.sorted(by: >).map { byPoints[$0]! }
            dartCountAtLastPlacement = dartCount
            isOver = true
            return .gameWon
        }
        if roundEnds { round += 1 }
        currentPlayerIndex = next
        return event
    }
}
