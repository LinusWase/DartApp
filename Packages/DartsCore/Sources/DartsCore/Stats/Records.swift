import Foundation

/// The personal records and first-time achievements (`docs/STATS_DEFINITIONS.md` §3.2). X01 only.
public enum RecordKind: String, Hashable, Sendable, CaseIterable {
    /// `REC-GAVG`: the best 3-dart average of one game, per start score.
    case gameAverage
    /// `REC-SAVG`: the best 3-dart average of one session (all X01 games of the day).
    case sessionAverage
    /// `REC-HV`: the highest visit.
    case highestVisit
    /// `REC-HCO`: the highest checkout.
    case highestCheckout
    /// `REC-BEST`: the fewest darts in a won leg, per start score.
    case bestLeg
    /// `REC-S180`: the most 180s in a session.
    case session180s
    /// `REC-S100`: the most visits with 100 or more points in a session.
    case session100s
    /// `REC-DSTREAK`: the longest run of hits at a one-dart finish double.
    case doubleStreak
    /// `REC-LSTREAK`: the longest run of won legs, in games with 2 or more players.
    case legStreak
    /// `ACH-FIRST180`: the first 180.
    case first180
    /// `ACH-FIRST100CO`: the first checkout of 100 or more.
    case first100Checkout

    /// True if a lower value is better.
    public var lowerIsBetter: Bool { self == .bestLeg }

    /// True for a first-time achievement (it happens one time only).
    public var isFirstTime: Bool { self == .first180 || self == .first100Checkout }

    /// True if the record has one value for each X01 start score.
    public var isPerStartScore: Bool { self == .gameAverage || self == .bestLeg }
}

/// The moment when a player set a record: the game, and the new value. In `PersonalRecords.best` it can also be
/// the first value of a record (`previous` is `nil`).
public struct RecordEvent: Hashable, Sendable {
    public var kind: RecordKind
    /// The value: an average, points, darts or a count. For a first-time achievement: the points (180, the checkout).
    public var value: Double
    /// The value before, or `nil` for a first-time achievement.
    public var previous: Double?
    public var gameID: UUID
    public var date: Date
    /// The start score for the records per start score, else `nil`.
    public var startScore: Int?

    public init(kind: RecordKind, value: Double, previous: Double? = nil, gameID: UUID, date: Date,
                startScore: Int? = nil) {
        self.kind = kind
        self.value = value
        self.previous = previous
        self.gameID = gameID
        self.date = date
        self.startScore = startScore
    }
}

/// The records of one player: all record events in date order.
///
/// Rules:
/// - A record is new when the value is better than the best value of all earlier games (ties are not new).
/// - The first value of a record is not an event: a record needs an earlier value to beat.
///   The first-time achievements are the exception.
/// - Session records compare the running value of the current session with the final values of the earlier
///   sessions. A session can set a record more than one time, when its value gets better again.
/// - Legacy data never counts.
public struct PersonalRecords: Hashable, Sendable {
    /// The new records and the achievements, in date order.
    public var events: [RecordEvent]
    /// The current best of each record (and each start score), in `RecordKind` order. Unlike `events`, this
    /// includes a first value that no later game beat (then `previous` is `nil`). Session records include the
    /// running session.
    public var current: [RecordEvent]

    /// The records that one game set.
    public func events(in gameID: UUID) -> [RecordEvent] { events.filter { $0.gameID == gameID } }

    /// The records that a game sets for each of its players (the X01 result screen). `history` holds the
    /// completed games in date order; it can contain the game itself. The game counts after all games of
    /// `history` with the same or an earlier date.
    public static func newRecords(in game: GameAnalysis, history: [GameAnalysis],
                                  calendar: Calendar = .current) -> [UUID: [RecordEvent]] {
        guard game.modeID == X01State.modeID else { return [:] }
        let analyses = history.filter { $0.gameID != game.gameID && $0.date <= game.date } + [game]
        var result: [UUID: [RecordEvent]] = [:]
        for player in game.players {
            let events = detect(playerID: player.playerID, analyses: analyses, calendar: calendar).events(in: game.gameID)
            if !events.isEmpty { result[player.playerID] = events }
        }
        return result
    }

    /// Finds the records of a player. `analyses` must be in date order (as `StatsEngine.analyze` returns them).
    public static func detect(playerID: UUID, analyses: [GameAnalysis], calendar: Calendar = .current) -> PersonalRecords {
        var detector = Detector()
        var sessionDay: Date?
        for game in analyses where game.modeID == X01State.modeID {
            guard let player = game.player(playerID), let x01 = player.x01 else { continue }
            let day = calendar.startOfDay(for: game.date)
            if day != sessionDay {
                detector.endSession()
                sessionDay = day
            }
            detector.add(game: game, player: player, x01: x01)
        }
        detector.endSession()
        let order = RecordKind.allCases
        let current = detector.bestEvents.values.sorted {
            let a = order.firstIndex(of: $0.kind)!, b = order.firstIndex(of: $1.kind)!
            return a != b ? a < b : ($0.startScore ?? 0) < ($1.startScore ?? 0)
        }
        return PersonalRecords(events: detector.events, current: current)
    }

    /// The running state of the detection.
    private struct Detector {
        var events: [RecordEvent] = []
        var best: [String: Double] = [:]
        /// The event of the current best value of each record, also of a first value.
        var bestEvents: [String: RecordEvent] = [:]
        /// The last game of the running session: the game of a session record.
        var sessionGame: GameAnalysis?
        // The running session.
        var sessionPoints = 0, sessionDarts = 0, session180s = 0, session100s = 0
        // The best final values of the earlier sessions, and the best value that the current session already reported.
        var bestSession: [RecordKind: Double] = [:]
        var reported: [RecordKind: Double] = [:]
        var doubleRun = 0, legRun = 0
        var bestDoubleRun: Int?, bestLegRun: Int?
        var had180 = false, had100Checkout = false

        mutating func record(_ kind: RecordKind, _ value: Double, game: GameAnalysis, startScore: Int? = nil) {
            let key = "\(kind.rawValue)-\(startScore ?? 0)"
            let event = RecordEvent(kind: kind, value: value, previous: best[key], gameID: game.gameID, date: game.date,
                                    startScore: startScore)
            guard let old = best[key] else {
                best[key] = value
                bestEvents[key] = event
                return
            }
            let better = kind.lowerIsBetter ? value < old : value > old
            guard better else { return }
            best[key] = value
            bestEvents[key] = event
            events.append(event)
        }

        mutating func add(game: GameAnalysis, player: PlayerGameAnalysis, x01: X01Counters) {
            // The base start score: a handicap start score would make its own record with a tiny sample.
            let start = game.x01StartScore
            if Gate.gameDarts.passes(x01.darts) {
                record(.gameAverage, Double(x01.points) / Double(x01.darts) * 3, game: game, startScore: start)
            }
            if x01.highestVisit > 0 { record(.highestVisit, Double(x01.highestVisit), game: game) }
            if x01.highestCheckout > 0 { record(.highestCheckout, Double(x01.highestCheckout), game: game) }
            if let leg = x01.wonLegDarts.min() { record(.bestLeg, Double(leg), game: game, startScore: start) }

            // First-time achievements.
            let complete = player.x01Visits.filter { $0.isComplete && !$0.isBust }
            if !had180, complete.contains(where: { $0.points == 180 }) {
                had180 = true
                achievement(RecordEvent(kind: .first180, value: 180, gameID: game.gameID, date: game.date))
            }
            if !had100Checkout, x01.highestCheckout >= 100 {
                had100Checkout = true
                achievement(RecordEvent(kind: .first100Checkout, value: Double(x01.highestCheckout),
                                        gameID: game.gameID, date: game.date))
            }

            // Streaks over all games in order. A run compares with the best run that ended before this game.
            let doubleBase = bestDoubleRun, legBase = bestLegRun
            var bestDouble = bestDoubleRun, bestLeg = bestLegRun
            for dart in player.targetedDarts where dart.source == .oneDartFinish {
                doubleRun = dart.isHit ? doubleRun + 1 : 0
                streak(doubleRun, base: doubleBase, best: &bestDouble, .doubleStreak, game: game)
            }
            // Only legs against an opponent: in a game alone, every leg is won.
            for won in player.x01LegOutcomes where game.players.count >= 2 {
                legRun = won ? legRun + 1 : 0
                streak(legRun, base: legBase, best: &bestLeg, .legStreak, game: game)
            }
            bestDoubleRun = bestDouble
            bestLegRun = bestLeg

            // The running session.
            sessionGame = game
            sessionPoints += x01.points
            sessionDarts += x01.darts
            session180s += complete.filter { $0.points == 180 }.count
            session100s += complete.filter { $0.points >= 100 }.count
            if Gate.sessionDarts.passes(sessionDarts) {
                sessionRecord(.sessionAverage, Double(sessionPoints) / Double(sessionDarts) * 3, game: game)
            }
            if session180s > 0 { sessionRecord(.session180s, Double(session180s), game: game) }
            if session100s > 0 { sessionRecord(.session100s, Double(session100s), game: game) }
        }

        /// A streak record: an event when the run is longer than `base`, the best run before this game.
        /// Without an earlier run (`base` is `nil` or 0) the run only sets the value to beat. One event for each game.
        mutating func streak(_ run: Int, base: Int?, best: inout Int?, _ kind: RecordKind, game: GameAnalysis) {
            guard run > 0 else { return }
            if run > best ?? 0 {
                bestEvents[kind.rawValue + "-0"] = RecordEvent(kind: kind, value: Double(run),
                                                               previous: base.flatMap { $0 > 0 ? Double($0) : nil },
                                                               gameID: game.gameID, date: game.date)
            }
            best = max(best ?? 0, run)
            guard let base, base > 0, run > base else { return }
            if let index = events.lastIndex(where: { $0.kind == kind && $0.gameID == game.gameID }) {
                events[index].value = max(events[index].value, Double(run))
            } else {
                events.append(RecordEvent(kind: kind, value: Double(run), previous: Double(base), gameID: game.gameID,
                                          date: game.date))
            }
        }

        /// A session record: an event when the running value beats the best final value of the earlier sessions
        /// and the best value that this session already reported.
        mutating func sessionRecord(_ kind: RecordKind, _ value: Double, game: GameAnalysis) {
            guard let earlier = bestSession[kind] else { return } // no earlier value: nothing to beat
            guard value > earlier, value > (reported[kind] ?? -.infinity) else { return }
            reported[kind] = value
            events.append(RecordEvent(kind: kind, value: value, previous: earlier, gameID: game.gameID, date: game.date))
        }

        /// A first-time achievement: an event, and its value in `bestEvents`.
        mutating func achievement(_ event: RecordEvent) {
            events.append(event)
            bestEvents[event.kind.rawValue + "-0"] = event
        }

        /// Ends the running session: its final values become the values to beat.
        /// A count of 0 is no value (a session without a 180 does not set "most 180s").
        mutating func endSession() {
            if Gate.sessionDarts.passes(sessionDarts) {
                update(.sessionAverage, Double(sessionPoints) / Double(sessionDarts) * 3)
            }
            if session180s > 0 { update(.session180s, Double(session180s)) }
            if session100s > 0 { update(.session100s, Double(session100s)) }
            sessionPoints = 0
            sessionDarts = 0
            session180s = 0
            session100s = 0
            reported = [:]
            sessionGame = nil
        }

        /// Keeps the final value of a session if it is the best. The record belongs to the last game of the session.
        private mutating func update(_ kind: RecordKind, _ value: Double) {
            let earlier = bestSession[kind]
            guard value > earlier ?? -.infinity else { return }
            bestSession[kind] = value
            if let game = sessionGame {
                bestEvents[kind.rawValue + "-0"] = RecordEvent(kind: kind, value: value, previous: earlier,
                                                               gameID: game.gameID, date: game.date)
            }
        }
    }
}
