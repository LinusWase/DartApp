/// How much the app knows about what a dart aimed at (`docs/STATS_DEFINITIONS.md` §1.4).
///
/// The app never derives a target from the segment that the dart hit.
public enum TargetLevel: String, Hashable, Sendable, CaseIterable {
    /// The mode defines the target: Shanghai (the round number), Klockan (the current target), training drills.
    case known
    /// The app showed a checkout route, and the dart is the next dart of that route.
    case suggested
    /// The player set a usual scoring target, and the dart is in the X01 scoring phase.
    case assumed
    /// No target. Use the dart only for distribution and frequency statistics.
    case unknown
}

/// The target of a dart: a board number and, when the app knows it, a ring.
///
/// - `number`: 1...20, or 25 for the bull.
/// - `ring`: `nil` when any ring of the number is a hit (Shanghai, standard Klockan).
///   For the bull, `.single` is the outer bull and `.double` is the bull (50).
public struct Target: Hashable, Sendable {
    public enum Ring: String, Hashable, Sendable, CaseIterable {
        case single, double, triple
    }

    public var number: Int
    public var ring: Ring?

    public init(number: Int, ring: Ring? = nil) {
        precondition((1...20).contains(number) || number == 25, "The target number is 1...20 or 25")
        precondition(!(number == 25 && ring == .triple), "The bull has no triple")
        self.number = number
        self.ring = ring
    }

    /// The target that is exactly one segment (ring known). `nil` for miss and bounce-out.
    public init?(segment: Segment) {
        switch segment {
        case .miss, .bounceOut: return nil
        case .single(let n): self.init(number: n, ring: .single)
        case .double(let n): self.init(number: n, ring: .double)
        case .triple(let n): self.init(number: n, ring: .triple)
        case .outerBull: self.init(number: 25, ring: .single)
        case .bull: self.init(number: 25, ring: .double)
        }
    }

    /// The segment of the target, or `nil` when the ring is not known.
    public var segment: Segment? {
        guard let ring else { return nil }
        if number == 25 { return ring == .double ? .bull : .outerBull }
        return switch ring {
        case .single: .single(number)
        case .double: .double(number)
        case .triple: .triple(number)
        }
    }

    /// True if `segment` hits the target: the same number, and the same ring when the ring is known.
    public func isHit(by segment: Segment) -> Bool {
        guard segment.number == number else { return false }
        guard let ring else { return true }
        return Target(segment: segment)?.ring == ring
    }

    /// True if `segment` hits the number of the target, in any ring.
    public func isNumberHit(by segment: Segment) -> Bool { segment.number == number }

    /// A short label: `20`, `D16`, `T19`, `25` (outer bull), `Bull`, or `Bull area` when the ring is not known.
    public var label: String {
        if let segment { return segment.label }
        return number == 25 ? "Bull area" : "\(number)"
    }
}

/// Where a dart with a target got its target.
public enum TargetSource: String, Hashable, Sendable {
    /// The mode defines the target (level known).
    case mode
    /// An X01 dart at a one-dart finish: the only double that finishes (level suggested).
    /// The same darts as `X01Counters.doubleAttempts`.
    case oneDartFinish
    /// An X01 dart with a stored suggestion: the route that the game screen showed (level suggested).
    case shownRoute
}

/// A dart with a target. The analysis keeps these only for darts of the levels known and suggested.
/// Assumed targets come later from the X01 visits and a player setting (`AssumedTarget`).
public struct TargetedDart: Hashable, Sendable {
    public var segment: Segment
    public var target: Target
    public var source: TargetSource
    /// The position of the dart in its visit: 0, 1 or 2.
    public var dartInVisit: Int

    public init(segment: Segment, target: Target, source: TargetSource, dartInVisit: Int) {
        self.segment = segment
        self.target = target
        self.source = source
        self.dartInVisit = dartInVisit
    }

    public var level: TargetLevel { source == .mode ? .known : .suggested }

    /// True if the dart hit its target (ring included when the ring is known).
    public var isHit: Bool { target.isHit(by: segment) }
}

extension KlockanConfig {
    /// The target of a Klockan dart: `target` is 1...20, or 21 for the bull.
    /// The ring is known only when the variant fixes it (Doubles only, Triples only, inner bull only).
    public func dartTarget(for target: Int) -> Target {
        if target >= KlockanState.bullTarget {
            return Target(number: 25, ring: innerBullOnly ? .double : nil)
        }
        let ring: Target.Ring? = switch variant {
        case .standard, .skip: nil
        case .doublesOnly: .double
        case .triplesOnly: .triple
        }
        return Target(number: target, ring: ring)
    }
}
