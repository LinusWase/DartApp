/// The rule that a player must satisfy before darts score (X01).
public enum InRule: String, Hashable, Sendable, Codable, CaseIterable {
    /// All darts score.
    case straight
    /// Darts score from the first double (bull included).
    case double
    /// Darts score from the first double or triple (bull included).
    case master

    /// True if `segment` opens the scoring under this rule.
    public func opens(with segment: Segment) -> Bool {
        switch self {
        case .straight: segment.isHit
        case .double: segment.isDouble
        case .master: segment.isDouble || segment.isTriple
        }
    }
}

/// The rule for the last dart of a leg (X01).
public enum OutRule: String, Hashable, Sendable, Codable, CaseIterable {
    /// Any dart can finish.
    case straight
    /// Only a double (bull included) can finish.
    case double
    /// Only a double or a triple (bull included) can finish.
    case master

    /// True if `segment` is a correct last dart under this rule.
    public func finishes(with segment: Segment) -> Bool {
        switch self {
        case .straight: segment.isHit
        case .double: segment.isDouble
        case .master: segment.isDouble || segment.isTriple
        }
    }

    /// Below this remaining score (and above 0), the visit busts: 2 with Double Out and Master Out,
    /// because no correct dart can finish 1. 0 with Straight Out, where 1 left is permitted.
    var lowestOpenScore: Int { self == .straight ? 0 : 2 }
}

/// The number of legs or sets that a player must win.
public struct MatchTarget: Hashable, Sendable, Codable {
    public enum Kind: String, Hashable, Sendable, Codable {
        /// The first player who wins `count` wins the match.
        case firstTo
        /// The player who wins the majority of `count` wins the match. `count` must be odd.
        case bestOf
    }

    public var kind: Kind
    public var count: Int

    public init(_ kind: Kind, _ count: Int) {
        self.kind = kind
        self.count = count
    }

    public static func firstTo(_ count: Int) -> MatchTarget { MatchTarget(.firstTo, count) }
    public static func bestOf(_ count: Int) -> MatchTarget { MatchTarget(.bestOf, count) }

    /// The number of wins that a player needs. Best of N needs N / 2 + 1.
    public var winsNeeded: Int {
        switch kind {
        case .firstTo: count
        case .bestOf: count / 2 + 1
        }
    }

    /// False for a count below 1, and for an even count with Best of.
    public var isValid: Bool {
        switch kind {
        case .firstTo: count >= 1
        case .bestOf: count >= 1 && count % 2 == 1
        }
    }
}

/// The match format: legs, and optional sets of legs.
public struct MatchFormat: Hashable, Sendable, Codable {
    /// The legs target. With sets, this is the legs target in each set.
    public var legs: MatchTarget
    /// The sets target, or `nil` for a match without sets.
    public var sets: MatchTarget?

    public init(legs: MatchTarget, sets: MatchTarget? = nil) {
        self.legs = legs
        self.sets = sets
    }

    public var isValid: Bool { legs.isValid && (sets?.isValid ?? true) }
}

/// The configuration of an X01 game.
public struct X01Config: Hashable, Sendable, Codable {
    /// The start scores that the setup screen shows. A custom value is also permitted.
    public static let standardStartScores = [101, 201, 301, 401, 501, 601, 701, 801, 901]
    /// The permitted range for the start score.
    public static let startScoreRange = 2...9999

    /// The start score of the game. Without a handicap, all players start with it.
    public var startScore: Int
    public var inRule: InRule
    public var outRule: OutRule
    public var format: MatchFormat
    /// The handicap (C2): the start score of each player in throw order, or `nil` when all players
    /// start with `startScore`. The count must be the number of players.
    public var startScores: [Int]?

    public init(startScore: Int = 501, inRule: InRule = .straight, outRule: OutRule = .double,
                format: MatchFormat = MatchFormat(legs: .firstTo(1)), startScores: [Int]? = nil) {
        self.startScore = startScore
        self.inRule = inRule
        self.outRule = outRule
        self.format = format
        self.startScores = startScores
    }

    public var isValid: Bool {
        Self.startScoreRange.contains(startScore) && format.isValid
            && (startScores ?? []).allSatisfy(Self.startScoreRange.contains)
    }

    public func isValid(playerCount: Int) -> Bool {
        isValid && (startScores == nil || startScores?.count == playerCount)
    }

    /// The start score of the player at `index` in throw order.
    public func startScore(forPlayer index: Int) -> Int {
        guard let startScores, startScores.indices.contains(index) else { return startScore }
        return startScores[index]
    }

    /// True if the players start with different scores.
    public var hasHandicap: Bool { startScores.map { Set($0 + [startScore]).count > 1 } ?? false }

    private enum CodingKeys: String, CodingKey { case startScore, inRule, outRule, format, startScores }

    /// Decodes a config and rejects a config that is not valid, so that a bad stored game
    /// gives an error and not a crash.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        startScore = try container.decode(Int.self, forKey: .startScore)
        inRule = try container.decode(InRule.self, forKey: .inRule)
        outRule = try container.decode(OutRule.self, forKey: .outRule)
        format = try container.decode(MatchFormat.self, forKey: .format)
        startScores = try container.decodeIfPresent([Int].self, forKey: .startScores)
        guard isValid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid X01 configuration"))
        }
    }
}
