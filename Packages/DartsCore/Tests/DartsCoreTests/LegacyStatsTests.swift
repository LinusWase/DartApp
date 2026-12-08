import Foundation
import Testing
@testable import DartsCore

@Suite struct LegacyStatsTests {
    static func fixture() throws -> LegacyStatsFile {
        try LegacyStatsFile.decode(Data(legacyStatsFixture.utf8))
    }

    static let sample = LegacyStats(
        matches: .init(played: 10, won: 4), legs: .init(played: 30, won: 12),
        darts: .init(total: 900, averagePerMatch: 90, doublePercent: 3, triplePercent: 8),
        averages: .init(threeDart: 40, first9: 45),
        visits: .init(highest: 140, range60to99: 20, range100to139: 3, range140to179: 1, count180: 0),
        checkout: .init(highest: 96, bestLegDarts: 15, percent: 12),
        segments: .init(isEstimated: true, counts: ["miss": 100, "S20": 500, "T20": 72, "D20": 27, "S1": 201]))

    static func file(_ stats: LegacyStats = sample, name: String = "Anna") -> LegacyStatsFile {
        LegacyStatsFile(source: "Test", capturedAt: "2026-12-02",
                        players: [LegacyStatsPlayer(name: name, stats: stats)])
    }

    // MARK: - Decoding and validation

    @Test func decodesTheFixture() throws {
        let file = try Self.fixture()
        #expect(file.players.map(\.name) == ["Player A", "Player B", "Player C"])
        let warnings = try file.validate()
        #expect(warnings.isEmpty, "The fixture's segment counts match the darts totals")
        #expect(file.players[0].stats.segments.counts["S20"] == 1030)
        #expect(file.players[2].stats.checkout.bestLegDarts == 5)
    }

    @Test func roundTripThroughJSON() throws {
        let file = try Self.fixture()
        let again = try LegacyStatsFile.decode(JSONEncoder().encode(file))
        #expect(again == file)
    }

    /// Each change makes the file invalid.
    @Test(arguments: 0..<16)
    func rejectsBadFiles(change: Int) throws {
        var stats = Self.sample
        var file = Self.file()
        switch change {
        case 0: file.kind = "backup"
        case 1: file.formatVersion = 2
        case 2: file.gameScope = "x01_501"
        case 3: stats.matches.won = 11
        case 4: stats.legs.won = 31
        case 5: stats.darts.total = -1
        case 6: stats.darts.doublePercent = 101
        case 7: stats.checkout.percent = -0.5
        case 8: stats.segments.counts["X20"] = 3
        case 9: stats.checkout.percent = 0                              // legs won, but no checkout %
        case 10: file.players.append(LegacyStatsPlayer(name: "ANNA", stats: stats)) // duplicate name
        case 11: stats.visits.highest = 181
        case 12: stats.checkout.bestLegDarts = 0
        case 13: stats.legs.won = 0                                      // no legs won, but Checkout % and best leg
        case 14: stats.legs.won = 0; stats.checkout.percent = 0            // no legs won, but a best leg
        case 15: stats.legs.played = 20_000_000
        default: break
        }
        if change != 10 { file.players[0].stats = stats }
        #expect(throws: LegacyStatsFile.ValidationError.self) { try file.validate() }
    }

    @Test func segmentSumMismatchIsOnlyAWarning() throws {
        var stats = Self.sample
        stats.segments.counts["S20"] = 100 // sum 500 instead of 900
        let warnings = try Self.file(stats).validate()
        #expect(warnings.count == 1)
        #expect(warnings[0].playerName == "Anna")
        // 2 % is accepted without a warning.
        stats.segments.counts["S20"] = 500 + 18
        #expect(try Self.file(stats).validate().isEmpty)
    }

    @Test func unknownJSONKeyForMissingSegmentMeansZero() throws {
        let stats = Self.sample
        #expect(stats.segments.counts["T19"] == nil)
        var player = PlayerStats(playerID: UUID())
        player.add(legacy: stats)
        #expect(player.count(of: .triple(19)) == 0)
        #expect(LegacyStats.segment(forKey: "miss") == .miss)
        #expect(LegacyStats.segment(forKey: "S25") == .outerBull)
        #expect(LegacyStats.segment(forKey: "D25") == .bull)
        #expect(LegacyStats.segment(forKey: "BO") == nil, "The old app has no bounce-out key")
    }

    // MARK: - Derived counts

    @Test func derivedCounts() {
        let s = Self.sample
        #expect(s.points == 12_000)              // 40 / 3 × 900
        #expect(s.first9Darts == 270)            // 9 × 30
        #expect(s.first9Points == 4_050)         // 45 / 3 × 270
        #expect(s.doublesHit == 27)              // 900 × 3 %
        #expect(s.triplesHit == 72)              // 900 × 8 %
        #expect(s.checkoutAttempts == 100)       // 12 / 0.12
        var noLegs = s
        noLegs.legs.won = 0
        #expect(noLegs.checkoutAttempts == 0)
    }

    // MARK: - Combination

    private let anna = UUID()

    private func game(_ darts: [Segment], date: Date = Date(timeIntervalSinceReferenceDate: 800_000_000),
                      mode: String = "x01", config: Data? = nil) -> StatsGameInput {
        StatsGameInput(id: UUID(), modeID: mode,
                       configData: config ?? (try! JSONEncoder().encode(X01Config(startScore: 101))),
                       playerIDs: [anna, UUID()], date: date, darts: darts)
    }

    @Test func legacyOnly() {
        let stats = StatsEngine.playerStats([], filter: StatsFilter(gameType: .x01Combined, playerIDs: [anna]),
                                            legacy: [anna: Self.sample])[0]
        #expect(stats.includesLegacy)
        #expect(stats.gamesPlayed == 10 && stats.wins == 4)
        #expect(stats.threeDartAverage == 40)
        #expect(stats.first9Average == 45)
        #expect(stats.checkoutPercentage == 12)
        #expect(stats.doublePercentage == 3)
        #expect(stats.triplePercentage == 8)
        #expect(stats.dartsPerMatch == 90)
        #expect(stats.bestLeg == 15)
        #expect(stats.x01.highestVisit == 140 && stats.x01.highestCheckout == 96)
        #expect(stats.count(of: .bounceOut) == 0 && stats.count(of: .miss) == 100)
        #expect(stats.legacySegmentCounts[Segment.single(20).statsIndex] == 500)
    }

    @Test func noLegsWonIsValidWithoutCheckout() throws {
        var stats = Self.sample
        stats.legs.won = 0
        stats.checkout.percent = 0
        stats.checkout.bestLegDarts = nil
        try Self.file(stats).validate()
    }

    @Test func bounceOutPercentageUsesNewDartsOnly() {
        // New: 1 bounce-out in 3 darts. Legacy: 900 darts without bounce-outs.
        let analyses = StatsEngine.analyze([game([.bounceOut, .single(20), .single(20)])])
        let stats = StatsEngine.playerStats(analyses, filter: StatsFilter(gameType: .x01Combined, playerIDs: [anna]),
                                            legacy: [anna: Self.sample])[0]
        #expect(stats.darts == 903 && stats.legacyDarts == 900)
        #expect(stats.bounceOutPercentage.map { abs($0 - 100.0 / 3) < 0.0001 } == true)
    }

    @Test func newOnly() {
        let analyses = StatsEngine.analyze([game([.triple(20), .single(1), .double(20)])])
        let stats = StatsEngine.playerStats(analyses, filter: StatsFilter(gameType: .x01Combined, playerIDs: [anna]))[0]
        #expect(!stats.includesLegacy)
        #expect(stats.threeDartAverage == 101)
        #expect(stats.doublesHit == 1 && stats.triplesHit == 1)
        #expect(stats.doublePercentage.map { abs($0 - 100.0 / 3) < 0.0001 } == true)
    }

    @Test func bothCombineFromCountsNotFromRates() {
        // New: 101 points in 3 darts, 1 match won, 1 leg won in 3 darts, 1 dart at a finish (D20 at 40).
        let analyses = StatsEngine.analyze([game([.triple(20), .single(1), .double(20)])])
        let stats = StatsEngine.playerStats(analyses, filter: StatsFilter(gameType: .x01Combined, playerIDs: [anna]),
                                            legacy: [anna: Self.sample])[0]
        #expect(stats.gamesPlayed == 11 && stats.wins == 5)
        #expect(stats.darts == 903)
        #expect(stats.threeDartAverage == Double(12_000 + 101) / 903 * 3)
        #expect(stats.x01.legsWon == 13 && stats.x01.legsPlayed == 31)
        #expect(stats.checkoutPercentage == Double(13) / 101 * 100)
        #expect(stats.doublesHit == 28 && stats.triplesHit == 73)
        #expect(stats.bestLeg == 3, "The best leg is the minimum")
        #expect(stats.x01.highestVisit == 140, "The highest visit is the maximum")
        #expect(stats.x01.highestCheckout == 101)
        #expect(stats.x01.visits100to139 == 4, "Counts add: 3 old + the 101 visit")
        #expect(stats.count(of: .triple(20)) == 73)
        #expect(stats.legacySegmentCounts[Segment.triple(20).statsIndex] == 72)
    }

    @Test(arguments: [StatsGameType.x01(startScore: 101), .cricket, .shanghai, .klockan])
    func otherGameTypesIgnoreLegacy(type: StatsGameType) {
        let stats = StatsEngine.playerStats([], filter: StatsFilter(gameType: type, playerIDs: [anna]),
                                            legacy: [anna: Self.sample])[0]
        #expect(!stats.includesLegacy && stats.gamesPlayed == 0)
    }

    @Test func periodsIgnoreLegacy() {
        let now = Date.now
        let filter = StatsFilter(gameType: .x01Combined, period: now.addingTimeInterval(-86_400)..<now, playerIDs: [anna])
        #expect(!filter.allowsLegacy)
        #expect(StatsFilter(gameType: .all).allowsLegacy)
        let stats = StatsEngine.playerStats([], filter: filter, legacy: [anna: Self.sample])[0]
        #expect(!stats.includesLegacy)
    }

    @Test func leaderboardIncludesLegacyOnlyPlayers() {
        let stats = StatsEngine.allPlayerStats([], filter: StatsFilter(gameType: .x01Combined), legacy: [anna: Self.sample])
        #expect(stats.map(\.playerID) == [anna])
    }

    // MARK: - The real capture reproduces the old app's numbers

    @Test func fixtureReproducesTheOldAppNumbers() throws {
        let file = try Self.fixture()
        for player in file.players {
            let id = UUID()
            let s = player.stats
            let stats = StatsEngine.playerStats([], filter: StatsFilter(gameType: .x01Combined, playerIDs: [id]),
                                                legacy: [id: s])[0]
            func near(_ value: Double?, _ expected: Double, _ tolerance: Double) -> Bool {
                guard let value else { return false }
                return abs(value - expected) <= tolerance
            }
            #expect(stats.gamesPlayed == s.matches.played && stats.wins == s.matches.won, "\(player.name)")
            #expect(stats.x01.legsPlayed == s.legs.played && stats.x01.legsWon == s.legs.won)
            #expect(near(stats.winPercentage, Double(s.matches.won) / Double(s.matches.played) * 100, 0.0001))
            #expect(near(stats.legWinPercentage, Double(s.legs.won) / Double(s.legs.played) * 100, 0.0001))
            #expect(near(stats.threeDartAverage, s.averages.threeDart, 0.005), "3-dart average of \(player.name)")
            #expect(near(stats.first9Average, s.averages.first9, 0.005), "First-9 of \(player.name)")
            #expect(stats.x01.highestVisit == s.visits.highest)
            #expect(stats.x01.visits60to99 == s.visits.range60to99 && stats.x01.visits100to139 == s.visits.range100to139)
            #expect(stats.x01.visits140to179 == s.visits.range140to179 && stats.x01.visits180 == s.visits.count180)
            // The screens add the exclusive ranges of the old app: 60+ includes 100+, 140+ and 180.
            #expect(stats.x01.visits60Plus == s.visits.range60to99 + s.visits.range100to139 + s.visits.range140to179
                    + s.visits.count180)
            #expect(stats.x01.highestCheckout == s.checkout.highest)
            #expect(stats.bestLeg == s.checkout.bestLegDarts)
            #expect(near(stats.checkoutPercentage, s.checkout.percent, 0.01), "Checkout % of \(player.name)")
            #expect(near(stats.doublePercentage, s.darts.doublePercent, 0.05), "Double % of \(player.name)")
            #expect(near(stats.triplePercentage, s.darts.triplePercent, 0.05), "Triple % of \(player.name)")
            #expect(near(stats.dartsPerMatch, s.darts.averagePerMatch ?? 0, 0.05), "Darts per match of \(player.name)")
        }
    }
}
