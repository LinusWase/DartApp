/// The position of one dart in a game. The rules engine calculates the position from the dart log.
public struct DartPosition: Hashable, Sendable, Codable {
    /// The index of the player in the game's player order.
    public var playerIndex: Int
    /// The set number, starting at 0. Always 0 in a game without sets.
    public var setIndex: Int
    /// The leg number in the current set, starting at 0.
    public var legIndex: Int
    /// The round number in the current leg, starting at 0. All players have the same value in one round.
    public var visitIndex: Int
    /// The position of the dart in the visit: 0, 1 or 2.
    public var dartInVisit: Int

    public init(playerIndex: Int, setIndex: Int, legIndex: Int, visitIndex: Int, dartInVisit: Int) {
        self.playerIndex = playerIndex
        self.setIndex = setIndex
        self.legIndex = legIndex
        self.visitIndex = visitIndex
        self.dartInVisit = dartInVisit
    }
}

/// One thrown dart and its position in the game.
public struct Dart: Hashable, Sendable, Codable {
    public var segment: Segment
    public var position: DartPosition

    public init(segment: Segment, position: DartPosition) {
        self.segment = segment
        self.position = position
    }
}

/// The darts of one visit: 0 to 3 darts. Uses no heap memory.
public struct Visit: Hashable, Sendable {
    private var first: Segment?
    private var second: Segment?
    private var third: Segment?

    /// The number of darts in the visit (0...3).
    public private(set) var count = 0
    /// The points that the visit scored under the rules of the mode. 0 for a busted visit.
    public internal(set) var points = 0
    /// True if the visit busted.
    public internal(set) var isBust = false

    public init() {}

    /// Makes a visit from up to 3 segments. The points are the face values.
    public init(_ segments: [Segment]) {
        precondition(segments.count <= 3, "A visit has at most 3 darts")
        for segment in segments { append(segment) }
        points = faceTotal
    }

    /// The dart at `index` (0...2), or `nil` if the dart is not thrown.
    public subscript(index: Int) -> Segment? {
        switch index {
        case 0: first
        case 1: second
        case 2: third
        default: nil
        }
    }

    /// The darts of the visit in throw order.
    public var segments: [Segment] { [first, second, third].compactMap { $0 } }

    /// The plain sum of the face values. Mode rules (busts, Double In) do not apply.
    public var faceTotal: Int { (first?.score ?? 0) + (second?.score ?? 0) + (third?.score ?? 0) }

    /// True when the visit has 3 darts.
    public var isComplete: Bool { count == 3 }

    mutating func append(_ segment: Segment) {
        switch count {
        case 0: first = segment
        case 1: second = segment
        case 2: third = segment
        default: preconditionFailure("A visit has at most 3 darts")
        }
        count += 1
    }
}
