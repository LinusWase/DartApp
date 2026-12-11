/// The configuration of a Showdown game (Around the Board: Showdown).
public struct ShowdownConfig: GameConfig {
    /// The permitted seeds of the twist draw (a JSON number keeps them exact).
    public static let seedRange = 0...Int(UInt32.max)
    /// The twists of the draw, in draw order. The draw uses the index in this list: never change it.
    public static let twists: [KlockanConfig.Variant] = [.standard, .skip, .doublesOnly, .triplesOnly]

    /// The seed of the twist draw. The app makes a random seed when the game starts.
    public var seed: Int

    public init(seed: Int = 0) {
        self.seed = seed
    }

    /// A configuration with a random seed.
    public static func random() -> ShowdownConfig {
        ShowdownConfig(seed: Int.random(in: seedRange))
    }

    public var isValid: Bool { Self.seedRange.contains(seed) }

    /// The twist of a round (0 for the first round). The same seed always gives the same twists, so that a replay
    /// gives the same game. Round `r` uses value `r + 1` of `SeededRandom(seed:)`, `% 4`, as an index into `twists`.
    /// Never change this.
    public func twist(round: Int) -> KlockanConfig.Variant {
        // `SeededRandom` adds this constant to its state before each value, so this is value `round + 1`.
        var random = SeededRandom(seed: UInt64(seed) &+ UInt64(round) &* 0x9E37_79B9_7F4A_7C15)
        return Self.twists[Int(random.next() % 4)]
    }

    private enum CodingKeys: String, CodingKey { case seed }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        seed = try container.decode(Int.self, forKey: .seed)
        guard isValid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid Showdown configuration"))
        }
    }
}

/// The state of a Showdown game: Klockan with a twist in each round.
///
/// Rules:
/// - Hit 1 to 20 in sequence, then Bull (the outer bull or the bull) to finish.
/// - Each round has a twist from the draw, for all players: Standard (single, double and triple are one hit),
///   Skip (a double advances 2 targets, a triple 3), Doubles only or Triples only. The Bull target accepts
///   the outer bull and the bull in all twists.
/// - The other rules are the Klockan rules (`KlockanState`): equal turns, shared places, play on for places.
public struct ShowdownState: DartGame {
    public static let modeID = "showdown"
    public static let playerCountRange = 1...8

    public let config: ShowdownConfig
    /// The Klockan engine. Its variant is the twist of the current round.
    private var klockan: KlockanState
    /// For each player, the hits of the last completed visit (true when the dart hit the target of that moment).
    public private(set) var lastVisitHits: [[Bool]]
    /// The hits of the current visit.
    public private(set) var currentVisitHits: [Bool] = []

    public init(config: ShowdownConfig, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "Showdown needs 1 to 8 players")
        precondition(config.isValid, "Invalid Showdown configuration")
        self.config = config
        klockan = KlockanState(config: KlockanConfig(variant: config.twist(round: 0)), playerCount: playerCount)
        lastVisitHits = Array(repeating: [], count: playerCount)
    }

    public var players: [KlockanPlayerState] { klockan.players }
    public var playerCount: Int { klockan.playerCount }
    public var currentPlayerIndex: Int { klockan.currentPlayerIndex }
    public var currentVisit: Visit { klockan.currentVisit }
    /// The current round, starting at 0.
    public var round: Int { klockan.round }
    public var dartCount: Int { klockan.dartCount }
    public var nextPosition: DartPosition? { klockan.nextPosition }
    public var placements: [[Int]] { klockan.placements }
    public var isOver: Bool { klockan.isOver }
    public var dartCountAtLastPlacement: Int? { klockan.dartCountAtLastPlacement }

    /// The twist of the current round.
    public var twist: KlockanConfig.Variant { klockan.config.variant }

    /// The Klockan configuration of the current round, for the targets of the statistics.
    public var roundConfig: KlockanConfig { klockan.config }

    @discardableResult
    public mutating func play(_ segment: Segment) -> GameDartOutcome? {
        let p = klockan.currentPlayerIndex
        let round = klockan.round
        guard let outcome = klockan.play(segment) else { return nil }
        currentVisitHits.append(outcome.points > 0)
        if klockan.currentVisit.count == 0 {
            lastVisitHits[p] = currentVisitHits
            currentVisitHits = []
        }
        if klockan.round != round { klockan.config.variant = config.twist(round: klockan.round) }
        return outcome
    }
}
