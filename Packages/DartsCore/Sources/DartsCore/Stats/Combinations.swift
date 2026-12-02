import Foundation

/// A visit combination: the darts of one visit by one player (1 to 3 darts).
///
/// - Order-independent by default: `1, 20, 5` and `20, 5, 1` are the same combination. The canonical
///   order is the highest face value first (then the higher multiplier, then the higher number).
/// - With exact order, different orders are different combinations.
/// - Segments stay exact: `D20` is not `20 + 20`. Miss shows as `0` and bounce-out as `B`.
/// - The visit score is the plain sum of face values (Bull = 50). Mode rules (busts, Double In,
///   Cricket points) do not apply, so the same throw always has the same score.
public struct Combination: Hashable, Sendable, Comparable {
    public let segments: [Segment]

    /// Makes the combination of a visit.
    public init(_ visit: [Segment], exactOrder: Bool = false) {
        segments = exactOrder ? visit : visit.sorted(by: Self.canonicalOrder)
    }

    /// The plain sum of the face values.
    public var score: Int { segments.reduce(0) { $0 + $1.score } }

    /// For example "20 · 5 · 1", "T20 · 20", "Bull", "0 · B".
    public var label: String { segments.map(\.label).joined(separator: " · ") }

    static func canonicalOrder(_ a: Segment, _ b: Segment) -> Bool {
        if a.score != b.score { return a.score > b.score }
        if a.multiplier != b.multiplier { return a.multiplier > b.multiplier }
        return a.statsIndex > b.statsIndex
    }

    public static func < (lhs: Combination, rhs: Combination) -> Bool { lhs.label < rhs.label }
}

/// Where a combination happened.
public struct CombinationOccurrence: Hashable, Sendable {
    public var gameID: UUID
    public var date: Date
}

/// The count of one combination for one player.
public struct CombinationCount: Hashable, Sendable {
    public var combination: Combination
    public var count: Int
    /// The share of the player's visits, 0...1.
    public var share: Double
}

/// The visit combinations of one player in the filtered games.
public struct CombinationStats: Sendable {
    public var playerID: UUID
    /// All visits of the player.
    public var visitCount: Int
    /// The combinations by count, most common first. Equal counts by score, then by label.
    public var ranked: [CombinationCount]
    /// How often the player threw each visit score (0...180).
    public var scoreCounts: [Int: Int]
    /// The games of each combination, most recent first.
    public var occurrences: [Combination: [CombinationOccurrence]]

    /// The combinations that gave `score`, most common first.
    public func combinations(withScore score: Int) -> [CombinationCount] {
        ranked.filter { $0.combination.score == score }
    }

    /// Calculates the combinations of a player from the analyses of the filtered games.
    public static func calculate(playerID: UUID, analyses: [GameAnalysis], exactOrder: Bool) -> CombinationStats {
        var counts: [Combination: Int] = [:]
        var occurrences: [Combination: [CombinationOccurrence]] = [:]
        var scoreCounts: [Int: Int] = [:]
        var visits = 0
        for analysis in analyses {
            guard let player = analysis.player(playerID) else { continue }
            for visit in player.visits {
                let combination = Combination(visit, exactOrder: exactOrder)
                counts[combination, default: 0] += 1
                scoreCounts[combination.score, default: 0] += 1
                occurrences[combination, default: []].append(CombinationOccurrence(gameID: analysis.gameID, date: analysis.date))
                visits += 1
            }
        }
        for key in occurrences.keys { occurrences[key]!.sort { $0.date > $1.date } }
        let ranked = counts.map { CombinationCount(combination: $0.key, count: $0.value,
                                                   share: visits == 0 ? 0 : Double($0.value) / Double(visits)) }
            .sorted {
                if $0.count != $1.count { return $0.count > $1.count }
                if $0.combination.score != $1.combination.score { return $0.combination.score > $1.combination.score }
                return $0.combination.label < $1.combination.label
            }
        return CombinationStats(playerID: playerID, visitCount: visits, ranked: ranked, scoreCounts: scoreCounts,
                                occurrences: occurrences)
    }
}
