import Foundation

/// The X01 counters of one player. The statistics add these counters over games.
public struct X01Counters: Hashable, Sendable {
    /// Points scored. Busted visits and darts before the opening score 0.
    public var points = 0
    /// Darts thrown, busted darts and darts before the opening included.
    public var darts = 0
    /// Points of the first 9 darts of each leg (fewer if the leg was shorter).
    public var first9Points = 0
    /// Darts counted for the first-9 average.
    public var first9Darts = 0
    /// Darts at a finish in Double Out and Master Out games: thrown when one dart could finish.
    public var finishDarts = 0
    /// Legs finished in Double Out and Master Out games.
    public var checkoutLegs = 0
    /// Legs that the player finished (all out rules).
    public var legsWon = 0
    /// Legs in which the player threw at least one dart.
    public var legsPlayed = 0
    /// The highest checkout (points of the finishing visit). 0 if none.
    public var highestCheckout = 0
    /// The darts of each won leg.
    public var wonLegDarts: [Int] = []
    /// The best leg from imported old-app stats, or `nil`.
    public var legacyBestLeg: Int?
    /// Complete 3-dart visits that did not bust, in exclusive ranges: 60–99, 100–139, 140–179 and 180.
    public var visits60to99 = 0
    public var visits100to139 = 0
    public var visits140to179 = 0
    public var visits180 = 0
    /// Visits of 60 or more (60+ includes 100+, 140+ and 180), for the "60+" statistic.
    public var visits60Plus: Int { visits60to99 + visits100Plus }
    /// Visits of 100 or more (100+ includes 140+ and 180).
    public var visits100Plus: Int { visits100to139 + visits140Plus }
    /// Visits of 140 or more (140+ includes 180).
    public var visits140Plus: Int { visits140to179 + visits180 }
    /// The highest visit that did not bust.
    public var highestVisit = 0
    public var busts = 0
    /// Darts at a finish that aimed at each double: index 1...20 for D1...D20, 25 for the bull.
    public var doubleAttempts = [Int](repeating: 0, count: 26)
    /// Hits of the double that the dart aimed at.
    public var doubleHits = [Int](repeating: 0, count: 26)
    /// Triples in the scoring phase (more than 170 left, after the opening), index 1...20.
    /// The number with the most triples is the number that the player aims at to score.
    public var scoringTriples = [Int](repeating: 0, count: 21)
    /// Leg comebacks (`C7-LEG`): legs won after the player trailed by 100 or more with the leader on a finish.
    public var comebackLegs = 0
    /// Game comebacks (`C7-GAME`): games won after the player trailed by 2 legs (1 set in a game with sets).
    public var comebackGames = 0

    public init() {}

    public mutating func add(_ other: X01Counters) {
        comebackLegs += other.comebackLegs
        comebackGames += other.comebackGames
        points += other.points
        darts += other.darts
        first9Points += other.first9Points
        first9Darts += other.first9Darts
        finishDarts += other.finishDarts
        checkoutLegs += other.checkoutLegs
        legsWon += other.legsWon
        legsPlayed += other.legsPlayed
        highestCheckout = max(highestCheckout, other.highestCheckout)
        wonLegDarts += other.wonLegDarts
        legacyBestLeg = [legacyBestLeg, other.legacyBestLeg].compactMap { $0 }.min()
        visits60to99 += other.visits60to99
        visits100to139 += other.visits100to139
        visits140to179 += other.visits140to179
        visits180 += other.visits180
        highestVisit = max(highestVisit, other.highestVisit)
        busts += other.busts
        for i in doubleAttempts.indices {
            doubleAttempts[i] += other.doubleAttempts[i]
            doubleHits[i] += other.doubleHits[i]
        }
        for i in scoringTriples.indices { scoringTriples[i] += other.scoringTriples[i] }
    }
}

/// The Cricket counters of one player.
public struct CricketCounters: Hashable, Sendable {
    /// All marks on targets, extra marks included.
    public var marks = 0
    public var darts = 0
    /// Darts that hit a Cricket target.
    public var targetHits = 0
    /// Visits with exactly 5, 6, 7, 8 and 9 marks (index 5...9).
    public var markRounds = [Int](repeating: 0, count: 10)
    /// Marks on each target, in the order of `CricketTarget.numbers`.
    public var marksPerTarget = [Int](repeating: 0, count: 7)

    public init() {}

    public mutating func add(_ other: CricketCounters) {
        marks += other.marks
        darts += other.darts
        targetHits += other.targetHits
        for i in markRounds.indices { markRounds[i] += other.markRounds[i] }
        for i in marksPerTarget.indices { marksPerTarget[i] += other.marksPerTarget[i] }
    }
}

/// The Shanghai counters of one player.
public struct ShanghaiCounters: Hashable, Sendable {
    /// The sum of the game totals.
    public var totalScore = 0
    public var games = 0
    public var bestScore = 0
    /// The number of Shanghais.
    public var shanghais = 0
    /// Darts thrown in the round of each number (index 1...20).
    public var attempts = [Int](repeating: 0, count: 21)
    /// Darts that hit the round's number (index 1...20).
    public var hits = [Int](repeating: 0, count: 21)

    public init() {}

    public mutating func add(_ other: ShanghaiCounters) {
        totalScore += other.totalScore
        games += other.games
        bestScore = max(bestScore, other.bestScore)
        shanghais += other.shanghais
        for i in attempts.indices {
            attempts[i] += other.attempts[i]
            hits[i] += other.hits[i]
        }
    }
}

/// The Double or Nothing counters of one player.
public struct DoubleOrNothingCounters: Hashable, Sendable {
    public var games = 0
    /// The rounds of the games (one visit each).
    public var rounds = 0
    /// The sum of the game totals, and the best game total.
    public var totalScore = 0
    public var bestScore = 0
    /// The visits that banked a pot, and the highest banked pot.
    public var banks = 0
    public var bestBank = 0
    /// The darts at a double to double the pot (dart 2 and 3), and the darts of them that hit.
    public var riskDarts = 0
    public var riskHits = 0

    public init() {}

    public mutating func add(_ other: DoubleOrNothingCounters) {
        games += other.games
        rounds += other.rounds
        totalScore += other.totalScore
        bestScore = max(bestScore, other.bestScore)
        banks += other.banks
        bestBank = max(bestBank, other.bestBank)
        riskDarts += other.riskDarts
        riskHits += other.riskHits
    }
}

/// The Colours counters of one player.
public struct ColoursCounters: Hashable, Sendable {
    /// The sum of the game totals.
    public var totalScore = 0
    public var games = 0
    /// The rounds of the games (the configured rounds of each game).
    public var rounds = 0
    public var bestScore = 0
    /// The darts of the player in Colours games.
    public var darts = 0
    /// The darts that hit the colour of their round.
    public var colourHits = 0

    public init() {}

    public mutating func add(_ other: ColoursCounters) {
        totalScore += other.totalScore
        games += other.games
        rounds += other.rounds
        bestScore = max(bestScore, other.bestScore)
        darts += other.darts
        colourHits += other.colourHits
    }
}

/// The Checkout Clash counters of one player.
public struct CheckoutClashCounters: Hashable, Sendable {
    public var games = 0
    /// The completed visits: one for each round.
    public var visits = 0
    /// The visits that finished the target.
    public var checkouts = 0
    /// The rounds with points (the lowest score left).
    public var roundWins = 0
    /// The sum of the scores left after the visits (the target after a bust).
    public var leftTotal = 0
    /// The sum of the targets of the visits.
    public var targetTotal = 0
    /// The highest target that the player finished.
    public var highestCheckout = 0

    public init() {}

    public mutating func add(_ other: CheckoutClashCounters) {
        games += other.games
        visits += other.visits
        checkouts += other.checkouts
        roundWins += other.roundWins
        leftTotal += other.leftTotal
        targetTotal += other.targetTotal
        highestCheckout = max(highestCheckout, other.highestCheckout)
    }
}

/// The Dart Cartographer counters of one player.
public struct CartographerCounters: Hashable, Sendable {
    public var games = 0
    /// The wedges that the player claimed.
    public var wedges = 0
    /// The darts of the player.
    public var darts = 0
    /// The longest chain at the end of each game, added up.
    public var chainTotal = 0
    /// The longest chain of one game.
    public var bestChain = 0

    public init() {}

    public mutating func add(_ other: CartographerCounters) {
        games += other.games
        wedges += other.wedges
        darts += other.darts
        chainTotal += other.chainTotal
        bestChain = max(bestChain, other.bestChain)
    }
}

/// The Heist counters of one player. All players of a game share the result of the team.
public struct HeistCounters: Hashable, Sendable {
    public var games = 0
    /// The games where the team opened all locks.
    public var cracked = 0
    /// The locks that the team opened, and the locks of the games.
    public var locksOpened = 0
    public var locks = 0
    /// The darts of the player, and the darts of the player that gave a mark.
    public var darts = 0
    public var markDarts = 0

    public init() {}

    public mutating func add(_ other: HeistCounters) {
        games += other.games
        cracked += other.cracked
        locksOpened += other.locksOpened
        locks += other.locks
        darts += other.darts
        markDarts += other.markDarts
    }
}

/// The Klockan counters of one player.
public struct KlockanCounters: Hashable, Sendable {
    /// The darts used for each finish.
    public var finishDarts: [Int] = []
    /// Darts thrown at each target (index 1...20, 21 for the bull).
    public var attempts = [Int](repeating: 0, count: 22)
    /// Darts that hit the target (index 1...20, 21 for the bull).
    public var hits = [Int](repeating: 0, count: 22)

    public init() {}

    public mutating func add(_ other: KlockanCounters) {
        finishDarts += other.finishDarts
        for i in attempts.indices {
            attempts[i] += other.attempts[i]
            hits[i] += other.hits[i]
        }
    }
}

/// The Treben counters of one player.
public struct TrebenCounters: Hashable, Sendable {
    public var games = 0
    /// The sum of the visit totals of complete visits.
    public var points = 0
    /// The darts of complete visits.
    public var darts = 0
    /// Complete visits that had a score to beat (the first visit of a game has none).
    public var visitsWithTarget = 0
    /// Visits with a score to beat that kept the life.
    public var visitsBeaten = 0
    public var livesLost = 0
    /// Games with lives (not King of the Hill), for the lives lost per game.
    public var livesGames = 0
    /// The highest visit total.
    public var highestVisit = 0

    public init() {}

    public mutating func add(_ other: TrebenCounters) {
        games += other.games
        points += other.points
        darts += other.darts
        visitsWithTarget += other.visitsWithTarget
        visitsBeaten += other.visitsBeaten
        livesLost += other.livesLost
        livesGames += other.livesGames
        highestVisit = max(highestVisit, other.highestVisit)
    }
}

/// The analysis of one player in one game.
public struct PlayerGameAnalysis: Hashable, Sendable {
    public var playerID: UUID
    /// The place (1 for 1st), or `nil` if the game ended before the player got a place.
    public var place: Int?
    public var darts = 0
    /// The count of each segment, indexed by `Segment.statsIndex`.
    public var segmentCounts = [Int](repeating: 0, count: 64)
    /// The visits of the player in throw order (1 to 3 darts each).
    public var visits: [[Segment]] = []
    public var x01: X01Counters?
    public var cricket: CricketCounters?
    public var shanghai: ShanghaiCounters?
    public var klockan: KlockanCounters?
    public var treben: TrebenCounters?
    public var colours: ColoursCounters?
    /// The Showdown counters: the Klockan counters, with the target of the round's twist.
    public var showdown: KlockanCounters?
    public var checkoutClash: CheckoutClashCounters?
    public var cartographer: CartographerCounters?
    public var heist: HeistCounters?
    public var doubleOrNothing: DoubleOrNothingCounters?
    /// The result of a training game (drill, checkout trainer, scoring drill).
    public var training: TrainingCounters?
    /// The darts with a known or suggested target, in throw order (`TargetLevel`).
    public var targetedDarts: [TargetedDart] = []
    /// The X01 visits of the player in throw order. Empty for other modes.
    public var x01Visits: [X01VisitSummary] = []
    /// The X01 legs that the player played, in leg order: true for a won leg.
    public var x01LegOutcomes: [Bool] = []

    public var isWinner: Bool { place == 1 }

    /// The darts with a known double ring (K level: Klockan "Doubles only", training).
    public var knownDoubleDarts: [TargetedDart] {
        targetedDarts.filter { $0.level == .known && $0.target.ring == .double }
    }
}

/// The phase of an X01 visit at its start (`docs/STATS_DEFINITIONS.md` §1.5).
public enum X01Phase: String, Hashable, Sendable {
    /// The player did not open yet (Double In, Master In).
    case notOpened
    /// More than 170 left.
    case scoring
    /// 170 or less left, but no route with 3 darts (for example 169 with Double Out).
    case setup
    /// A route with 3 darts exists under the out rule.
    case finish

    /// The phase of a visit that starts with `remaining`.
    public static func of(remaining: Int, opened: Bool, outRule: OutRule) -> X01Phase {
        guard opened else { return .notOpened }
        if remaining > CheckoutCalculator.maximumFinish { return .scoring }
        return CheckoutCalculator.route(remaining: remaining, dartsLeft: 3, outRule: outRule) != nil ? .finish : .setup
    }
}

/// One X01 visit of a player, for the statistics that need visits (consistency, records, checkout ranges).
public struct X01VisitSummary: Hashable, Sendable {
    public var setIndex: Int
    public var legIndex: Int
    /// The remaining score at the start of the visit.
    public var startRemaining: Int
    public var phase: X01Phase
    /// The darts of the visit (1 to 3).
    public var darts: Visit
    /// The points of the visit under the X01 rules: 0 for a bust and for darts before the opening.
    public var points: Int
    public var isBust: Bool
    /// True if the visit finished the leg, also a finish for a later place in play on.
    public var isCheckout: Bool
    /// True if, at the start of the visit, another player without a place was in the finish phase.
    public var opponentOnFinish: Bool

    /// True if the visit won the leg (the first finish of the leg, not a finish for a later place).
    public var winsLeg = false

    /// True for a visit with 3 darts.
    public var isComplete: Bool { darts.count == 3 }
}

/// The analysis of one completed game. The statistics add the analyses of the filtered games.
public struct GameAnalysis: Hashable, Sendable {
    public var gameID: UUID
    public var modeID: String
    public var date: Date
    /// The start score of an X01 game, else `nil`.
    public var x01StartScore: Int?
    /// The out rule of an X01 game, else `nil`.
    public var x01OutRule: OutRule? = nil
    /// The players in throw order.
    public var players: [PlayerGameAnalysis]
    /// The handicap start scores of an X01 game in throw order, else `nil` (`X01Config.startScores`).
    public var x01StartScores: [Int]? = nil

    /// The analysis of one player, or `nil` if the player did not play.
    public func player(_ id: UUID) -> PlayerGameAnalysis? { players.first { $0.playerID == id } }

    /// The start score of a player in an X01 game: the handicap start score, else the start score of the game.
    /// The filter, the records and leg consistency use the base `x01StartScore`; handicap legs have no leg length.
    public func x01StartScore(of playerID: UUID) -> Int? {
        guard let scores = x01StartScores, let index = players.firstIndex(where: { $0.playerID == playerID }),
              scores.indices.contains(index) else { return x01StartScore }
        return scores[index]
    }

    /// True for a training game (`docs/STATS_DEFINITIONS.md` §1.8).
    public var isTraining: Bool { TrainingModes.ids.contains(modeID) }

    /// True for a co-operative game (The Heist): the players are a team, not opponents. Head-to-head leaves it out.
    public var isCoop: Bool { modeID == HeistState.modeID }
}

extension GameAnalysis {
    /// Analyses a completed game: the app replays the dart log with the engine of the mode.
    /// Returns `nil` for an unknown mode or a configuration that is not valid.
    public static func analyze(_ input: StatsGameInput) -> GameAnalysis? {
        let decoder = JSONDecoder()
        switch input.modeID {
        case X01State.modeID:
            guard let config = try? decoder.decode(X01Config.self, from: input.configData) else { return nil }
            return analyzeX01(input, config: config)
        case CricketState.modeID:
            guard let config = try? decoder.decode(CricketConfig.self, from: input.configData) else { return nil }
            return analyzeCricket(input, config: config)
        case ShanghaiState.modeID:
            guard let config = try? decoder.decode(ShanghaiConfig.self, from: input.configData) else { return nil }
            return analyzeShanghai(input, config: config)
        case KlockanState.modeID:
            guard let config = try? decoder.decode(KlockanConfig.self, from: input.configData) else { return nil }
            return analyzeKlockan(input, config: config)
        case TrebenState.modeID:
            guard let config = try? decoder.decode(TrebenConfig.self, from: input.configData) else { return nil }
            return analyzeTreben(input, config: config)
        case ColoursState.modeID:
            guard let config = try? decoder.decode(ColoursConfig.self, from: input.configData) else { return nil }
            return analyzeColours(input, config: config)
        case ShowdownState.modeID:
            guard let config = try? decoder.decode(ShowdownConfig.self, from: input.configData) else { return nil }
            return analyzeShowdown(input, config: config)
        case CheckoutClashState.modeID:
            guard let config = try? decoder.decode(CheckoutClashConfig.self, from: input.configData) else { return nil }
            return analyzeCheckoutClash(input, config: config)
        case CartographerState.modeID:
            guard let config = try? decoder.decode(CartographerConfig.self, from: input.configData) else { return nil }
            return analyzeCartographer(input, config: config)
        case HeistState.modeID:
            guard let config = try? decoder.decode(HeistConfig.self, from: input.configData) else { return nil }
            return analyzeHeist(input, config: config)
        case DoubleOrNothingState.modeID:
            guard let config = try? decoder.decode(DoubleOrNothingConfig.self, from: input.configData) else { return nil }
            return analyzeDoubleOrNothing(input, config: config)
        case DrillState.modeID:
            guard let config = try? decoder.decode(DrillConfig.self, from: input.configData) else { return nil }
            return analyzeDrill(input, config: config)
        case CheckoutTrainerState.modeID:
            guard let config = try? decoder.decode(CheckoutTrainerConfig.self, from: input.configData) else { return nil }
            return analyzeCheckoutTrainer(input, config: config)
        case ScoringDrillState.modeID:
            guard let config = try? decoder.decode(ScoringDrillConfig.self, from: input.configData) else { return nil }
            return analyzeScoringDrill(input, config: config)
        default:
            return nil
        }
    }

    /// The common part: places, darts, segment counts and visits. `perDart` adds the mode counters.
    private static func analyzeCommon<G: DartGame>(_ input: StatsGameInput, config: G.Config, as _: G.Type,
                                                   x01StartScore: Int? = nil,
                                                   x01OutRule: OutRule? = nil,
                                                   perDart: (inout [PlayerGameAnalysis], G, Segment, GameDartOutcome) -> Void,
                                                   finish: (inout [PlayerGameAnalysis], G) -> Void) -> GameAnalysis? {
        guard config.isValid(playerCount: input.playerIDs.count), G.playerCountRange.contains(input.playerIDs.count)
        else { return nil }
        var state = G(config: config, playerCount: input.playerIDs.count)
        var players = input.playerIDs.map { PlayerGameAnalysis(playerID: $0) }
        var lastVisitKey: DartPosition?
        for (index, segment) in input.darts.enumerated() {
            let before = state
            guard let outcome = state.play(segment) else { break }
            let p = outcome.position.playerIndex
            players[p].darts += 1
            players[p].segmentCounts[segment.statsIndex] += 1
            var key = outcome.position
            key.dartInVisit = 0
            if key == lastVisitKey, !players[p].visits.isEmpty {
                players[p].visits[players[p].visits.count - 1].append(segment)
            } else {
                players[p].visits.append([segment])
            }
            lastVisitKey = key
            perDart(&players, before, segment, outcome)
            // Double or Nothing: the player banked after this dart.
            if input.banks.contains(index) { _ = state.bank() }
        }
        for i in players.indices { players[i].place = state.place(of: i) }
        finish(&players, state)
        return GameAnalysis(gameID: input.id, modeID: input.modeID, date: input.date,
                            x01StartScore: x01StartScore, x01OutRule: x01OutRule, players: players)
    }

    // MARK: - X01

    private static func analyzeX01(_ input: StatsGameInput, config: X01Config) -> GameAnalysis? {
        let checkoutGame = config.outRule != .straight
        // The darts of the current visit and of the current leg, for busts and the first 9 darts.
        struct VisitDart { var points: Int }
        var visitDarts: [VisitDart] = []
        var legDarts: [Int: Int] = [:] // player index -> darts counted for first 9 in this leg
        var legKey: (set: Int, leg: Int)?
        struct PlayedLeg: Hashable { var player: Int, set: Int, leg: Int }
        var playedLegs = Set<PlayedLeg>()
        var openVisit: X01VisitSummary? // the summary of the visit in progress
        var first9Pending: [(player: Int, points: Int)] = [] // darts of the current visit within the first 9
        var openVisitPlayer: Int? // the player of a visit that did not end yet
        var trailedLegs = Set<PlayedLeg>() // C7-LEG: the player trailed by 100+ with the leader on a finish
        var trailedGame = Set<Int>() // C7-GAME: the player trailed by 2 legs (1 set)

        var analysis = analyzeCommon(input, config: config, as: X01State.self, x01StartScore: config.startScore,
                             x01OutRule: config.outRule, perDart: { players, before, segment, outcome in
            let p = outcome.position.playerIndex
            if players[p].x01 == nil { players[p].x01 = X01Counters() }
            let position = outcome.position
            if legKey.map({ $0.set != position.setIndex || $0.leg != position.legIndex }) ?? true {
                legKey = (position.setIndex, position.legIndex)
                legDarts = [:]
                // All players without a place at the start of the leg play the leg, also if the leg
                // ends before their first dart.
                for i in players.indices where !before.isPlaced(i) {
                    playedLegs.insert(PlayedLeg(player: i, set: position.setIndex, leg: position.legIndex))
                }
            }
            let remaining = before.players[p].remaining
            let opened = before.players[p].hasOpened
            if position.dartInVisit == 0 {
                // C7: the deficits of all players at the start of each visit.
                let active = players.indices.filter { !before.isPlaced($0) }
                for i in active {
                    let others = active.filter { $0 != i }
                    // With a handicap the start scores differ, so a deficit in a leg is no comeback.
                    if !config.hasHandicap, let leader = others.min(by: { before.players[$0].remaining < before.players[$1].remaining }),
                       before.players[i].remaining - before.players[leader].remaining >= 100,
                       X01Phase.of(remaining: before.players[leader].remaining, opened: before.players[leader].hasOpened,
                                   outRule: config.outRule) == .finish {
                        trailedLegs.insert(PlayedLeg(player: i, set: position.setIndex, leg: position.legIndex))
                    }
                    if before.placements.isEmpty, let best = others.map({
                        config.format.sets == nil ? before.players[$0].legsWon : before.players[$0].setsWon }).max() {
                        let mine = config.format.sets == nil ? before.players[i].legsWon : before.players[i].setsWon
                        if best - mine >= (config.format.sets == nil ? 2 : 1) { trailedGame.insert(i) }
                    }
                }
                visitDarts = []
                first9Pending = []
                let opponentOnFinish = players.indices.contains { i in
                    i != p && !before.isPlaced(i)
                        && X01Phase.of(remaining: before.players[i].remaining, opened: before.players[i].hasOpened,
                                       outRule: config.outRule) == .finish
                }
                openVisit = X01VisitSummary(setIndex: position.setIndex, legIndex: position.legIndex,
                                            startRemaining: remaining,
                                            phase: X01Phase.of(remaining: remaining, opened: opened, outRule: config.outRule),
                                            darts: Visit(), points: 0, isBust: false, isCheckout: false,
                                            opponentOnFinish: opponentOnFinish)
            }
            openVisit?.darts.append(segment)
            var counters = players[p].x01!
            counters.darts += 1

            // A dart at a finish: one dart could finish under the out rule (and open, if needed).
            var atOneDartFinish = false
            let stored = input.suggestedTargets?[before.dartCount]
            if checkoutGame {
                let canFinish = Segment.allScoring.contains {
                    $0.score == remaining && config.outRule.finishes(with: $0) && (opened || config.inRule.opens(with: $0))
                }
                if canFinish {
                    counters.finishDarts += 1
                    if let target = finishingDouble(remaining: remaining, stored: stored) {
                        let index = target == .bull ? 25 : remaining / 2
                        counters.doubleAttempts[index] += 1
                        if segment == target { counters.doubleHits[index] += 1 }
                        atOneDartFinish = true
                        players[p].targetedDarts.append(TargetedDart(segment: segment, target: Target(segment: target)!,
                                                                     source: .oneDartFinish,
                                                                     dartInVisit: position.dartInVisit))
                    }
                }
            }
            // A stored suggestion (the route that the game screen showed), unless the dart already has the
            // finishing double as its target.
            if !atOneDartFinish, let stored, let target = Target(segment: stored) {
                players[p].targetedDarts.append(TargetedDart(segment: segment, target: target, source: .shownRoute,
                                                             dartInVisit: position.dartInVisit))
            }

            // The first 9 darts of the leg.
            let counted = legDarts[p, default: 0]
            if counted < 9 {
                legDarts[p] = counted + 1
                counters.first9Darts += 1
                first9Pending.append((p, outcome.points))
            }

            if opened, remaining > CheckoutCalculator.maximumFinish, case .triple(let n) = segment {
                counters.scoringTriples[n] += 1
            }

            visitDarts.append(VisitDart(points: outcome.points))
            openVisitPlayer = p
            let visitEnded: Bool
            switch outcome.event {
            case .bust:
                counters.busts += 1
                visitEnded = true
                first9Pending = [] // A busted visit scores 0, also in the first 9 darts.
            case .legWon, .setWon, .gameWon, .placed:
                visitEnded = true
            case .scored, .playerFinished, .lifeLost, .knockedOut, .attemptFailed, .pointScored, .claimed:
                visitEnded = position.dartInVisit == 2
            }
            if visitEnded, var visit = openVisit {
                visit.isBust = outcome.event == .bust
                visit.points = visit.isBust ? 0 : visitDarts.reduce(0) { $0 + $1.points }
                visit.isCheckout = [.legWon, .setWon, .gameWon, .placed].contains(outcome.event)
                players[p].x01Visits.append(visit)
                openVisit = nil
            }
            if visitEnded {
                if outcome.event != .bust {
                    let visitPoints = visitDarts.reduce(0) { $0 + $1.points }
                    counters.points += visitPoints
                    counters.first9Points += first9Pending.reduce(0) { $0 + $1.points }
                    if visitDarts.count == 3 {
                        switch visitPoints {
                        case 60...99: counters.visits60to99 += 1
                        case 100...139: counters.visits100to139 += 1
                        case 140...179: counters.visits140to179 += 1
                        case 180: counters.visits180 += 1
                        default: break
                        }
                    }
                    counters.highestVisit = max(counters.highestVisit, visitPoints)
                }
                first9Pending = []
                openVisitPlayer = nil
            }
            players[p].x01 = counters
        }, finish: { players, state in
            // A visit that did not end (the game ended during play on): its points count.
            if let p = openVisitPlayer {
                players[p].x01?.points += visitDarts.reduce(0) { $0 + $1.points }
                players[p].x01?.first9Points += first9Pending.reduce(0) { $0 + $1.points }
                if var visit = openVisit {
                    visit.points = visitDarts.reduce(0) { $0 + $1.points }
                    players[p].x01Visits.append(visit)
                }
            }
            // The first result of a set and leg is its winner. A later result of the same leg is a play-on finish
            // (a later place): it is a finish (checkout %), but no won leg (owner decision after Phase 5).
            var decidedLegs = Set<PlayedLeg>()
            var legWinners: [PlayedLeg: Bool] = [:]
            for result in state.legResults {
                let wins = decidedLegs.insert(PlayedLeg(player: 0, set: result.setIndex, leg: result.legIndex)).inserted
                var counters = players[result.winnerIndex].x01 ?? X01Counters()
                if checkoutGame { counters.checkoutLegs += 1 }
                defer { players[result.winnerIndex].x01 = counters }
                guard wins else { continue }
                legWinners[PlayedLeg(player: result.winnerIndex, set: result.setIndex, leg: result.legIndex)] = true
                if let index = players[result.winnerIndex].x01Visits.lastIndex(where: {
                    $0.isCheckout && $0.setIndex == result.setIndex && $0.legIndex == result.legIndex
                }) {
                    players[result.winnerIndex].x01Visits[index].winsLeg = true
                }
                counters.legsWon += 1
                // A handicap leg has another length: it stays out of the leg-length values.
                if !config.hasHandicap { counters.wonLegDarts.append(result.winnerDarts) }
                counters.highestCheckout = max(counters.highestCheckout, result.checkout)
                if trailedLegs.contains(PlayedLeg(player: result.winnerIndex, set: result.setIndex, leg: result.legIndex)) {
                    counters.comebackLegs += 1
                }
            }
            if let winner = state.winnerIndex, trailedGame.contains(winner) {
                players[winner].x01?.comebackGames += 1
            }
            let winners = legWinners
            for leg in playedLegs.sorted(by: { ($0.set, $0.leg) < ($1.set, $1.leg) }) {
                let p = leg.player
                if players[p].x01 == nil { players[p].x01 = X01Counters() }
                players[p].x01?.legsPlayed += 1
                players[p].x01LegOutcomes.append(winners[leg] != nil)
            }
        })
        analysis?.x01StartScores = config.startScores
        return analysis
    }

    // MARK: - Cricket

    private static func analyzeCricket(_ input: StatsGameInput, config: CricketConfig) -> GameAnalysis? {
        analyzeCommon(input, config: config, as: CricketState.self, perDart: { players, _, segment, outcome in
            let p = outcome.position.playerIndex
            var counters = players[p].cricket ?? CricketCounters()
            let marks = CricketTarget.marks(of: segment)
            counters.darts += 1
            counters.marks += marks
            if let target = CricketTarget.index(of: segment) {
                counters.targetHits += 1
                counters.marksPerTarget[target] += marks
            }
            players[p].cricket = counters
        }, finish: { players, _ in
            // Mark rounds from the complete visits of each player (one visit is one round).
            for i in players.indices {
                for visit in players[i].visits {
                    let marks = visit.reduce(0) { $0 + CricketTarget.marks(of: $1) }
                    if (5...9).contains(marks) { players[i].cricket?.markRounds[marks] += 1 }
                }
            }
        })
    }

    // MARK: - Shanghai

    private static func analyzeShanghai(_ input: StatsGameInput, config: ShanghaiConfig) -> GameAnalysis? {
        analyzeCommon(input, config: config, as: ShanghaiState.self, perDart: { players, _, segment, outcome in
            let p = outcome.position.playerIndex
            var counters = players[p].shanghai ?? ShanghaiCounters()
            let number = outcome.position.visitIndex + 1
            counters.attempts[number] += 1
            if segment.number == number { counters.hits[number] += 1 }
            players[p].shanghai = counters
            players[p].targetedDarts.append(TargetedDart(segment: segment, target: Target(number: number), source: .mode,
                                                         dartInVisit: outcome.position.dartInVisit))
        }, finish: { players, state in
            for i in players.indices {
                var counters = players[i].shanghai ?? ShanghaiCounters()
                counters.games = 1
                counters.totalScore = state.players[i].total
                counters.bestScore = state.players[i].total
                counters.shanghais = state.shanghaiPlayerIndices.filter { $0 == i }.count
                players[i].shanghai = counters
            }
        })
    }

    // MARK: - Colours

    /// The colour is no single segment, so the darts have no known target (`TargetLevel`).
    private static func analyzeColours(_ input: StatsGameInput, config: ColoursConfig) -> GameAnalysis? {
        analyzeCommon(input, config: config, as: ColoursState.self, perDart: { players, before, segment, _ in
            let p = before.currentPlayerIndex
            var counters = players[p].colours ?? ColoursCounters()
            counters.darts += 1
            if BoardColour(of: segment) == before.colour { counters.colourHits += 1 }
            players[p].colours = counters
        }, finish: { players, state in
            for i in players.indices {
                var counters = players[i].colours ?? ColoursCounters()
                counters.games = 1
                counters.rounds = config.rounds
                counters.totalScore = state.players[i].total
                counters.bestScore = state.players[i].total
                players[i].colours = counters
            }
        })
    }

    // MARK: - Klockan

    private static func analyzeKlockan(_ input: StatsGameInput, config: KlockanConfig) -> GameAnalysis? {
        analyzeCommon(input, config: config, as: KlockanState.self, perDart: { players, before, segment, outcome in
            let p = outcome.position.playerIndex
            var counters = players[p].klockan ?? KlockanCounters()
            let target = before.players[p].target
            if target <= KlockanState.bullTarget {
                counters.attempts[target] += 1
                if outcome.points > 0 { counters.hits[target] += 1 }
                players[p].targetedDarts.append(TargetedDart(segment: segment, target: config.dartTarget(for: target),
                                                             source: .mode, dartInVisit: outcome.position.dartInVisit))
            }
            players[p].klockan = counters
        }, finish: { players, state in
            for i in players.indices {
                var counters = players[i].klockan ?? KlockanCounters()
                if let darts = state.players[i].finishedAfterDarts { counters.finishDarts.append(darts) }
                players[i].klockan = counters
            }
        })
    }

    // MARK: - Showdown

    /// As Klockan. The ring of a target is known in the rounds with the twist Doubles only or Triples only.
    private static func analyzeShowdown(_ input: StatsGameInput, config: ShowdownConfig) -> GameAnalysis? {
        analyzeCommon(input, config: config, as: ShowdownState.self, perDart: { players, before, segment, outcome in
            let p = outcome.position.playerIndex
            var counters = players[p].showdown ?? KlockanCounters()
            let target = before.players[p].target
            if target <= KlockanState.bullTarget {
                counters.attempts[target] += 1
                if outcome.points > 0 { counters.hits[target] += 1 }
                players[p].targetedDarts.append(TargetedDart(segment: segment, target: before.roundConfig.dartTarget(for: target),
                                                             source: .mode, dartInVisit: outcome.position.dartInVisit))
            }
            players[p].showdown = counters
        }, finish: { players, state in
            for i in players.indices {
                var counters = players[i].showdown ?? KlockanCounters()
                if let darts = state.players[i].finishedAfterDarts { counters.finishDarts.append(darts) }
                players[i].showdown = counters
            }
        })
    }

    // MARK: - Checkout Clash

    /// The counters come from the results of the rounds. A round that the game did not complete does not count.
    private static func analyzeCheckoutClash(_ input: StatsGameInput, config: CheckoutClashConfig) -> GameAnalysis? {
        analyzeCommon(input, config: config, as: CheckoutClashState.self, perDart: { _, _, _, _ in },
                      finish: { players, state in
            for i in players.indices {
                var counters = CheckoutClashCounters()
                counters.games = 1
                for round in 0..<state.round {
                    guard let result = state.players[i].results[round] else { continue }
                    let target = state.targets[round]
                    counters.visits += 1
                    counters.leftTotal += result.left
                    counters.targetTotal += target
                    if result.points > 0 { counters.roundWins += 1 }
                    if result.isCheckout {
                        counters.checkouts += 1
                        counters.highestCheckout = max(counters.highestCheckout, target)
                    }
                }
                players[i].checkoutClash = counters
            }
        })
    }

    // MARK: - Dart Cartographer

    private static func analyzeCartographer(_ input: StatsGameInput, config: CartographerConfig) -> GameAnalysis? {
        analyzeCommon(input, config: config, as: CartographerState.self, perDart: { _, _, _, _ in },
                      finish: { players, state in
            for i in players.indices {
                var counters = CartographerCounters()
                counters.games = 1
                counters.wedges = state.wedges(of: i).count
                counters.darts = players[i].darts
                counters.chainTotal = state.longestChain(of: i)
                counters.bestChain = counters.chainTotal
                players[i].cartographer = counters
            }
        })
    }

    // MARK: - Double or Nothing

    /// The counters come from the state at the end (the banks are part of the replay). The darts have no known target.
    private static func analyzeDoubleOrNothing(_ input: StatsGameInput, config: DoubleOrNothingConfig) -> GameAnalysis? {
        analyzeCommon(input, config: config, as: DoubleOrNothingState.self, perDart: { _, _, _, _ in
        }, finish: { players, state in
            for i in players.indices {
                let player = state.players[i]
                var counters = DoubleOrNothingCounters()
                counters.games = 1
                counters.rounds = config.rounds
                counters.totalScore = player.total
                counters.bestScore = player.total
                counters.banks = player.banks
                counters.bestBank = player.bestBank
                counters.riskDarts = player.riskDarts
                counters.riskHits = player.riskHits
                players[i].doubleOrNothing = counters
            }
        })
    }

    // MARK: - The Heist

    /// The lock is a known target number (any ring), as in Shanghai.
    private static func analyzeHeist(_ input: StatsGameInput, config: HeistConfig) -> GameAnalysis? {
        analyzeCommon(input, config: config, as: HeistState.self, perDart: { players, before, segment, outcome in
            let p = outcome.position.playerIndex
            var counters = players[p].heist ?? HeistCounters()
            counters.darts += 1
            if outcome.points > 0 { counters.markDarts += 1 }
            players[p].heist = counters
            if let target = before.currentTarget {
                players[p].targetedDarts.append(TargetedDart(segment: segment, target: Target(number: target, ring: nil),
                                                             source: .mode, dartInVisit: outcome.position.dartInVisit))
            }
        }, finish: { players, state in
            for i in players.indices {
                var counters = players[i].heist ?? HeistCounters()
                counters.games = 1
                counters.cracked = state.isCracked ? 1 : 0
                counters.locksOpened = state.lockIndex
                counters.locks = state.targets.count
                players[i].heist = counters
            }
        })
    }

    // MARK: - Treben

    private static func analyzeTreben(_ input: StatsGameInput, config: TrebenConfig) -> GameAnalysis? {
        analyzeCommon(input, config: config, as: TrebenState.self, perDart: { players, before, segment, outcome in
            let p = outcome.position.playerIndex
            var counters = players[p].treben ?? TrebenCounters()
            // Count a visit when its last dart lands, so that a visit that the game did not complete does not count.
            if outcome.position.dartInVisit == 2 {
                let total = before.currentVisit.points + segment.score
                counters.points += total
                counters.darts += 3
                counters.highestVisit = max(counters.highestVisit, total)
                if before.scoreToBeat != nil {
                    counters.visitsWithTarget += 1
                    if before.keepsLife(with: total) {
                        counters.visitsBeaten += 1
                    } else if before.config.variant == .lives {
                        counters.livesLost += 1
                    }
                }
            }
            players[p].treben = counters
        }, finish: { players, _ in
            for i in players.indices {
                var counters = players[i].treben ?? TrebenCounters()
                counters.games = 1
                if config.variant == .lives { counters.livesGames = 1 }
                players[i].treben = counters
            }
        })
    }

    /// The target of a dart at a one-dart finish with a double (§1.4): the finishing double (D1–D20, or the
    /// bull at 50), unless the screen showed another dart (for example 10 D20 from 50 with 3 darts). Then the
    /// shown dart is the target, and the dart is no attempt at the double (owner decision 2026-12-02).
    static func finishingDouble(remaining: Int, stored: Segment?) -> Segment? {
        let target: Segment? = remaining == 50 ? .bull
            : (remaining <= 40 && remaining % 2 == 0 && remaining >= 2 ? .double(remaining / 2) : nil)
        guard let target, stored == nil || stored == target else { return nil }
        return target
    }

    // MARK: - Training

    private static func analyzeDrill(_ input: StatsGameInput, config: DrillConfig) -> GameAnalysis? {
        let mode: TrainingMode = switch config.kind {
        case .daily: .daily(challengeID: config.challengeID ?? "", day: config.day ?? 0)
        case .targetPractice: .targetPractice
        case .threeDart: .threeDart(config.difficulty ?? .easy)
        }
        return analyzeCommon(input, config: config, as: DrillState.self, perDart: { players, before, segment, outcome in
            guard let target = before.target, let known = Target(segment: target) else { return }
            var counters = players[0].training ?? TrainingCounters(mode: mode)
            counters.darts += 1
            counters.score += outcome.points
            if outcome.points == DrillState.exactHitPoints { counters.exactHits += 1 }
            players[0].training = counters
            players[0].targetedDarts.append(TargetedDart(segment: segment, target: known, source: .mode,
                                                         dartInVisit: outcome.position.dartInVisit))
        }, finish: { players, _ in
            if players[0].training == nil { players[0].training = TrainingCounters(mode: mode) }
        })
    }

    private static func analyzeCheckoutTrainer(_ input: StatsGameInput, config: CheckoutTrainerConfig) -> GameAnalysis? {
        let mode = TrainingMode.checkout(difficulty: config.difficulty, dartLimit: config.dartLimit, outRule: config.outRule)
        return analyzeCommon(input, config: config, as: CheckoutTrainerState.self, perDart: { players, before, segment, outcome in
            var counters = players[0].training ?? TrainingCounters(mode: mode)
            counters.darts += 1
            players[0].training = counters
            // The same targets as X01 (§1.4): the finishing double at a one-dart finish, unless the screen
            // showed another dart; else the shown dart.
            let stored = input.suggestedTargets?[before.dartCount]
            if config.outRule != .straight, let double = finishingDouble(remaining: before.remaining, stored: stored) {
                players[0].targetedDarts.append(TargetedDart(segment: segment, target: Target(segment: double)!,
                                                             source: .oneDartFinish, dartInVisit: outcome.position.dartInVisit))
            } else if let stored, let target = Target(segment: stored) {
                players[0].targetedDarts.append(TargetedDart(segment: segment, target: target, source: .shownRoute,
                                                             dartInVisit: outcome.position.dartInVisit))
            }
        }, finish: { players, state in
            var counters = players[0].training ?? TrainingCounters(mode: mode)
            counters.attempts = state.attempts
            counters.score = state.finishedCount
            players[0].training = counters
        })
    }

    private static func analyzeScoringDrill(_ input: StatsGameInput, config: ScoringDrillConfig) -> GameAnalysis? {
        let mode = TrainingMode.scoring(targetAverage: config.targetAverage)
        return analyzeCommon(input, config: config, as: ScoringDrillState.self, perDart: { players, _, _, outcome in
            var counters = players[0].training ?? TrainingCounters(mode: mode)
            counters.darts += 1
            counters.score += outcome.points
            players[0].training = counters
        }, finish: { players, _ in
            if players[0].training == nil { players[0].training = TrainingCounters(mode: mode) }
        })
    }
}
