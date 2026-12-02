import Foundation

/// The X01 statistics of one player from the old app ("Dart räknare – Score Counter App").
/// See `docs/LEGACY_STATS_FORMAT.md` and SPEC §7.4. All numbers are exact, except the segment counts.
public struct LegacyStats: Hashable, Sendable, Codable {
    public struct Matches: Hashable, Sendable, Codable {
        public var played: Int
        public var won: Int
        public init(played: Int, won: Int) { self.played = played; self.won = won }
    }

    public struct Darts: Hashable, Sendable, Codable {
        public var total: Int
        /// Only for information; the app calculates darts per match.
        public var averagePerMatch: Double?
        public var doublePercent: Double
        public var triplePercent: Double
        public init(total: Int, averagePerMatch: Double? = nil, doublePercent: Double, triplePercent: Double) {
            self.total = total
            self.averagePerMatch = averagePerMatch
            self.doublePercent = doublePercent
            self.triplePercent = triplePercent
        }
    }

    public struct Averages: Hashable, Sendable, Codable {
        public var threeDart: Double
        public var first9: Double
        public init(threeDart: Double, first9: Double) { self.threeDart = threeDart; self.first9 = first9 }
    }

    public struct Visits: Hashable, Sendable, Codable {
        public var highest: Int
        public var range60to99: Int
        public var range100to139: Int
        public var range140to179: Int
        public var count180: Int
        public init(highest: Int, range60to99: Int, range100to139: Int, range140to179: Int, count180: Int) {
            self.highest = highest
            self.range60to99 = range60to99
            self.range100to139 = range100to139
            self.range140to179 = range140to179
            self.count180 = count180
        }
    }

    public struct Checkout: Hashable, Sendable, Codable {
        public var highest: Int
        public var bestLegDarts: Int?
        public var percent: Double
        public init(highest: Int, bestLegDarts: Int?, percent: Double) {
            self.highest = highest
            self.bestLegDarts = bestLegDarts
            self.percent = percent
        }
    }

    public struct Segments: Hashable, Sendable, Codable {
        public var isEstimated: Bool
        /// Keys: `miss`, `S1`…`S20`, `S25`, `D1`…`D20`, `D25`, `T1`…`T20`. A missing key means 0.
        public var counts: [String: Int]
        public init(isEstimated: Bool, counts: [String: Int]) { self.isEstimated = isEstimated; self.counts = counts }
    }

    public var matches: Matches
    public var legs: Matches
    public var darts: Darts
    public var averages: Averages
    public var visits: Visits
    public var checkout: Checkout
    public var segments: Segments

    public init(matches: Matches, legs: Matches, darts: Darts, averages: Averages, visits: Visits,
                checkout: Checkout, segments: Segments) {
        self.matches = matches
        self.legs = legs
        self.darts = darts
        self.averages = averages
        self.visits = visits
        self.checkout = checkout
        self.segments = segments
    }

    /// The segment of a count key: `miss` is the miss (bounce-outs included). `nil` for an unknown key.
    public static func segment(forKey key: String) -> Segment? {
        if key == "miss" { return .miss }
        guard let segment = Segment(code: key), segment.code == key, segment.isHit else { return nil }
        return segment
    }

    /// The sum of all segment counts.
    public var segmentTotal: Int { segments.counts.values.reduce(0, +) }

    // MARK: - Derived counts (SPEC §7.4)

    /// Points = round(3-dart average ÷ 3 × darts).
    public var points: Int { Int((averages.threeDart / 3 * Double(darts.total)).rounded()) }
    /// First-9 darts = 9 × legs played.
    public var first9Darts: Int { 9 * legs.played }
    /// First-9 points = round(first-9 average ÷ 3 × first-9 darts).
    public var first9Points: Int { Int((averages.first9 / 3 * Double(first9Darts)).rounded()) }
    /// Doubles hit = round(darts × double % ÷ 100).
    public var doublesHit: Int { Int((Double(darts.total) * darts.doublePercent / 100).rounded()) }
    /// Triples hit = round(darts × triple % ÷ 100).
    public var triplesHit: Int { Int((Double(darts.total) * darts.triplePercent / 100).rounded()) }
    /// Checkout attempts (darts at a finish) = round(legs won ÷ (checkout % ÷ 100)). 0 without won legs.
    public var checkoutAttempts: Int {
        guard legs.won > 0, checkout.percent > 0 else { return 0 }
        return Int((Double(legs.won) / (checkout.percent / 100)).rounded())
    }
}

/// One player of a legacy stats file.
public struct LegacyStatsPlayer: Hashable, Sendable, Codable {
    public var name: String
    public var stats: LegacyStats

    public init(name: String, stats: LegacyStats) {
        self.name = name
        self.stats = stats
    }

    private enum CodingKeys: String, CodingKey { case name, matches, legs, darts, averages, visits, checkout, segments }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        stats = LegacyStats(matches: try c.decode(LegacyStats.Matches.self, forKey: .matches),
                            legs: try c.decode(LegacyStats.Matches.self, forKey: .legs),
                            darts: try c.decode(LegacyStats.Darts.self, forKey: .darts),
                            averages: try c.decode(LegacyStats.Averages.self, forKey: .averages),
                            visits: try c.decode(LegacyStats.Visits.self, forKey: .visits),
                            checkout: try c.decode(LegacyStats.Checkout.self, forKey: .checkout),
                            segments: try c.decode(LegacyStats.Segments.self, forKey: .segments))
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(name, forKey: .name)
        try c.encode(stats.matches, forKey: .matches)
        try c.encode(stats.legs, forKey: .legs)
        try c.encode(stats.darts, forKey: .darts)
        try c.encode(stats.averages, forKey: .averages)
        try c.encode(stats.visits, forKey: .visits)
        try c.encode(stats.checkout, forKey: .checkout)
        try c.encode(stats.segments, forKey: .segments)
    }
}

/// The legacy stats file (`kind: legacyStats`, `formatVersion: 1`).
public struct LegacyStatsFile: Hashable, Sendable, Codable {
    public static let kind = "legacyStats"
    public static let currentFormatVersion = 1
    /// The largest count that the file can contain (protects the derived counts from an overflow).
    public static let maximumCount = 10_000_000

    public var formatVersion: Int
    public var kind: String
    public var source: String
    /// The date of the screenshots, `YYYY-MM-DD`.
    public var capturedAt: String
    public var gameScope: String
    public var notes: String?
    public var players: [LegacyStatsPlayer]

    public init(formatVersion: Int = 1, kind: String = LegacyStatsFile.kind, source: String, capturedAt: String,
                gameScope: String = "x01Combined", notes: String? = nil, players: [LegacyStatsPlayer]) {
        self.formatVersion = formatVersion
        self.kind = kind
        self.source = source
        self.capturedAt = capturedAt
        self.gameScope = gameScope
        self.notes = notes
        self.players = players
    }

    /// Decodes a file. Call `validate()` before you use the content.
    public static func decode(_ data: Data) throws -> LegacyStatsFile {
        try JSONDecoder().decode(LegacyStatsFile.self, from: data)
    }

    /// A problem that stops the import.
    public struct ValidationError: Error, Hashable, Sendable, CustomStringConvertible {
        public var description: String
    }

    /// A warning that the preview shows. The import is still permitted.
    public struct Warning: Hashable, Sendable {
        public var playerName: String
        public var message: String
    }

    /// Checks the whole file (SPEC §7.4). Throws the first error; returns the warnings.
    @discardableResult
    public func validate() throws(ValidationError) -> [Warning] {
        func fail(_ text: String) -> ValidationError { ValidationError(description: text) }
        guard kind == Self.kind else { throw fail("The file is not an old-app stats file (kind '\(kind)').") }
        guard formatVersion == Self.currentFormatVersion else {
            throw fail("The file has format version \(formatVersion). This app reads version \(Self.currentFormatVersion).")
        }
        guard gameScope == "x01Combined" else { throw fail("The game scope must be 'x01Combined', not '\(gameScope)'.") }
        guard !players.isEmpty else { throw fail("The file contains no players.") }

        var names = Set<String>()
        var warnings: [Warning] = []
        for player in players {
            let name = player.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { throw fail("A player has no name.") }
            guard names.insert(name.lowercased()).inserted else { throw fail("The name '\(name)' occurs more than one time.") }
            let s = player.stats
            func check(_ ok: Bool, _ text: String) throws(ValidationError) {
                if !ok { throw fail("\(name): \(text)") }
            }
            let counts = [s.matches.played, s.matches.won, s.legs.played, s.legs.won, s.darts.total, s.visits.highest,
                          s.visits.range60to99, s.visits.range100to139, s.visits.range140to179, s.visits.count180,
                          s.checkout.highest, s.checkout.bestLegDarts ?? 0] + Array(s.segments.counts.values)
            try check(counts.allSatisfy { $0 >= 0 }, "a number is negative.")
            try check(counts.allSatisfy { $0 <= Self.maximumCount }, "a number is more than \(Self.maximumCount).")
            let decimals = [s.darts.averagePerMatch ?? 0, s.averages.threeDart, s.averages.first9]
            try check(decimals.allSatisfy { $0 >= 0 && $0.isFinite }, "an average is negative.")
            for (label, percent) in [("Double %", s.darts.doublePercent), ("Triple %", s.darts.triplePercent),
                                     ("Checkout %", s.checkout.percent)] {
                try check((0...100).contains(percent), "\(label) must be from 0 to 100.")
            }
            try check(s.matches.won <= s.matches.played, "more matches won than played.")
            try check(s.legs.won <= s.legs.played, "more legs won than played.")
            try check(s.visits.highest <= 180, "the highest visit is more than 180.")
            try check(s.checkout.highest <= 170, "the highest checkout is more than 170.")
            try check(s.averages.threeDart <= 180 && s.averages.first9 <= 180, "an average is more than 180.")
            try check(s.legs.won == 0 || s.checkout.percent > 0, "legs were won, so Checkout % must be more than 0.")
            if s.legs.won == 0 {
                try check(s.checkout.percent == 0, "no legs were won, so Checkout % must be 0.")
                try check(s.checkout.bestLegDarts == nil, "no legs were won, so there is no best leg.")
            } else if let best = s.checkout.bestLegDarts {
                try check(best >= 1, "the best leg must be 1 dart or more.")
            }
            for key in s.segments.counts.keys {
                try check(LegacyStats.segment(forKey: key) != nil, "unknown segment key '\(key)'.")
            }
            let total = s.segmentTotal
            if s.darts.total > 0, abs(Double(total - s.darts.total)) > 0.02 * Double(s.darts.total) {
                warnings.append(Warning(playerName: name, message:
                    "The segment counts sum to \(total), but the darts total is \(s.darts.total) (more than 2 % difference)."))
            }
        }
        return warnings
    }
}

// MARK: - Combination (SPEC §7.4)

extension PlayerStats {
    /// Adds the legacy baseline of the player. Counts add up; rates and averages come from the
    /// combined counts; highest values take the maximum and the best leg the minimum.
    /// Not from legacy: combinations, head-to-head, charts over time, double hit rate per double,
    /// darts per leg, busts and bounce-outs (the legacy miss includes bounce-outs).
    public mutating func add(legacy s: LegacyStats) {
        includesLegacy = true
        gamesPlayed += s.matches.played
        wins += s.matches.won
        darts += s.darts.total
        legacyDarts += s.darts.total
        doublesHit += s.doublesHit
        triplesHit += s.triplesHit
        for (key, count) in s.segments.counts {
            guard let segment = LegacyStats.segment(forKey: key) else { continue }
            segmentCounts[segment.statsIndex] += count
            legacySegmentCounts[segment.statsIndex] += count
        }
        var legacy = X01Counters()
        legacy.points = s.points
        legacy.darts = s.darts.total
        legacy.first9Points = s.first9Points
        legacy.first9Darts = s.first9Darts
        legacy.finishDarts = s.checkoutAttempts
        legacy.checkoutLegs = s.legs.won
        legacy.legsWon = s.legs.won
        legacy.legsPlayed = s.legs.played
        legacy.highestCheckout = s.checkout.highest
        legacy.legacyBestLeg = s.checkout.bestLegDarts
        legacy.visits60to99 = s.visits.range60to99
        legacy.visits100to139 = s.visits.range100to139
        legacy.visits140to179 = s.visits.range140to179
        legacy.visits180 = s.visits.count180
        legacy.highestVisit = s.visits.highest
        x01.add(legacy)
    }
}

extension StatsFilter {
    /// True if legacy stats apply: game type "X01 combined" or "All modes", and period "All time".
    public var allowsLegacy: Bool {
        (gameType == .x01Combined || gameType == .all) && period == nil
    }
}
