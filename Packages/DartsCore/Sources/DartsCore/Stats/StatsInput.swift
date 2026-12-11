import Foundation

/// One completed game, as input for the statistics. The app makes it from the stored game.
public struct StatsGameInput: Sendable, Hashable {
    public var id: UUID
    /// The stored mode ID (`x01`, `cricket`, `shanghai`, `klockan`).
    public var modeID: String
    /// The JSON-encoded configuration of the mode.
    public var configData: Data
    /// The players in throw order.
    public var playerIDs: [UUID]
    /// The date of the game for filters and charts: the completion time.
    public var date: Date
    /// The dart log in throw order.
    public var darts: [Segment]
    /// For each dart: the next dart of the checkout route that the game screen showed before the dart,
    /// or `nil` when no route showed or the app did not store it (games before schema version 4).
    /// `nil` for the whole list when the game has no stored suggestions. Same count as `darts`.
    public var suggestedTargets: [Segment?]?
    /// The index of each dart that the player banked after (Double or Nothing). Empty in the other modes.
    public var banks: Set<Int>

    public init(id: UUID, modeID: String, configData: Data, playerIDs: [UUID], date: Date, darts: [Segment],
                suggestedTargets: [Segment?]? = nil, banks: Set<Int> = []) {
        precondition(suggestedTargets.map { $0.count == darts.count } ?? true, "One suggestion for each dart")
        self.id = id
        self.modeID = modeID
        self.configData = configData
        self.playerIDs = playerIDs
        self.date = date
        self.darts = darts
        self.suggestedTargets = suggestedTargets
        self.banks = banks
    }
}

/// The game type filter of the statistics.
public enum StatsGameType: Hashable, Sendable {
    /// All modes together. Only the statistics that apply to all modes show
    /// (games, wins, segment distribution, combinations, bounce-outs).
    case all
    /// X01 games with all start scores together.
    case x01Combined
    /// X01 games with one start score.
    case x01(startScore: Int)
    case cricket
    case shanghai
    case klockan
    case treben
    case colours
    case showdown
    case checkoutClash
    case cartographer
    case heist
    case doubleOrNothing

    /// True if a game of `analysis` belongs to the type.
    public func includes(_ analysis: GameAnalysis) -> Bool {
        switch self {
        case .all: true
        case .x01Combined: analysis.modeID == X01State.modeID
        case .x01(let score): analysis.modeID == X01State.modeID && analysis.x01StartScore == score
        case .cricket: analysis.modeID == CricketState.modeID
        case .shanghai: analysis.modeID == ShanghaiState.modeID
        case .klockan: analysis.modeID == KlockanState.modeID
        case .treben: analysis.modeID == TrebenState.modeID
        case .colours: analysis.modeID == ColoursState.modeID
        case .showdown: analysis.modeID == ShowdownState.modeID
        case .checkoutClash: analysis.modeID == CheckoutClashState.modeID
        case .cartographer: analysis.modeID == CartographerState.modeID
        case .heist: analysis.modeID == HeistState.modeID
        case .doubleOrNothing: analysis.modeID == DoubleOrNothingState.modeID
        }
    }

    /// The mode ID of the type, or `nil` for all modes.
    public var modeID: String? {
        switch self {
        case .all: nil
        case .x01Combined, .x01: X01State.modeID
        case .cricket: CricketState.modeID
        case .shanghai: ShanghaiState.modeID
        case .klockan: KlockanState.modeID
        case .treben: TrebenState.modeID
        case .colours: ColoursState.modeID
        case .showdown: ShowdownState.modeID
        case .checkoutClash: CheckoutClashState.modeID
        case .cartographer: CartographerState.modeID
        case .heist: HeistState.modeID
        case .doubleOrNothing: DoubleOrNothingState.modeID
        }
    }
}

/// The filter of the statistics: game type, period and players.
public struct StatsFilter: Hashable, Sendable {
    public var gameType: StatsGameType
    /// The period, or `nil` for all time. The start is included, the end is not.
    public var period: Range<Date>?
    /// The players to show. Empty means: no player.
    public var playerIDs: [UUID]

    public init(gameType: StatsGameType = .all, period: Range<Date>? = nil, playerIDs: [UUID] = []) {
        self.gameType = gameType
        self.period = period
        self.playerIDs = playerIDs
    }

    /// True if the game of `analysis` matches the game type and the period. The players are not checked.
    public func includes(_ analysis: GameAnalysis) -> Bool {
        gameType.includes(analysis) && (period?.contains(analysis.date) ?? true)
    }
}

extension Segment {
    /// The index of the segment in `Segment.all` (0...63), for fast counting.
    public var statsIndex: Int {
        switch self {
        case .miss: 0
        case .bounceOut: 1
        case .single(let n): 1 + n
        case .double(let n): 21 + n
        case .triple(let n): 41 + n
        case .outerBull: 62
        case .bull: 63
        }
    }
}
