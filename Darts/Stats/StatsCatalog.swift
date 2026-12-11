import DartsCore
import Foundation

/// The period choices of the statistics filter.
enum StatsPeriod: String, CaseIterable, Identifiable, Hashable {
    case today, thisWeek, thisMonth, thisYear, allTime, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Today"
        case .thisWeek: "This Week"
        case .thisMonth: "This Month"
        case .thisYear: "This Year"
        case .allTime: "All Time"
        case .custom: "Custom Range"
        }
    }

    /// For example "vs last week": the title of the previous period, or `nil` for all time.
    var comparisonTitle: String? {
        switch self {
        case .today: "vs yesterday so far"
        case .thisWeek: "vs last week so far"
        case .thisMonth: "vs last month so far"
        case .thisYear: "vs last year so far"
        case .allTime: nil
        case .custom: "vs the range before"
        }
    }

    /// The period before the period: yesterday, last week, last month, last year, or the range
    /// of the same length before a custom range. `nil` for all time.
    func previousRange(custom: ClosedRange<Date>, now: Date = .now, calendar: Calendar = .current) -> Range<Date>? {
        guard let current = range(custom: custom, now: now, calendar: calendar) else { return nil }
        switch self {
        case .allTime: return nil
        case .custom:
            let length = current.upperBound.timeIntervalSince(current.lowerBound)
            return current.lowerBound.addingTimeInterval(-length)..<current.lowerBound
        case .today, .thisWeek, .thisMonth, .thisYear:
            // The calendar period that contains the moment before the current one starts, cut to the time
            // that has passed in the current period: "this week so far" against "last week to the same point".
            guard let previous = range(custom: custom, now: current.lowerBound.addingTimeInterval(-1), calendar: calendar)
            else { return nil }
            let elapsed = max(0, min(now, current.upperBound).timeIntervalSince(current.lowerBound))
            return previous.lowerBound..<min(previous.upperBound, previous.lowerBound.addingTimeInterval(elapsed))
        }
    }

    /// The date range of the period (end not included), or `nil` for all time.
    func range(custom: ClosedRange<Date>, now: Date = .now, calendar: Calendar = .current) -> Range<Date>? {
        func interval(_ component: Calendar.Component) -> Range<Date>? {
            calendar.dateInterval(of: component, for: now).map { $0.start..<$0.end }
        }
        switch self {
        case .today: return interval(.day)
        case .thisWeek: return interval(.weekOfYear)
        case .thisMonth: return interval(.month)
        case .thisYear: return interval(.year)
        case .allTime: return nil
        case .custom:
            let start = calendar.startOfDay(for: custom.lowerBound)
            let end = calendar.dateInterval(of: .day, for: custom.upperBound)?.end ?? custom.upperBound
            return start..<max(start, end)
        }
    }
}

extension StatsGameType {
    var title: String {
        switch self {
        case .all: "All Modes"
        case .x01Combined: "X01 (all)"
        case .x01(let score): "\(score)"
        case .cricket: "Cricket"
        case .shanghai: "Shanghai"
        case .klockan: "Klockan"
        case .treben: "Treben"
        case .colours: "Colours"
        case .showdown: "Showdown"
        case .checkoutClash: "Checkout Clash"
        case .cartographer: "Dart Cartographer"
        case .heist: "The Heist"
        case .doubleOrNothing: "Double or Nothing"
        }
    }
}

/// One statistic: a title, a value for a player, the format and the sort direction for leaderboards.
struct StatItem: Identifiable, Hashable {
    enum Format { case decimal, percent, integer }

    let id: String
    let title: String
    let format: Format
    /// True if a higher value is better (for the leaderboard order).
    let higherIsBetter: Bool
    let value: @Sendable (PlayerStats) -> Double?

    static func == (lhs: StatItem, rhs: StatItem) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }

    func text(for stats: PlayerStats) -> String {
        guard let value = value(stats) else { return "–" }
        return Self.format(value, format)
    }

    static func format(_ value: Double, _ format: Format) -> String {
        switch format {
        case .decimal: value.formatted(.number.precision(.fractionLength(2)))
        case .percent: (value / 100).formatted(.percent.precision(.fractionLength(1)))
        case .integer: Int(value.rounded()).formatted()
        }
    }
}

/// The statistics that show for each game type (SPEC §7.2).
enum StatsCatalog {
    nonisolated private static func int(_ value: Int) -> Double { Double(value) }
    nonisolated private static func nonZero(_ value: Int) -> Double? { value == 0 ? nil : Double(value) }

    static let gamesPlayed = StatItem(id: "games", title: "Games", format: .integer, higherIsBetter: true) { int($0.gamesPlayed) }
    static let wins = StatItem(id: "wins", title: "Wins", format: .integer, higherIsBetter: true) { int($0.wins) }
    static let winPercentage = StatItem(id: "winPct", title: "Win %", format: .percent, higherIsBetter: true) { $0.winPercentage }
    static let darts = StatItem(id: "darts", title: "Darts", format: .integer, higherIsBetter: true) { int($0.darts) }
    static let bounceOuts = StatItem(id: "bounce", title: "Bounce-outs", format: .integer, higherIsBetter: false) { int($0.count(of: .bounceOut)) }
    static let bounceOutPercentage = StatItem(id: "bouncePct", title: "Bounce-out %", format: .percent, higherIsBetter: false) { $0.bounceOutPercentage }
    static let misses = StatItem(id: "miss", title: "Misses", format: .integer, higherIsBetter: false) { int($0.count(of: .miss)) }

    static let x01: [StatItem] = [
        StatItem(id: "avg", title: "3-Dart Average", format: .decimal, higherIsBetter: true) { $0.threeDartAverage },
        StatItem(id: "first9", title: "First-9 Average", format: .decimal, higherIsBetter: true) { $0.first9Average },
        StatItem(id: "checkout", title: "Checkout %", format: .percent, higherIsBetter: true) { $0.checkoutPercentage },
        StatItem(id: "highOut", title: "Highest Checkout", format: .integer, higherIsBetter: true) { nonZero($0.x01.highestCheckout) },
        StatItem(id: "bestLeg", title: "Best Leg (darts)", format: .integer, higherIsBetter: false) { $0.bestLeg.map(Double.init) },
        StatItem(id: "dartsPerLeg", title: "Darts per Leg", format: .decimal, higherIsBetter: false) { $0.averageDartsPerLeg },
        // Each count includes the higher visits: 60+ counts all visits of 60 or more (owner decision).
        StatItem(id: "v60", title: "60+", format: .integer, higherIsBetter: true) { int($0.x01.visits60Plus) },
        StatItem(id: "v100", title: "100+", format: .integer, higherIsBetter: true) { int($0.x01.visits100Plus) },
        StatItem(id: "v140", title: "140+", format: .integer, higherIsBetter: true) { int($0.x01.visits140Plus) },
        StatItem(id: "v180", title: "180", format: .integer, higherIsBetter: true) { int($0.x01.visits180) },
        StatItem(id: "highVisit", title: "Highest Visit", format: .integer, higherIsBetter: true) { nonZero($0.x01.highestVisit) },
        StatItem(id: "comebackLegs", title: "Leg Comebacks", format: .integer, higherIsBetter: true) { int($0.x01.comebackLegs) },
        StatItem(id: "comebackGames", title: "Game Comebacks", format: .integer, higherIsBetter: true) { int($0.x01.comebackGames) },
        StatItem(id: "busts", title: "Busts", format: .integer, higherIsBetter: false) { int($0.x01.busts) },
        StatItem(id: "legsPlayed", title: "Legs Played", format: .integer, higherIsBetter: true) { int($0.x01.legsPlayed) },
        StatItem(id: "legsWon", title: "Legs Won", format: .integer, higherIsBetter: true) { int($0.x01.legsWon) },
        StatItem(id: "legWinPct", title: "Leg Win %", format: .percent, higherIsBetter: true) { $0.legWinPercentage },
        StatItem(id: "matchesPlayed", title: "Games Played", format: .integer, higherIsBetter: true) { int($0.gamesPlayed) },
        StatItem(id: "matchesWon", title: "Games Won", format: .integer, higherIsBetter: true) { int($0.wins) },
        StatItem(id: "matchWinPct", title: "Game Win %", format: .percent, higherIsBetter: true) { $0.winPercentage },
        StatItem(id: "dartsPerMatch", title: "Darts per Game", format: .decimal, higherIsBetter: false) { $0.dartsPerMatch },
    ]

    static let cricket: [StatItem] = [
        StatItem(id: "mpr", title: "MPR", format: .decimal, higherIsBetter: true) { $0.marksPerRound },
        StatItem(id: "cricketHit", title: "Hit %", format: .percent, higherIsBetter: true) { $0.cricketHitPercentage },
    ] + (5...9).map { marks in
        StatItem(id: "mark\(marks)", title: "\(marks)-Mark Rounds", format: .integer, higherIsBetter: true) {
            Double($0.cricket.markRounds[marks])
        }
    } + [winPercentage]

    static let shanghai: [StatItem] = [
        StatItem(id: "shAvg", title: "Average Score", format: .decimal, higherIsBetter: true) { $0.shanghaiAverageScore },
        StatItem(id: "shBest", title: "Best Score", format: .integer, higherIsBetter: true) { nonZero($0.shanghai.bestScore) },
        StatItem(id: "shanghais", title: "Shanghais", format: .integer, higherIsBetter: true) { int($0.shanghai.shanghais) },
        winPercentage,
    ]

    static let klockan: [StatItem] = [
        StatItem(id: "klAvg", title: "Average Darts", format: .decimal, higherIsBetter: false) { $0.klockanAverageDarts },
        StatItem(id: "klBest", title: "Best (darts)", format: .integer, higherIsBetter: false) { $0.klockanBestDarts.map(Double.init) },
        winPercentage,
    ]

    static let treben: [StatItem] = [
        StatItem(id: "trAvg", title: "Visit Average", format: .decimal, higherIsBetter: true) { $0.trebenVisitAverage },
        StatItem(id: "trSurvive", title: "Survival %", format: .percent, higherIsBetter: true) { $0.trebenSurvivalPercentage },
        StatItem(id: "trLives", title: "Lives Lost per Game", format: .decimal, higherIsBetter: false) { $0.trebenLivesLostPerGame },
        StatItem(id: "trHigh", title: "Highest Visit", format: .integer, higherIsBetter: true) { nonZero($0.treben.highestVisit) },
        winPercentage,
    ]

    static let colours: [StatItem] = [
        StatItem(id: "coAvg", title: "Points per Round", format: .decimal, higherIsBetter: true) { $0.coloursPointsPerRound },
        StatItem(id: "coBest", title: "Best Score", format: .integer, higherIsBetter: true) { nonZero($0.colours.bestScore) },
        StatItem(id: "coHit", title: "Colour Hit %", format: .percent, higherIsBetter: true) { $0.coloursHitPercentage },
        winPercentage,
    ]

    static let showdown: [StatItem] = [
        StatItem(id: "sdAvg", title: "Average Darts", format: .decimal, higherIsBetter: false) { $0.showdownAverageDarts },
        StatItem(id: "sdBest", title: "Best (darts)", format: .integer, higherIsBetter: false) { $0.showdownBestDarts.map(Double.init) },
        StatItem(id: "sdHit", title: "Target Hit %", format: .percent, higherIsBetter: true) { $0.showdownHitPercentage },
        winPercentage,
    ]

    static let checkoutClash: [StatItem] = [
        StatItem(id: "ccCheckout", title: "Checkout %", format: .percent, higherIsBetter: true) { $0.clashCheckoutPercentage },
        StatItem(id: "ccRound", title: "Round Win %", format: .percent, higherIsBetter: true) { $0.clashRoundWinPercentage },
        StatItem(id: "ccLeft", title: "Average Left", format: .decimal, higherIsBetter: false) { $0.clashAverageLeft },
        StatItem(id: "ccHigh", title: "Highest Checkout", format: .integer, higherIsBetter: true) { nonZero($0.checkoutClash.highestCheckout) },
        winPercentage,
    ]

    static let cartographer: [StatItem] = [
        StatItem(id: "caWedges", title: "Wedges per Game", format: .decimal, higherIsBetter: true) { $0.cartographerWedgesPerGame },
        StatItem(id: "caDarts", title: "Darts per Wedge", format: .decimal, higherIsBetter: false) { $0.cartographerDartsPerWedge },
        StatItem(id: "caChain", title: "Average Chain", format: .decimal, higherIsBetter: true) { $0.cartographerAverageChain },
        winPercentage,
    ]

    static let heist: [StatItem] = [
        StatItem(id: "hsCracked", title: "Heists Cracked %", format: .percent, higherIsBetter: true) { $0.heistCrackedPercentage },
        StatItem(id: "hsLocks", title: "Locks Open %", format: .percent, higherIsBetter: true) { $0.heistLocksPercentage },
        StatItem(id: "hsHit", title: "Lock Hit %", format: .percent, higherIsBetter: true) { $0.heistHitPercentage },
    ]

    static let doubleOrNothing: [StatItem] = [
        StatItem(id: "dnRound", title: "Points per Round", format: .decimal, higherIsBetter: true) { $0.doubleOrNothingPointsPerRound },
        StatItem(id: "dnBank", title: "Bank %", format: .percent, higherIsBetter: true) { $0.doubleOrNothingBankPercentage },
        StatItem(id: "dnDouble", title: "Double Hit %", format: .percent, higherIsBetter: true) { $0.doubleOrNothingDoublePercentage },
        StatItem(id: "dnBest", title: "Best Bank", format: .integer, higherIsBetter: true) { $0.doubleOrNothingBestBank },
    ]

    /// The visit counts of the "Scoring" card: 60+, 100+, 140+ and 180 (each count includes the higher visits).
    static var visitCounts: [StatItem] { ["v60", "v100", "v140", "v180"].compactMap { id in x01.first { $0.id == id } } }

    /// Double % and Triple %: how often a dart hits any double (Bull 50 included) or any triple.
    static let doublePercentage = StatItem(id: "doublePct", title: "Double %", format: .percent, higherIsBetter: true) { $0.doublePercentage }
    static let triplePercentage = StatItem(id: "triplePct", title: "Triple %", format: .percent, higherIsBetter: true) { $0.triplePercentage }

    static let common: [StatItem] = [gamesPlayed, wins, winPercentage, darts, doublePercentage, triplePercentage,
                                     misses, bounceOuts, bounceOutPercentage]

    /// The statistics for a game type: the mode statistics first, then the common ones.
    static func items(for type: StatsGameType) -> [StatItem] {
        let mode: [StatItem] = switch type {
        case .all: []
        case .x01Combined, .x01: x01
        case .cricket: cricket
        case .shanghai: shanghai
        case .klockan: klockan
        case .treben: treben
        case .colours: colours
        case .showdown: showdown
        case .checkoutClash: checkoutClash
        case .cartographer: cartographer
        case .heist: heist
        case .doubleOrNothing: doubleOrNothing
        }
        var hidden = Set(mode.map(\.id))
        // X01 has its own "Games Played", "Games Won" and "Game Win %" (the leaderboard needs them).
        switch type {
        case .x01Combined, .x01: hidden.formUnion(["games", "wins", "winPct"])
        // A team game: no wins and no win %. "Heists Cracked %" is the team result.
        case .heist: hidden.formUnion(["wins", "winPct"])
        case .all, .cricket, .shanghai, .klockan, .treben, .colours, .showdown, .checkoutClash, .cartographer, .doubleOrNothing: break
        }
        return mode + common.filter { !hidden.contains($0.id) }
    }

    /// The most important statistics for the cards at the top: 4, and 6 for X01.
    static func keyItems(for type: StatsGameType) -> [StatItem] {
        let ids: [String] = switch type {
        // Four key numbers for each type (UX audit S2). "All Statistics" shows the others.
        // X01 also keeps Double % and Triple % (owner decision, CLAUDE.md "Legacy stats").
        case .all: ["games", "winPct", "doublePct", "triplePct"]
        case .x01Combined, .x01: ["avg", "checkout", "matchWinPct", "dartsPerMatch", "doublePct", "triplePct"]
        case .cricket: ["mpr", "cricketHit", "winPct", "games"]
        case .shanghai: ["shAvg", "shBest", "shanghais", "winPct"]
        case .klockan: ["klAvg", "klBest", "winPct", "games"]
        case .treben: ["trSurvive", "trAvg", "winPct", "games"]
        case .colours: ["coAvg", "coBest", "coHit", "winPct"]
        case .showdown: ["sdAvg", "sdBest", "sdHit", "winPct"]
        case .checkoutClash: ["ccCheckout", "ccRound", "ccLeft", "winPct"]
        case .cartographer: ["caWedges", "caDarts", "caChain", "winPct"]
        case .heist: ["hsCracked", "hsLocks", "hsHit", "games"]
        case .doubleOrNothing: ["dnRound", "dnBank", "dnDouble", "winPct"]
        }
        let all = items(for: type)
        return ids.compactMap { id in all.first { $0.id == id } }
    }
}
