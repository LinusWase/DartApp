import Foundation

/// B1: the daily challenge. The date selects one challenge of the catalog and the seed of its targets
/// (`docs/STATS_DEFINITIONS.md` §3.5). There is no server: all devices make the same challenge for a date.
public enum DailyChallenge {
    /// A challenge of the catalog. Never change an ID: the results group by ID.
    public struct Challenge: Hashable, Sendable, Identifiable {
        public var id: String
        public var title: String
        /// One sentence that tells the goal.
        public var goal: String
        var make: @Sendable (inout SeededRandom) -> (targets: [Segment], dartsPerTarget: Int)

        public static func == (lhs: Challenge, rhs: Challenge) -> Bool { lhs.id == rhs.id }
        public func hash(into hasher: inout Hasher) { hasher.combine(id) }
    }

    public static let catalog: [Challenge] = [
        Challenge(id: "doubles", title: "Doubles Tour", goal: "3 darts at each of 10 doubles.") { rng in
            (Array(rng.shuffled(Array(1...20)).prefix(10)).map(Segment.double), 3)
        },
        Challenge(id: "triples", title: "Treble Hunt", goal: "3 darts at each of 10 trebles from 10 to 20.") { rng in
            (Array(rng.shuffled(Array(10...20)).prefix(10)).map(Segment.triple), 3)
        },
        Challenge(id: "bull", title: "Bull Rush", goal: "9 darts at the outer bull, then 12 darts at the bull.") { _ in
            ([Segment](repeating: .outerBull, count: 9) + [Segment](repeating: .bull, count: 12), 1)
        },
        Challenge(id: "clock-doubles", title: "Doubles Clock", goal: "1 dart at each double from D1 to D20, then the bull.") { _ in
            ((1...20).map(Segment.double) + [.bull], 1)
        },
        Challenge(id: "big-three", title: "Big Three", goal: "9 darts each at T20, T19 and T18.") { _ in
            ([.triple(20), .triple(19), .triple(18)], 9)
        },
        Challenge(id: "mixed", title: "Mixed Bag", goal: "1 dart at each of 30 random targets.") { rng in
            ((0..<30).map { _ in rng.element(of: Segment.allScoring) }, 1)
        },
    ]

    /// The day key of a date: year × 10000 + month × 100 + day in `calendar`.
    public static func dayKey(for date: Date, calendar: Calendar = .current) -> Int {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        return (c.year ?? 0) * 10000 + (c.month ?? 0) * 100 + (c.day ?? 0)
    }

    /// The challenge of a day key.
    public static func challenge(forDay day: Int) -> Challenge {
        var rng = SeededRandom(seed: UInt64(day))
        return rng.element(of: catalog)
    }

    /// The drill of the day: always the same for the same day key.
    public static func config(forDay day: Int) -> DrillConfig {
        var rng = SeededRandom(seed: UInt64(day))
        let challenge = rng.element(of: catalog)
        let (targets, darts) = challenge.make(&rng)
        return DrillConfig(kind: .daily, targets: targets, dartsPerTarget: darts, challengeID: challenge.id, day: day)
    }

    /// The challenge with an ID, or `nil`.
    public static func challenge(id: String) -> Challenge? { catalog.first { $0.id == id } }
}

/// B5: the three-dart challenge. 30 random targets, 1 dart each.
public enum ThreeDartChallenge {
    public static let targetCount = 30

    /// The targets that a difficulty can give.
    public static func pool(_ difficulty: TrainingDifficulty) -> [Segment] {
        switch difficulty {
        case .easy: (1...20).map(Segment.single) + [.outerBull]
        case .medium: (15...20).flatMap { [Segment.single($0), .double($0), .triple($0)] } + [.outerBull, .bull]
        case .hard: (1...20).flatMap { [Segment.double($0), .triple($0)] } + [.bull]
        }
    }

    public static func config(_ difficulty: TrainingDifficulty, seed: UInt64) -> DrillConfig {
        var rng = SeededRandom(seed: seed)
        let pool = pool(difficulty)
        return DrillConfig(kind: .threeDart, targets: (0..<targetCount).map { _ in rng.element(of: pool) },
                           dartsPerTarget: 1, difficulty: difficulty)
    }
}

/// B2: target practice.
public enum TargetPractice {
    /// The ring of a random practice.
    public enum Ring: String, Hashable, Sendable, CaseIterable {
        case singles, doubles, triples, mixed
    }

    /// At most this many weak targets.
    public static let maximumWeakTargets = 5
    public static let weakDartsPerTarget = 6
    public static let randomTargetCount = 10
    public static let randomDartsPerTarget = 3
    public static let specificDarts = 30

    /// The targets of a random practice.
    public static func randomTargets(_ ring: Ring, seed: UInt64) -> [Segment] {
        var rng = SeededRandom(seed: seed)
        let pool: [Segment] = switch ring {
        case .singles: (1...20).map(Segment.single) + [.outerBull]
        case .doubles: (1...20).map(Segment.double) + [.bull]
        case .triples: (1...20).map(Segment.triple)
        case .mixed: Segment.allScoring
        }
        return Array(rng.shuffled(pool).prefix(randomTargetCount))
    }

    public static func random(_ ring: Ring, seed: UInt64) -> DrillConfig {
        DrillConfig(kind: .targetPractice, targets: randomTargets(ring, seed: seed), dartsPerTarget: randomDartsPerTarget)
    }

    public static func specific(_ target: Segment) -> DrillConfig {
        DrillConfig(kind: .targetPractice, targets: [target], dartsPerTarget: specificDarts)
    }

    /// A weak target and the accuracy that makes it weak, for the setup screen (rate and n).
    public struct WeakTarget: Hashable, Sendable {
        public var segment: Segment
        public var accuracy: Proportion
    }

    /// The weak targets of a player: the weak doubles of `HC-DBL` (S, then K), then the worse target of
    /// `A2-NUMBER` and `A2-RING`. At most `maximumWeakTargets`, without repeats. Empty without clear weaknesses.
    public static func weakTargets(zones: HotColdZones, aiming: AimingAdvice) -> [WeakTarget] {
        var result: [WeakTarget] = []
        func add(_ label: String, _ accuracy: Proportion) {
            guard let segment = Segment(label: label), !result.contains(where: { $0.segment == segment }) else { return }
            result.append(WeakTarget(segment: segment, accuracy: accuracy))
        }
        for zone in zones.doubles + zones.knownDoubles where zone.kind == .weak { add(zone.label, zone.proportion) }
        if let numbers = aiming.numbers { add(numbers.worse, numbers.worseAccuracy) }
        if let rings = aiming.rings { add(rings.worse, rings.worseAccuracy) }
        return Array(result.prefix(maximumWeakTargets))
    }

    public static func weaknesses(_ targets: [Segment]) -> DrillConfig {
        DrillConfig(kind: .targetPractice, targets: targets, dartsPerTarget: weakDartsPerTarget)
    }
}

extension Segment {
    /// Makes a scoring segment from its display label (`20`, `D16`, `T19`, `25`, `Bull`). `nil` for other text.
    public init?(label: String) {
        switch label {
        case "Bull": self = .bull
        case "25": self = .outerBull
        default:
            if let n = Int(label), (1...20).contains(n) {
                self = .single(n)
            } else if let segment = Segment(code: label), segment.isHit {
                self = segment
            } else {
                return nil
            }
        }
    }
}
