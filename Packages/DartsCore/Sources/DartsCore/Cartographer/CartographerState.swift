/// The configuration of a Dart Cartographer game. The game has no options: the number of players sets the chain.
public struct CartographerConfig: GameConfig {
    public init() {}

    public var isValid: Bool { true }
}

/// The state of a Dart Cartographer game.
///
/// Rules:
/// - The wedges are the numbers 1 to 20 in board order (`DartboardLayout.order`). The order wraps: 5 is next to 20.
/// - A dart in a free wedge gives the player marks: a single 1, a double 2, a triple 3. Each player has their own
///   marks. The first player with 2 marks on a wedge claims it. A claimed wedge stays with its owner, and darts in it
///   do nothing. The bull does nothing.
/// - The first player with a chain of neighbouring wedges wins: 4 wedges with 2 players, 3 wedges with 3 or more.
///   The game ends at once.
/// - When no player can make a chain (each run of free and own wedges is too short), the game ends. Then the players
///   place by the longest chain, then by the number of wedges. Equal players share a place.
/// - The other players place by the longest chain, then by the number of wedges. There is no play on.
public struct CartographerState: DartGame {
    public static let modeID = "cartographer"
    public static let playerCountRange = 2...8
    /// The marks that claim a wedge.
    public static let marksToClaim = 2

    public let config: CartographerConfig
    /// The owner of each wedge, by number (index 1...20; index 0 is not used).
    public private(set) var owners: [Int?] = Array(repeating: nil, count: 21)
    /// The marks of each player on each wedge, by number (index 1...20).
    public private(set) var marks: [[Int]]
    public private(set) var currentPlayerIndex = 0
    public private(set) var currentVisit = Visit()
    /// The current round, starting at 0.
    public private(set) var round = 0
    public private(set) var dartCount = 0
    public private(set) var placements: [[Int]] = []
    public private(set) var isOver = false
    public private(set) var dartCountAtLastPlacement: Int?
    /// The wedge that the last dart claimed, or `nil`.
    public private(set) var lastClaimedNumber: Int?
    /// The last completed visit of each player.
    public private(set) var lastVisits: [Visit?]

    public init(config: CartographerConfig, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "Dart Cartographer needs 2 to 8 players")
        self.config = config
        marks = Array(repeating: Array(repeating: 0, count: 21), count: playerCount)
        lastVisits = Array(repeating: nil, count: playerCount)
    }

    public var playerCount: Int { marks.count }

    /// The chain that wins: 4 neighbouring wedges with 2 players, 3 with 3 or more players.
    public var chainToWin: Int { Self.chainToWin(playerCount: playerCount) }

    public static func chainToWin(playerCount: Int) -> Int { playerCount == 2 ? 4 : 3 }

    public var nextPosition: DartPosition? {
        guard !isOver else { return nil }
        return DartPosition(playerIndex: currentPlayerIndex, setIndex: 0, legIndex: 0, visitIndex: round,
                            dartInVisit: currentVisit.count)
    }

    /// The wedges of a player in board order.
    public func wedges(of player: Int) -> [Int] { DartboardLayout.order.filter { owners[$0] == player } }

    /// The longest chain of neighbouring wedges of a player (20 when the player owns all wedges).
    public func longestChain(of player: Int) -> Int {
        let order = DartboardLayout.order
        guard order.contains(where: { owners[$0] != player }) else { return order.count }
        var best = 0
        var run = 0
        // Two times around the board, so that a chain over 20–5 counts.
        for i in 0..<(order.count * 2) {
            run = owners[order[i % order.count]] == player ? run + 1 : 0
            best = max(best, run)
        }
        return min(best, order.count)
    }

    /// True if the player can still make a winning chain: a run of free and own wedges of `chainToWin` exists.
    public func canStillConnect(_ player: Int) -> Bool {
        let order = DartboardLayout.order
        return order.indices.contains { start in
            (0..<chainToWin).allSatisfy { k in
                let owner = owners[order[(start + k) % order.count]]
                return owner == nil || owner == player
            }
        }
    }

    /// The marks that a segment gives on its wedge: single 1, double 2, triple 3; 0 for the bull and a miss.
    public static func marks(of segment: Segment) -> (number: Int, marks: Int)? {
        guard let number = segment.number, (1...20).contains(number) else { return nil }
        return (number, segment.multiplier)
    }

    @discardableResult
    public mutating func play(_ segment: Segment) -> GameDartOutcome? {
        guard let position = nextPosition, segment.isValid else { return nil }
        let p = currentPlayerIndex
        dartCount += 1
        currentVisit.append(segment)
        lastClaimedNumber = nil
        var added = 0
        var event = GameEvent.scored
        if let hit = Self.marks(of: segment), owners[hit.number] == nil {
            added = hit.marks
            marks[p][hit.number] += added
            if marks[p][hit.number] >= Self.marksToClaim {
                owners[hit.number] = p
                lastClaimedNumber = hit.number
                event = .claimed
                if longestChain(of: p) >= chainToWin {
                    finish(winner: p)
                } else if !players.contains(where: { canStillConnect($0) }) {
                    finish(winner: nil)
                }
            }
        }
        currentVisit.points += added
        if isOver {
            lastVisits[p] = currentVisit
            event = .gameWon
        } else if currentVisit.isComplete {
            endVisit()
        }
        return GameDartOutcome(position: position, points: added, event: event)
    }

    private var players: Range<Int> { marks.indices }

    private mutating func endVisit() {
        lastVisits[currentPlayerIndex] = currentVisit
        currentVisit = Visit()
        let next = (currentPlayerIndex + 1) % playerCount
        if next == 0 { round += 1 }
        currentPlayerIndex = next
    }

    /// Ends the game: the winner first (if any), then the others by the longest chain, then by wedges.
    private mutating func finish(winner: Int?) {
        if let winner { placements.append([winner]) }
        var remaining = players.filter { $0 != winner }
        func key(_ i: Int) -> [Int] { [longestChain(of: i), wedges(of: i).count] }
        while !remaining.isEmpty {
            let best = remaining.map(key).max { $0.lexicographicallyPrecedes($1) }!
            let group = remaining.filter { key($0) == best }
            placements.append(group)
            remaining.removeAll { group.contains($0) }
        }
        dartCountAtLastPlacement = dartCount
        isOver = true
    }
}
