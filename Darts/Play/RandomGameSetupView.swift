import DartsCore
import SwiftUI

/// The Random mode: the players and a difficulty. Start draws a mode and shows it before the game starts.
struct RandomGameSetupView: View {
    let onStart: (RandomGame, [UUID]) -> Void

    /// The drawn game and its players, while the reveal shows.
    @State private var drawn: DrawnGame?
    /// The game to start after the reveal closes, so that the game screen opens after the sheet.
    @State private var accepted: DrawnGame?

    struct DrawnGame: Identifiable {
        let id = UUID()
        var game: RandomGame
        var difficulty: RandomDifficulty
        var playerIDs: [UUID]
    }

    var body: some View {
        ModeSetupView(modeID: "random", title: "Random", defaultConfig: RandomGameConfig(),
                      summary: { "Random · " + $0.difficulty.title }, onStart: draw, options: { $config in
            Section {
                Picker("Difficulty", selection: $config.difficulty) {
                    ForEach(RandomDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Difficulty")
            } footer: {
                Text(config.difficulty.detail)
            }
        }, moreOptions: { _ in EmptyView() }, rules: Self.rules)
        .sheet(item: $drawn, onDismiss: {
            if let accepted { onStart(accepted.game, accepted.playerIDs) }
            accepted = nil
        }) { drawn in
            RandomGameReveal(game: drawn.game, difficulty: drawn.difficulty) {
                accepted = drawn
                self.drawn = nil
            } onDrawAgain: {
                draw(RandomGameConfig(difficulty: drawn.difficulty), drawn.playerIDs)
            }
        }
    }

    private func draw(_ config: RandomGameConfig, _ playerIDs: [UUID]) {
        var random = SystemRandomNumberGenerator()
        guard let game = RandomGame.draw(difficulty: config.difficulty, playerCount: playerIDs.count,
                                         excluding: drawn?.game.modeID, using: &random)
        else { return }
        AccessibilityNotification.Announcement("\(game.mode.title), \(game.summary)").post()
        // "Draw Again" keeps the same sheet: only the game changes.
        if drawn != nil {
            drawn?.game = game
        } else {
            drawn = DrawnGame(game: game, difficulty: config.difficulty, playerIDs: playerIDs)
        }
    }

    static let rules = RulesView(title: "Random Rules", sections: [
        RulesView.RuleSection(title: "Random", rules: [
            "Start draws one of X01, Cricket, Shanghai, Klockan, Treben, Colours, Showdown, Checkout Clash, Dart Cartographer, The Heist and Double or Nothing. Each mode has the same chance.",
            "Treben, Checkout Clash and Dart Cartographer need 2 players or more. With 1 player, the draw does not include them.",
            "The game is a normal game of the mode. History and statistics show it with that mode.",
        ]),
        RulesView.RuleSection(title: "Difficulty", rules: RandomDifficulty.allCases.map { "\($0.title): \($0.detail)" }),
    ])
}

/// The drawn game: the mode, its settings, and Play.
struct RandomGameReveal: View {
    let game: RandomGame
    let difficulty: RandomDifficulty
    let onPlay: () -> Void
    let onDrawAgain: () -> Void

    var body: some View {
        // A scroll view, so that Play stays reachable at the largest text sizes.
        ScrollView {
            VStack(spacing: 16) {
                Text("Your Game").font(.headline).foregroundStyle(.secondary)
                Image(systemName: game.mode.systemImage)
                    .font(.system(size: 56, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                    .contentTransition(.symbolEffect(.replace))
                Text(game.mode.title).font(.largeTitle.bold())
                Text(game.summary).font(.title3).multilineTextAlignment(.center).foregroundStyle(.secondary)
                Text(difficulty.title).font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(.fill.tertiary, in: Capsule())
                Button(action: onPlay) {
                    Text("Play").font(.headline).frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityIdentifier("randomPlay")
                Button("Draw Again", action: onDrawAgain)
            }
            .padding(24)
        }
        .accessibilityElement(children: .contain)
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
        .sensoryFeedback(.success, trigger: game)
        .animation(.snappy, value: game)
    }
}

extension RandomDifficulty {
    var title: String {
        switch self {
        case .easy: "Easy"
        case .normal: "Normal"
        case .hard: "Hard"
        }
    }

    /// The settings of each mode at this difficulty (`RandomGame.game(modeID:difficulty:seed:)`).
    var detail: String {
        switch self {
        case .easy: "301 Straight Out, Cricket, Shanghai 7 rounds, Klockan Skip, Treben, Colours 5 rounds, Showdown, Checkout Clash Easy, Dart Cartographer, The Heist 3 locks, Double or Nothing 3 rounds."
        case .normal: "501 Double Out, Cricket, Shanghai 10 rounds, Klockan Standard, Treben, Colours 10 rounds, Showdown, Checkout Clash Normal, Dart Cartographer, The Heist 5 locks, Double or Nothing 5 rounds."
        case .hard: "501 Double In and Out, Cricket Cut-throat, Shanghai 20 rounds, Klockan Doubles Only, Treben, Colours 20 rounds, Showdown, Checkout Clash Hard, Dart Cartographer, The Heist 7 locks with alarm 20, Double or Nothing 8 rounds."
        }
    }
}

extension RandomGame {
    var mode: GameMode { GameMode(rawValue: modeID) ?? .x01 }

    /// For example "501 · Double Out · First to 1 leg" or "Cricket · Cut-throat · 20 rounds".
    var summary: String {
        switch self {
        case .x01(let config): config.summary
        case .cricket(let config): config.summary
        case .shanghai(let config): config.summary
        case .klockan(let config): config.summary
        case .treben(let config): config.summary
        case .colours(let config): config.summary
        case .showdown(let config): config.summary
        case .checkoutClash(let config): config.summary
        case .cartographer: "Dart Cartographer · Connect 4 (3 with 3 or more players)"
        case .heist(let config): config.summary
        case .doubleOrNothing(let config): config.summary
        }
    }
}

#Preview {
    RandomGameReveal(game: .cricket(CricketConfig(cutThroat: true)), difficulty: .hard, onPlay: {}, onDrawAgain: {})
}
