import DartsCore
import Foundation

/// The game modes. The raw value is stored in `Game.modeRaw`. Do not change raw values.
enum GameMode: String, CaseIterable, Identifiable {
    case x01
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
    /// Training: the daily challenge, target practice and the three-dart challenge.
    case drill
    case checkoutTrainer
    case scoringDrill

    var id: String { rawValue }

    /// The game modes of "New Game", without the training modes.
    static let games: [GameMode] = [.x01, .cricket, .shanghai, .klockan, .treben, .colours, .showdown, .checkoutClash, .cartographer, .heist, .doubleOrNothing]

    /// True for a training mode (`docs/STATS_DEFINITIONS.md` §1.8).
    var isTraining: Bool { TrainingModes.ids.contains(rawValue) }

    var title: String {
        switch self {
        case .x01: "X01"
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
        case .drill: "Drill"
        case .checkoutTrainer: "Checkout Trainer"
        case .scoringDrill: "Beat Your Average"
        }
    }

    var detail: String {
        switch self {
        case .x01: "301, 501 and more. In and out rules, legs and sets."
        case .cricket: "Close 15–20 and Bull. Standard or cut-throat."
        case .shanghai: "Round N targets N. A Shanghai wins at once."
        case .klockan: "Around the clock: 1 to 20, then Bull."
        case .treben: "Beat the score before you, or lose a life."
        case .colours: "Each round has a colour. Only darts on it score."
        case .showdown: "Around the board, 1 to 20 and Bull. A new twist each round."
        case .checkoutClash: "One target for all. Closest to the checkout wins the round."
        case .cartographer: "Claim wedges with 2 hits. Connect neighbouring wedges to win."
        case .heist: "Team game. Open the vault locks before the alarm goes off."
        case .doubleOrNothing: "Bank your points, or risk them on a double to double them."
        case .drill: "Darts at a sequence of targets."
        case .checkoutTrainer: "Finish numbers within a dart limit."
        case .scoringDrill: "Score above a target average."
        }
    }

    var systemImage: String {
        switch self {
        case .x01: "target"
        case .cricket: "square.grid.3x3"
        case .shanghai: "list.number"
        case .klockan: "clock"
        case .treben: "heart"
        case .colours: "paintpalette"
        case .showdown: "bolt"
        case .checkoutClash: "flag.2.crossed"
        case .cartographer: "map"
        case .heist: "lock.open"
        case .doubleOrNothing: "banknote"
        case .drill: "scope"
        case .checkoutTrainer: "flag.checkered"
        case .scoringDrill: "chart.line.uptrend.xyaxis"
        }
    }
}

/// The status of a game. The raw value is stored in `Game.statusRaw`. Do not change raw values.
enum GameStatus: String {
    case inProgress
    case completed
}

enum GameDataError: LocalizedError {
    case unknownMode(String)
    case badConfig
    case badDart(sequence: Int, code: String)
    /// A rematch needs all players of the game, and none of them archived.
    case playersNotActive

    var errorDescription: String? {
        switch self {
        case .unknownMode(let mode): "The game has an unknown mode (\(mode))."
        case .badConfig: "The game configuration cannot be read."
        case .badDart(let sequence, let code): "Dart \(sequence + 1) has an unknown segment (\(code))."
        case .playersNotActive: "A player of this game is archived or deleted. Start a new game from the Play tab."
        }
    }
}

extension Game {
    var mode: GameMode? { GameMode(rawValue: modeRaw) }

    var status: GameStatus {
        get { GameStatus(rawValue: statusRaw) ?? .inProgress }
        set { statusRaw = newValue.rawValue }
    }

    /// Makes a new in-progress game.
    convenience init(mode: String, config: some Encodable, playerIDs: [UUID]) throws {
        self.init(modeRaw: mode, configData: try JSONEncoder().encode(config),
                  playerIDs: playerIDs, statusRaw: GameStatus.inProgress.rawValue)
    }

    /// Makes a new in-progress X01 game.
    convenience init(x01 config: X01Config, playerIDs: [UUID]) throws {
        try self.init(mode: X01State.modeID, config: config, playerIDs: playerIDs)
    }

    /// Decodes the stored configuration.
    func decodedConfig<C: Decodable>() throws -> C {
        do {
            return try JSONDecoder().decode(C.self, from: configData)
        } catch {
            throw GameDataError.badConfig
        }
    }

    func x01Config() throws -> X01Config {
        guard mode == .x01 else { throw GameDataError.unknownMode(modeRaw) }
        return try decodedConfig()
    }

    /// The shortest name of the game, for example "501" or "Cricket", for confirmations.
    @MainActor var shortTitle: String {
        switch mode {
        case .x01: (try? decodedConfig() as X01Config).map { "\($0.startScore)" } ?? "X01"
        case .some(let mode): mode.title
        case nil: "unknown"
        }
    }

    /// The title of the delete confirmation, for example "Delete the 501 game from 2 Dec (Anna and Erik)?".
    @MainActor func deleteTitle(playerNames: [String]) -> String {
        let date = createdAt.formatted(.dateTime.day().month(.abbreviated))
        return "Delete the \(shortTitle) game from \(date) (\(playerNames.formatted(.list(type: .and))))?"
    }

    /// A short title, for example "501 · Double Out · First to 3 legs" or "Cricket · 20 rounds".
    @MainActor var summaryTitle: String {
        switch mode {
        case .x01: (try? decodedConfig() as X01Config)?.summary ?? "X01"
        case .cricket: (try? decodedConfig() as CricketConfig)?.summary ?? "Cricket"
        case .shanghai: (try? decodedConfig() as ShanghaiConfig)?.summary ?? "Shanghai"
        case .klockan: (try? decodedConfig() as KlockanConfig)?.summary ?? "Klockan"
        case .treben: (try? decodedConfig() as TrebenConfig)?.summary ?? "Treben"
        case .colours: (try? decodedConfig() as ColoursConfig)?.summary ?? "Colours"
        case .showdown: (try? decodedConfig() as ShowdownConfig)?.summary ?? "Showdown"
        case .checkoutClash: (try? decodedConfig() as CheckoutClashConfig)?.summary ?? "Checkout Clash"
        case .cartographer: (try? decodedConfig() as CartographerConfig)?.summary(playerCount: playerIDs.count)
            ?? "Dart Cartographer"
        case .heist: (try? decodedConfig() as HeistConfig)?.summary ?? "The Heist"
        case .doubleOrNothing: (try? decodedConfig() as DoubleOrNothingConfig)?.summary ?? "Double or Nothing"
        case .drill: (try? decodedConfig() as DrillConfig)?.summary ?? "Drill"
        case .checkoutTrainer: (try? decodedConfig() as CheckoutTrainerConfig)?.summary ?? "Checkout Trainer"
        case .scoringDrill: (try? decodedConfig() as ScoringDrillConfig)?.summary ?? "Beat Your Average"
        case nil: "Unknown game"
        }
    }

    /// The dart log in throw order. Each `sequence` is read one time, because a property read on a
    /// SwiftData object is slow and a sort compares many times.
    var sortedDarts: [DartThrow] {
        darts.map { ($0.sequence, $0) }.sorted { $0.0 < $1.0 }.map(\.1)
    }

    /// The segments of the dart log in throw order. Throws for an unknown segment code.
    func segments(of sortedDarts: [DartThrow]) throws -> [Segment] {
        try sortedDarts.map { dart in
            guard let segment = Segment(code: dart.segmentCode) else {
                throw GameDataError.badDart(sequence: dart.sequence, code: dart.segmentCode)
            }
            return segment
        }
    }
}
