/// The difficulty of a random game. The raw value is stored in the remembered setup: never change it.
public enum RandomDifficulty: String, CaseIterable, Hashable, Sendable, Codable {
    case easy
    case normal
    case hard
}

/// The setup of the Random mode: the difficulty. The players come from the setup screen.
public struct RandomGameConfig: GameConfig {
    public var difficulty: RandomDifficulty

    public init(difficulty: RandomDifficulty = .normal) {
        self.difficulty = difficulty
    }

    public var isValid: Bool { true }
}

/// A game that the Random mode drew: a normal game of one mode with its configuration.
public enum RandomGame: Hashable, Sendable {
    case x01(X01Config)
    case cricket(CricketConfig)
    case shanghai(ShanghaiConfig)
    case klockan(KlockanConfig)
    case treben(TrebenConfig)
    case colours(ColoursConfig)
    case showdown(ShowdownConfig)
    case checkoutClash(CheckoutClashConfig)
    case cartographer(CartographerConfig)
    case heist(HeistConfig)
    case doubleOrNothing(DoubleOrNothingConfig)

    /// The modes that the Random mode can draw.
    public static let modeIDs = [X01State.modeID, CricketState.modeID, ShanghaiState.modeID, KlockanState.modeID,
                                 TrebenState.modeID, ColoursState.modeID, ShowdownState.modeID,
                                 CheckoutClashState.modeID, CartographerState.modeID, HeistState.modeID, DoubleOrNothingState.modeID]

    /// The mode IDs that `playerCount` players can play (Treben, Checkout Clash and Dart Cartographer need 2 players or more).
    public static func modeIDs(playerCount: Int) -> [String] {
        modeIDs.filter { GameModes.type(for: $0)?.playerCountRange.contains(playerCount) == true }
    }

    /// Draws a mode with equal chances, then makes its configuration for the difficulty. "Draw Again" gives the
    /// mode of the last draw in `excluding`, so that the mode always changes.
    public static func draw(difficulty: RandomDifficulty, playerCount: Int, excluding: String? = nil,
                            using random: inout some RandomNumberGenerator) -> RandomGame? {
        let modes = modeIDs(playerCount: playerCount)
        let choices = modes.count > 1 ? modes.filter { $0 != excluding } : modes
        guard let modeID = choices.randomElement(using: &random) else { return nil }
        return game(modeID: modeID, difficulty: difficulty, seed: Int.random(in: ColoursConfig.seedRange, using: &random))
    }

    /// The game of a mode at a difficulty:
    /// - X01: easy 301 Straight Out, normal 501 Double Out, hard 501 Double In and Double Out. One leg.
    /// - Cricket: easy and normal standard, hard cut-throat (20 rounds).
    /// - Shanghai: 7, 10 or 20 rounds.
    /// - Klockan: easy Skip mode, normal standard, hard Doubles only.
    /// - Treben: the standard game (3 lives).
    /// - Colours: 5, 10 or 20 rounds.
    /// - Showdown: the standard game (the twists come from the seed).
    /// - Checkout Clash: 5 rounds with easy, normal or hard targets.
    /// - Dart Cartographer: the standard game (no options).
    /// - The Heist: 3 locks and alarm 25, 5 locks and alarm 25, or 7 locks and alarm 20.
    /// - Double or Nothing: 3, 5 or 8 rounds.
    ///
    /// `seed` is the seed of the modes with a random draw (Colours, Showdown, Checkout Clash, The Heist).
    public static func game(modeID: String, difficulty: RandomDifficulty, seed: Int = 0) -> RandomGame? {
        switch modeID {
        case X01State.modeID:
            return switch difficulty {
            case .easy: .x01(X01Config(startScore: 301, outRule: .straight))
            case .normal: .x01(X01Config(startScore: 501, outRule: .double))
            case .hard: .x01(X01Config(startScore: 501, inRule: .double, outRule: .double))
            }
        case CricketState.modeID:
            return .cricket(CricketConfig(cutThroat: difficulty == .hard))
        case ShanghaiState.modeID:
            return .shanghai(ShanghaiConfig(rounds: rounds(difficulty)))
        case KlockanState.modeID:
            return switch difficulty {
            case .easy: .klockan(KlockanConfig(variant: .skip))
            case .normal: .klockan(KlockanConfig(variant: .standard))
            case .hard: .klockan(KlockanConfig(variant: .doublesOnly))
            }
        case TrebenState.modeID:
            return .treben(TrebenConfig())
        case ColoursState.modeID:
            return .colours(ColoursConfig(rounds: difficulty == .easy ? 5 : (difficulty == .normal ? 10 : 20),
                                          seed: seed))
        case ShowdownState.modeID:
            return .showdown(ShowdownConfig(seed: seed))
        case CheckoutClashState.modeID:
            let level: CheckoutClashLevel = switch difficulty {
            case .easy: .easy
            case .normal: .normal
            case .hard: .hard
            }
            return .checkoutClash(CheckoutClashConfig(rounds: 5, level: level, seed: seed))
        case CartographerState.modeID:
            return .cartographer(CartographerConfig())
        case HeistState.modeID:
            return switch difficulty {
            case .easy: .heist(HeistConfig(locks: 3, alarm: 25, seed: seed))
            case .normal: .heist(HeistConfig(locks: 5, alarm: 25, seed: seed))
            case .hard: .heist(HeistConfig(locks: 7, alarm: 20, seed: seed))
            }
        case DoubleOrNothingState.modeID:
            return .doubleOrNothing(DoubleOrNothingConfig(rounds: difficulty == .easy ? 3 : (difficulty == .normal ? 5 : 8)))
        default:
            return nil
        }
    }

    private static func rounds(_ difficulty: RandomDifficulty) -> Int {
        switch difficulty {
        case .easy: 7
        case .normal: 10
        case .hard: 20
        }
    }

    public var modeID: String {
        switch self {
        case .x01: X01State.modeID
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
