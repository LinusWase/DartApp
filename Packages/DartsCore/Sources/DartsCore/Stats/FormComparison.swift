import Foundation

/// The form of a player in the game in progress against the all-time value of the player:
/// the 3-dart average in X01, the MPR in Cricket. The game screen colours the value and adds an arrow.
public enum FormTrend: Hashable, Sendable {
    case above
    case level
    case below
}

/// The all-time value of a player and the darts that it comes from.
public struct FormBaseline: Hashable, Sendable {
    public var value: Double
    public var darts: Int

    public init(value: Double, darts: Int) {
        self.value = value
        self.darts = darts
    }
}

/// Compares the value of the game in progress with the all-time value of the player.
public enum FormComparison {
    /// X01: the 3-dart average must differ from the all-time average by 1.0 point or more.
    public static let x01Threshold = 1.0
    /// Cricket: the MPR must differ from the all-time MPR by 0.1 mark or more.
    public static let cricketThreshold = 0.1
    /// X01: the game in progress needs 9 darts of the player (3 visits, `Gate.gameDarts`), so that the colour
    /// shows early in a normal game (owner decision: 90 darts showed no colour in most games).
    public static let x01GameGate = Gate.gameDarts
    /// Cricket: the game in progress needs 9 darts of the player (3 rounds).
    public static let cricketGameGate = Gate.gameDarts
    /// The all-time value needs 300 darts of the player.
    public static let allTimeGate = Gate(300)

    /// `.above` at the all-time value + `threshold` or more, `.below` at the all-time value − `threshold` or less,
    /// else `.level`. `nil` when the data is not enough: no value, fewer darts in the game than `gameGate`,
    /// or fewer all-time darts than `allTimeGate`.
    public static func trend(current: Double?, gameDarts: Int, baseline: FormBaseline?, threshold: Double,
                             gameGate: Gate) -> FormTrend? {
        guard let current, let baseline, gameDarts >= gameGate.minimum, baseline.darts >= allTimeGate.minimum else {
            return nil
        }
        if current >= baseline.value + threshold { return .above }
        if current <= baseline.value - threshold { return .below }
        return .level
    }

    /// The all-time X01 3-dart average of each player: all completed X01 games (all start scores) and the old-app
    /// stats in `legacy` (SPEC §7.4), also when the Stats switch "Include Old App Stats" is off (owner brief).
    /// Training modes are other modes and do not count. A player without X01 darts has no baseline.
    public static func x01Baselines(_ analyses: [GameAnalysis], legacy: [UUID: LegacyStats],
                                    playerIDs: [UUID]) -> [UUID: FormBaseline] {
        let stats = StatsEngine.playerStats(analyses, filter: StatsFilter(gameType: .x01Combined, playerIDs: playerIDs),
                                            legacy: legacy)
        return baselines(stats) { ($0.threeDartAverage, $0.x01.darts) }
    }

    /// The all-time Cricket MPR of each player, from all completed Cricket games.
    public static func cricketBaselines(_ analyses: [GameAnalysis], playerIDs: [UUID]) -> [UUID: FormBaseline] {
        let stats = StatsEngine.playerStats(analyses, filter: StatsFilter(gameType: .cricket, playerIDs: playerIDs))
        return baselines(stats) { ($0.marksPerRound, $0.cricket.darts) }
    }

    private static func baselines(_ stats: [PlayerStats],
                                  value: (PlayerStats) -> (Double?, Int)) -> [UUID: FormBaseline] {
        var result: [UUID: FormBaseline] = [:]
        for player in stats {
            let (average, darts) = value(player)
            if let average { result[player.playerID] = FormBaseline(value: average, darts: darts) }
        }
        return result
    }
}
