import Foundation

/// The statistics of one player over the filtered games. All values come from the counters of
/// `GameAnalysis`; the formulas are the computed properties below.
public struct PlayerStats: Hashable, Sendable {
    public var playerID: UUID
    /// Completed games that the player played.
    public var gamesPlayed = 0
    /// Games in which the player took 1st place (a shared 1st place counts). Co-operative games (The Heist) never
    /// count: the team result is no win against other players.
    public var wins = 0
    /// The co-operative games of `gamesPlayed` (The Heist). They count in the games, not in the wins or the win %.
    public var coopGames = 0
    public var darts = 0
    /// The count of each segment, indexed by `Segment.statsIndex`. Includes the legacy counts.
    public var segmentCounts = [Int](repeating: 0, count: 64)
    /// The part of `segmentCounts` that comes from imported old-app stats (estimates).
    public var legacySegmentCounts = [Int](repeating: 0, count: 64)
    /// Darts that hit any double (Bull 50 included).
    public var doublesHit = 0
    /// Darts that hit any triple.
    public var triplesHit = 0
    public var visits = 0
    /// True if the statistics include imported old-app stats.
    public var includesLegacy = false
    /// The part of `darts` that comes from imported old-app stats.
    public var legacyDarts = 0
    /// The part of `darts` that comes from training games (no game played).
    public var trainingDarts = 0
    public var x01 = X01Counters()
    public var cricket = CricketCounters()
    public var shanghai = ShanghaiCounters()
    public var klockan = KlockanCounters()
    public var treben = TrebenCounters()
    public var colours = ColoursCounters()
    public var showdown = KlockanCounters()
    public var checkoutClash = CheckoutClashCounters()
    public var cartographer = CartographerCounters()
    public var heist = HeistCounters()
    public var doubleOrNothing = DoubleOrNothingCounters()

    public init(playerID: UUID) {
        self.playerID = playerID
    }

    /// Adds a game. A training game adds only the darts, the visits and the segment counts: it is no game
    /// played and no win (`docs/STATS_DEFINITIONS.md` §1.8). A co-operative game is a game played, but no win.
    mutating func add(_ game: PlayerGameAnalysis) {
        if game.training == nil {
            gamesPlayed += 1
            if game.heist != nil {
                coopGames += 1
            } else if game.isWinner {
                wins += 1
            }
        }
        darts += game.darts
        if game.training != nil { trainingDarts += game.darts }
        visits += game.visits.count
        for i in segmentCounts.indices { segmentCounts[i] += game.segmentCounts[i] }
        for segment in Segment.allScoring {
            let count = game.segmentCounts[segment.statsIndex]
            if segment.isDouble { doublesHit += count }
            if segment.isTriple { triplesHit += count }
        }
        if let counters = game.x01 { x01.add(counters) }
        if let counters = game.cricket { cricket.add(counters) }
        if let counters = game.shanghai { shanghai.add(counters) }
        if let counters = game.klockan { klockan.add(counters) }
        if let counters = game.treben { treben.add(counters) }
        if let counters = game.colours { colours.add(counters) }
        if let counters = game.showdown { showdown.add(counters) }
        if let counters = game.checkoutClash { checkoutClash.add(counters) }
        if let counters = game.cartographer { cartographer.add(counters) }
        if let counters = game.heist { heist.add(counters) }
        if let counters = game.doubleOrNothing { doubleOrNothing.add(counters) }
    }

    private static func ratio(_ part: Int, _ whole: Int, times factor: Double = 1) -> Double? {
        whole == 0 ? nil : Double(part) / Double(whole) * factor
    }

    // MARK: - All modes

    /// Win % = games won (1st place) ÷ games played × 100. Co-operative games are not in the games of this ratio.
    public var winPercentage: Double? { Self.ratio(wins, gamesPlayed - coopGames, times: 100) }

    /// The count of one segment.
    public func count(of segment: Segment) -> Int { segmentCounts[segment.statsIndex] }

    /// All hits of a number: single + double + triple (for 25: outer bull + bull).
    public func total(ofNumber number: Int) -> Int {
        number == 25 ? count(of: .outerBull) + count(of: .bull)
            : count(of: .single(number)) + count(of: .double(number)) + count(of: .triple(number))
    }

    /// Double % = darts that hit any double (Bull 50 included) ÷ all darts × 100.
    public var doublePercentage: Double? { Self.ratio(doublesHit, darts, times: 100) }

    /// Triple % = darts that hit any triple ÷ all darts × 100.
    public var triplePercentage: Double? { Self.ratio(triplesHit, darts, times: 100) }

    /// Darts per match = darts ÷ matches (games) played. Training darts do not count, because a training
    /// game is no game played.
    public var dartsPerMatch: Double? { Self.ratio(darts - trainingDarts, gamesPlayed) }

    /// Bounce-out % = bounce-outs ÷ darts × 100, with the darts of this app only
    /// (the old app counted bounce-outs as misses).
    public var bounceOutPercentage: Double? { Self.ratio(count(of: .bounceOut), darts - legacyDarts, times: 100) }

    // MARK: - X01

    /// 3-dart average = points ÷ darts × 3. Busted visits score 0 and their darts count.
    /// Darts before the opening (Double In, Master In) score 0 and count.
    public var threeDartAverage: Double? { Self.ratio(x01.points, x01.darts, times: 3) }

    /// First-9 average = points of the first 9 darts of each leg ÷ those darts × 3.
    public var first9Average: Double? { Self.ratio(x01.first9Points, x01.first9Darts, times: 3) }

    /// Checkout % = legs finished ÷ darts at a finish × 100, in Double Out and Master Out games.
    /// A dart at a finish is a dart thrown when one dart could finish (Double Out: 2–40 even, or 50).
    public var checkoutPercentage: Double? { Self.ratio(x01.checkoutLegs, x01.finishDarts, times: 100) }

    /// Best leg = the fewest darts in a won leg (also from imported old-app stats).
    public var bestLeg: Int? { (x01.wonLegDarts + [x01.legacyBestLeg].compactMap { $0 }).min() }

    /// Average darts per leg = darts of the won legs ÷ won legs.
    public var averageDartsPerLeg: Double? {
        Self.ratio(x01.wonLegDarts.reduce(0, +), x01.wonLegDarts.count)
    }

    /// Leg win % = legs won ÷ legs played × 100.
    public var legWinPercentage: Double? { Self.ratio(x01.legsWon, x01.legsPlayed, times: 100) }

    /// Double hit rate = hits ÷ darts at a finish that aimed at the double × 100.
    /// `number` is 1...20, or 25 for the bull.
    public func doubleHitRate(_ number: Int) -> Double? {
        Self.ratio(x01.doubleHits[number], x01.doubleAttempts[number], times: 100)
    }

    // MARK: - Cricket

    /// MPR (marks per round) = marks ÷ darts × 3. Extra marks count.
    public var marksPerRound: Double? { Self.ratio(cricket.marks, cricket.darts, times: 3) }

    /// Cricket hit % = darts that hit a Cricket target ÷ darts × 100.
    public var cricketHitPercentage: Double? { Self.ratio(cricket.targetHits, cricket.darts, times: 100) }

    // MARK: - Shanghai

    /// Shanghai average score = the sum of game totals ÷ games.
    public var shanghaiAverageScore: Double? { Self.ratio(shanghai.totalScore, shanghai.games) }

    /// Shanghai hit % of a number = darts that hit the round's number ÷ darts in that round × 100.
    public func shanghaiHitPercentage(_ number: Int) -> Double? {
        Self.ratio(shanghai.hits[number], shanghai.attempts[number], times: 100)
    }

    // MARK: - Colours

    /// Colours points per round = the sum of game totals ÷ the rounds of the games. Per round, so that games
    /// with 5 and 20 rounds compare (the Random mode uses both).
    public var coloursPointsPerRound: Double? { Self.ratio(colours.totalScore, colours.rounds) }

    /// Colours hit % = darts that hit the round's colour ÷ darts × 100.
    public var coloursHitPercentage: Double? { Self.ratio(colours.colourHits, colours.darts, times: 100) }

    // MARK: - Showdown

    /// Showdown average darts to finish = darts of all finishes ÷ finishes.
    public var showdownAverageDarts: Double? {
        Self.ratio(showdown.finishDarts.reduce(0, +), showdown.finishDarts.count)
    }

    /// Showdown best = the fewest darts to finish.
    public var showdownBestDarts: Int? { showdown.finishDarts.min() }

    /// Showdown hit % = darts that hit the target ÷ darts at a target × 100.
    public var showdownHitPercentage: Double? {
        Self.ratio(showdown.hits.reduce(0, +), showdown.attempts.reduce(0, +), times: 100)
    }

    // MARK: - Checkout Clash

    /// Checkout Clash checkout % = visits that finished the target ÷ visits × 100.
    public var clashCheckoutPercentage: Double? {
        Self.ratio(checkoutClash.checkouts, checkoutClash.visits, times: 100)
    }

    /// Checkout Clash round win % = rounds with points ÷ rounds × 100.
    public var clashRoundWinPercentage: Double? {
        Self.ratio(checkoutClash.roundWins, checkoutClash.visits, times: 100)
    }

    /// Checkout Clash average left = the sum of the scores left ÷ visits. Lower is better.
    public var clashAverageLeft: Double? { Self.ratio(checkoutClash.leftTotal, checkoutClash.visits) }

    // MARK: - Dart Cartographer

    /// Dart Cartographer wedges per game = claimed wedges ÷ games.
    public var cartographerWedgesPerGame: Double? { Self.ratio(cartographer.wedges, cartographer.games) }

    /// Dart Cartographer darts per wedge = darts ÷ claimed wedges. Lower is better.
    public var cartographerDartsPerWedge: Double? { Self.ratio(cartographer.darts, cartographer.wedges) }

    /// Dart Cartographer average chain = the longest chain at the end of each game ÷ games.
    public var cartographerAverageChain: Double? { Self.ratio(cartographer.chainTotal, cartographer.games) }

    // MARK: - Double or Nothing

    /// Points per round = the sum of the game totals ÷ the rounds of the games.
    public var doubleOrNothingPointsPerRound: Double? { Self.ratio(doubleOrNothing.totalScore, doubleOrNothing.rounds) }

    /// Bank % = visits that banked a pot ÷ rounds × 100.
    public var doubleOrNothingBankPercentage: Double? { Self.ratio(doubleOrNothing.banks, doubleOrNothing.rounds, times: 100) }

    /// Double hit % = darts at a double that hit ÷ darts at a double × 100 (dart 2 and 3 of a visit).
    public var doubleOrNothingDoublePercentage: Double? {
        Self.ratio(doubleOrNothing.riskHits, doubleOrNothing.riskDarts, times: 100)
    }

    /// The highest banked pot, or `nil` without a bank.
    public var doubleOrNothingBestBank: Double? { doubleOrNothing.banks > 0 ? Double(doubleOrNothing.bestBank) : nil }

    // MARK: - The Heist

    /// Heists cracked % = games where the team opened all locks ÷ games × 100.
    public var heistCrackedPercentage: Double? { Self.ratio(heist.cracked, heist.games, times: 100) }

    /// Locks opened % = locks that the team opened ÷ locks of the games × 100.
    public var heistLocksPercentage: Double? { Self.ratio(heist.locksOpened, heist.locks, times: 100) }

    /// Lock hit % = darts of the player that gave a mark ÷ darts of the player × 100.
    public var heistHitPercentage: Double? { Self.ratio(heist.markDarts, heist.darts, times: 100) }

    // MARK: - Treben

    /// Treben visit average = the sum of the complete visit totals ÷ complete visits (3 darts each).
    public var trebenVisitAverage: Double? { Self.ratio(treben.points, treben.darts, times: 3) }

    /// Treben survival % = visits that kept the life ÷ visits with a score to beat × 100.
    public var trebenSurvivalPercentage: Double? {
        Self.ratio(treben.visitsBeaten, treben.visitsWithTarget, times: 100)
    }

    /// Treben lives lost per game = lives lost ÷ games.
    public var trebenLivesLostPerGame: Double? { Self.ratio(treben.livesLost, treben.livesGames) }

    // MARK: - Klockan

    /// Klockan average darts to finish = darts of all finishes ÷ finishes.
    public var klockanAverageDarts: Double? {
        Self.ratio(klockan.finishDarts.reduce(0, +), klockan.finishDarts.count)
    }

    /// Klockan best = the fewest darts to finish.
    public var klockanBestDarts: Int? { klockan.finishDarts.min() }

    /// Klockan hit % of a target = hits ÷ darts at the target × 100. `target` is 1...20, 21 for the bull.
    public func klockanHitPercentage(_ target: Int) -> Double? {
        Self.ratio(klockan.hits[target], klockan.attempts[target], times: 100)
    }
}

/// The head-to-head record of a player against one opponent.
public struct HeadToHead: Hashable, Sendable {
    public var opponentID: UUID
    /// Completed games that both played.
    public var games = 0
    /// Games where the player had the better place.
    public var wins = 0
    /// Games where the opponent had the better place.
    public var losses = 0
    /// Games with the same place, or with no place for both.
    public var draws = 0
    /// X01 legs that the player won in the games against the opponent (`C8-H2H`).
    public var legsWon = 0
    /// X01 legs that the opponent won in those games. Legs that a third player won do not count.
    public var legsLost = 0
    /// The X01 counters of the player in the X01 games against the opponent.
    public var x01 = X01Counters()
    /// The X01 counters of the opponent in the same games.
    public var opponentX01 = X01Counters()
    /// The results of the games in date order.
    public var results: [Result] = []

    public enum Result: String, Hashable, Sendable { case win, loss, draw }

    /// The leg difference: legs won − legs lost.
    public var legDifference: Int { legsWon - legsLost }

    /// The X01 3-dart average of the player minus the average of the opponent, in the same games.
    /// `nil` without X01 darts of both.
    public var averageDifference: Double? {
        guard let average, let opponentAverage else { return nil }
        return average - opponentAverage
    }

    /// The X01 3-dart average of the player in these games (`X01-AVG`), or `nil` without X01 darts.
    public var average: Double? { x01.darts == 0 ? nil : Double(x01.points) / Double(x01.darts) * 3 }

    /// The X01 3-dart average of the opponent in these games, or `nil` without X01 darts.
    public var opponentAverage: Double? {
        opponentX01.darts == 0 ? nil : Double(opponentX01.points) / Double(opponentX01.darts) * 3
    }

    /// The checkout % of the player in these games (`X01-CO`), or `nil` without darts at a finish.
    public var checkoutPercentage: Double? {
        x01.finishDarts == 0 ? nil : Double(x01.checkoutLegs) / Double(x01.finishDarts) * 100
    }

    /// The last 5 results, the most recent first.
    public var recentForm: [Result] { Array(results.suffix(5).reversed()) }
}
