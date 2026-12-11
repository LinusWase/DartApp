/// The configuration of The Heist.
public struct HeistConfig: GameConfig {
    /// The permitted numbers of locks.
    public static let lockRange = 3...10
    /// The permitted alarm limits: the darts without a mark that set off the alarm.
    public static let alarmRange = 10...60
    /// The permitted seeds of the lock draw (a JSON number keeps them exact).
    public static let seedRange = 0...Int(UInt32.max)

    public var locks: Int
    /// The darts without a mark on the current lock that set off the alarm.
    public var alarm: Int
    /// The seed of the lock draw. The app makes a random seed when the game starts.
    public var seed: Int

    public init(locks: Int = 5, alarm: Int = 25, seed: Int = 0) {
        self.locks = locks
        self.alarm = alarm
        self.seed = seed
    }

    /// A configuration with a random seed.
    public static func random(locks: Int, alarm: Int) -> HeistConfig {
        HeistConfig(locks: locks, alarm: alarm, seed: Int.random(in: seedRange))
    }

    public var isValid: Bool {
        Self.lockRange.contains(locks) && Self.alarmRange.contains(alarm) && Self.seedRange.contains(seed)
    }

    /// The target of each lock: 1...20, or 25 for the bull. The same seed always gives the same locks.
    /// Each lock takes the next value of `SeededRandom(seed:)` `% 21` (0...19 are the numbers 1...20, 20 is the bull);
    /// a value with the same target as the lock before is skipped. Never change this.
    public var targets: [Int] {
        var random = SeededRandom(seed: UInt64(seed))
        var targets: [Int] = []
        while targets.count < locks {
            let value = Int(random.next() % 21)
            let target = value == 20 ? 25 : value + 1
            if target != targets.last { targets.append(target) }
        }
        return targets
    }

    private enum CodingKeys: String, CodingKey { case locks, alarm, seed }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        locks = try container.decode(Int.self, forKey: .locks)
        alarm = try container.decode(Int.self, forKey: .alarm)
        seed = try container.decode(Int.self, forKey: .seed)
        guard isValid else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid Heist configuration"))
        }
    }
}

/// The state of The Heist, a co-operative game.
///
/// Rules:
/// - The vault has locks. Each lock is a target from the draw: a number 1 to 20 or the bull. The team opens the
///   locks in sequence.
/// - A dart in the target of the current lock gives marks: a single 1, a double 2, a triple 3; the outer bull 1 and
///   the bull 2. 3 marks open the lock. Extra marks are lost. The marks stay on the lock for the next player.
/// - Each dart that gives no mark adds 1 to the alarm.
/// - The team wins when all locks are open: all players share 1st place. When the alarm reaches its limit, the
///   team loses: the game ends without a place.
/// - The players throw in turn, one visit each.
public struct HeistState: DartGame {
    public static let modeID = "heist"
    public static let playerCountRange = 1...8
    /// The marks that open a lock.
    public static let marksToOpen = 3

    public let config: HeistConfig
    /// The target of each lock (`config.targets`): 1...20, or 25 for the bull.
    public let targets: [Int]
    /// The darts of each player.
    public private(set) var darts: [Int]
    /// The last completed visit of each player.
    public private(set) var lastVisits: [Visit?]
    /// For each player, the darts of the last completed visit that gave a mark.
    public private(set) var lastVisitHits: [[Bool]]
    /// For each dart of the current visit, true when it gave a mark.
    public private(set) var currentVisitHits: [Bool] = []
    public private(set) var currentPlayerIndex = 0
    public private(set) var currentVisit = Visit()
    /// The current round, starting at 0.
    public private(set) var round = 0
    /// The index of the current lock. Equal to the number of locks when the vault is open.
    public private(set) var lockIndex = 0
    /// The marks on the current lock (0...2).
    public private(set) var lockMarks = 0
    /// The darts without a mark so far.
    public private(set) var alarm = 0
    public private(set) var dartCount = 0
    public private(set) var placements: [[Int]] = []
    public private(set) var isOver = false
    public private(set) var dartCountAtLastPlacement: Int?
    /// The lock that the last dart opened (its index), or `nil`.
    public private(set) var lastOpenedLock: Int?

    public init(config: HeistConfig, playerCount: Int) {
        precondition(Self.playerCountRange.contains(playerCount), "The Heist needs 1 to 8 players")
        precondition(config.isValid, "Invalid Heist configuration")
        self.config = config
        targets = config.targets
        darts = Array(repeating: 0, count: playerCount)
        lastVisits = Array(repeating: nil, count: playerCount)
        lastVisitHits = Array(repeating: [], count: playerCount)
    }

    public var playerCount: Int { darts.count }

    /// True when all locks are open: the team won.
    public var isCracked: Bool { lockIndex >= targets.count }

    /// The target of the current lock, or `nil` when the vault is open.
    public var currentTarget: Int? { isCracked ? nil : targets[lockIndex] }

    /// The darts without a mark that the team can still throw before the alarm goes off.
    public var alarmLeft: Int { max(0, config.alarm - alarm) }

    public var nextPosition: DartPosition? {
        guard !isOver else { return nil }
        return DartPosition(playerIndex: currentPlayerIndex, setIndex: 0, legIndex: 0, visitIndex: round,
                            dartInVisit: currentVisit.count)
    }

    /// The marks that `segment` gives on a lock with `target` (1...20, or 25 for the bull).
    public static func marks(of segment: Segment, target: Int) -> Int {
        if target == 25 {
            return segment == .bull ? 2 : segment == .outerBull ? 1 : 0
        }
        return segment.number == target ? segment.multiplier : 0
    }

    @discardableResult
    public mutating func play(_ segment: Segment) -> GameDartOutcome? {
        guard let position = nextPosition, let target = currentTarget, segment.isValid else { return nil }
        let p = currentPlayerIndex
        dartCount += 1
        darts[p] += 1
        currentVisit.append(segment)
        lastOpenedLock = nil
        var event = GameEvent.scored
        let marks = Self.marks(of: segment, target: target)
        currentVisitHits.append(marks > 0)
        if marks > 0 {
            currentVisit.points += marks
            lockMarks += marks
            if lockMarks >= Self.marksToOpen {
                lastOpenedLock = lockIndex
                lockIndex += 1
                lockMarks = 0
                event = .claimed
                if isCracked { end(cracked: true) }
            }
        } else {
            alarm += 1
            if alarm >= config.alarm { end(cracked: false) }
        }
        if isOver {
            event = .gameWon
            endVisit()
        } else if currentVisit.isComplete {
            endVisit()
        }
        return GameDartOutcome(position: position, points: marks, event: event)
    }

    private mutating func endVisit() {
        lastVisits[currentPlayerIndex] = currentVisit
        lastVisitHits[currentPlayerIndex] = currentVisitHits
        currentVisit = Visit()
        currentVisitHits = []
        guard !isOver else { return }
        let next = (currentPlayerIndex + 1) % playerCount
        if next == 0 { round += 1 }
        currentPlayerIndex = next
    }

    /// Ends the game. A cracked vault gives all players 1st place; the alarm gives no place.
    private mutating func end(cracked: Bool) {
        if cracked { placements = [Array(darts.indices)] }
        dartCountAtLastPlacement = dartCount
        isOver = true
    }
}
