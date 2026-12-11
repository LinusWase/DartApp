import DartsCore
import SwiftData
import SwiftUI

/// The Cricket setup: cut-throat and the round limit.
struct CricketSetupView: View {
    let onStart: (CricketConfig, [UUID]) -> Void

    var body: some View {
        ModeSetupView(modeID: CricketState.modeID, title: "Cricket", defaultConfig: CricketConfig(),
                      summary: \.summary, onStart: onStart) { $config in
            Section {
                Toggle("Cut-throat", isOn: $config.cutThroat)
            } footer: {
                Text(config.cutThroat
                     ? "Extra marks give points to the opponents who have the number open. The lowest score wins."
                     : "Extra marks on a closed number score while an opponent has it open. Close all and lead to win.")
            }
            Section {
                Toggle("Round Limit", isOn: Binding {
                    config.roundLimit != nil
                } set: {
                    config.roundLimit = $0 ? 20 : nil
                })
                if let limit = config.roundLimit {
                    Stepper("\(limit) rounds", value: Binding { limit } set: { config.roundLimit = $0 },
                            in: CricketConfig.roundLimitRange)
                }
            } footer: {
                Text("At the limit, the best score wins, then the most marks. Equal players share the win.")
            }
        }
    }
}

/// The Shanghai setup: 1 to 20 rounds.
struct ShanghaiSetupView: View {
    let onStart: (ShanghaiConfig, [UUID]) -> Void

    var body: some View {
        ModeSetupView(modeID: ShanghaiState.modeID, title: "Shanghai", defaultConfig: ShanghaiConfig(),
                      summary: \.summary, onStart: onStart) { $config in
            Section {
                Stepper(config.rounds == 1 ? "1 round" : "\(config.rounds) rounds", value: $config.rounds,
                        in: ShanghaiConfig.roundRange)
            } header: {
                Text("Rounds")
            } footer: {
                Text("Round N targets number N (7 rounds: 1 to 7). Single, double and triple of the number in one visit is a Shanghai and takes the place at once.")
            }
        }
    }
}

/// The Colours setup: 1 to 20 rounds. Each game gets new random colours at Start.
struct ColoursSetupView: View {
    let onStart: (ColoursConfig, [UUID]) -> Void

    var body: some View {
        ModeSetupView(modeID: ColoursState.modeID, title: "Colours", defaultConfig: ColoursConfig(),
                      summary: \.summary, onStart: { config, players in
                          onStart(ColoursConfig.random(rounds: config.rounds), players)
                      }) { $config in
            Section {
                Stepper(config.rounds == 1 ? "1 round" : "\(config.rounds) rounds", value: $config.rounds,
                        in: ColoursConfig.roundRange)
            } header: {
                Text("Rounds")
            } footer: {
                Text("Each round gets a random colour: white, dark, green or red. Only darts on that colour score.")
            }
        }
    }
}

/// The Showdown setup: only the players. Each game gets new random twists at Start.
struct ShowdownSetupView: View {
    let onStart: (ShowdownConfig, [UUID]) -> Void

    var body: some View {
        ModeSetupView(modeID: ShowdownState.modeID, title: "Showdown", defaultConfig: ShowdownConfig(),
                      summary: \.summary, onStart: { _, players in
                          onStart(ShowdownConfig.random(), players)
                      }) { _ in
            Section {
                Text("Hit 1 to 20 in sequence, then Bull.")
            } header: {
                Text("Game")
            } footer: {
                Text("Each round gets a random twist for all players: Standard, Skip, Doubles only or Triples only. "
                     + "When a player finishes, the round continues so that all players have the same number of visits.")
            }
        }
    }
}

/// The Checkout Clash setup: the rounds and the level of the targets. Each game gets new random targets at Start.
struct CheckoutClashSetupView: View {
    let onStart: (CheckoutClashConfig, [UUID]) -> Void

    var body: some View {
        ModeSetupView(modeID: CheckoutClashState.modeID, title: "Checkout Clash", defaultConfig: CheckoutClashConfig(),
                      summary: \.summary, onStart: { config, players in
                          onStart(CheckoutClashConfig.random(rounds: config.rounds, level: config.level), players)
                      }) { $config in
            Section {
                Picker("Targets", selection: $config.level) {
                    ForEach(CheckoutClashLevel.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                Stepper(config.rounds == 1 ? "1 round" : "\(config.rounds) rounds", value: $config.rounds,
                        in: CheckoutClashConfig.roundRange)
            } header: {
                Text("Game")
            } footer: {
                Text("\(config.level.detail). Each round gets a random target that 3 darts can finish. All players "
                     + "throw one visit at it with Double Out. The lowest score left wins the round, a checkout gets a bonus point.")
            }
        }
    }
}

/// The Dart Cartographer setup: only the players. The number of players sets the chain to win.
struct CartographerSetupView: View {
    let onStart: (CartographerConfig, [UUID]) -> Void

    var body: some View {
        ModeSetupView(modeID: CartographerState.modeID, title: "Dart Cartographer", defaultConfig: CartographerConfig(),
                      summary: { _ in "Dart Cartographer" }, onStart: onStart) { _ in
            Section {
                Text("Claim a wedge with 2 marks. Connect neighbouring wedges.")
            } header: {
                Text("Game")
            } footer: {
                Text("A single gives 1 mark, a double 2 and a triple 3. 2 players connect 4 wedges, 3 or more players "
                     + "connect 3. The first player with the chain wins at once.")
            }
        }
    }
}

/// The Heist setup: the locks and the alarm. Each game gets new random locks at Start.
struct HeistSetupView: View {
    let onStart: (HeistConfig, [UUID]) -> Void

    var body: some View {
        ModeSetupView(modeID: HeistState.modeID, title: "The Heist", defaultConfig: HeistConfig(),
                      summary: \.summary, onStart: { config, players in
                          onStart(HeistConfig.random(locks: config.locks, alarm: config.alarm), players)
                      }) { $config in
            Section {
                Stepper("\(config.locks) locks", value: $config.locks, in: HeistConfig.lockRange)
                Stepper("Alarm at \(config.alarm) misses", value: $config.alarm, in: HeistConfig.alarmRange)
            } header: {
                Text("Vault")
            } footer: {
                Text("A team game: all players win or lose together. Each lock is a random number or the bull, and "
                     + "3 marks open it. Each dart without a mark adds 1 to the alarm.")
            }
        }
    }
}

/// The Double or Nothing setup: the rounds.
struct DoubleOrNothingSetupView: View {
    let onStart: (DoubleOrNothingConfig, [UUID]) -> Void

    var body: some View {
        ModeSetupView(modeID: DoubleOrNothingState.modeID, title: "Double or Nothing",
                      defaultConfig: DoubleOrNothingConfig(), summary: \.summary, onStart: onStart) { $config in
            Section {
                Stepper(config.rounds == 1 ? "1 round" : "\(config.rounds) rounds", value: $config.rounds,
                        in: DoubleOrNothingConfig.roundRange)
            } header: {
                Text("Rounds")
            } footer: {
                Text("Dart 1 starts the pot. Then bank it, or throw at a double: a double doubles the pot, "
                     + "any other dart loses it.")
            }
        }
    }
}

/// The Klockan setup: the variant.
struct KlockanSetupView: View {
    let onStart: (KlockanConfig, [UUID]) -> Void

    var body: some View {
        ModeSetupView(modeID: KlockanState.modeID, title: "Klockan", defaultConfig: KlockanConfig(),
                      summary: \.summary, onStart: onStart) { $config in
            Section {
                Picker("Variant", selection: $config.variant) {
                    ForEach(KlockanConfig.Variant.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Toggle("Finish on Inner Bull Only", isOn: $config.innerBullOnly)
            } header: {
                Text("Variant")
            } footer: {
                Text(config.variant.detail
                     + (config.innerBullOnly ? " Only the bull (50) finishes." : " The outer bull (25) and the bull (50) both finish.")
                     + " When a player finishes, the round continues so that all players have the same number of visits.")
            }
        }
    }
}

/// The Treben setup: the variant (lives or King of the Hill), the lives or points, and the rule for equal scores.
struct TrebenSetupView: View {
    let onStart: (TrebenConfig, [UUID]) -> Void

    private func footer(_ config: TrebenConfig) -> String {
        let equal = config.equalIsEnoughFrom100
            ? "When the score to beat is 100 or more, an equal score is enough."
            : "An equal score is never enough."
        switch config.variant {
        case .lives:
            return "Score more than the player before you, or lose a life. \(equal) The last player with lives wins."
        case .kingOfTheHill:
            return "Score more than the player before you to win a point and take the hill. \(equal) "
                + "No lives. When a player has \(config.pointsToWin) points, the round ends and the most points win."
        }
    }

    var body: some View {
        ModeSetupView(modeID: TrebenState.modeID, title: "Treben", defaultConfig: TrebenConfig(),
                      summary: \.summary, onStart: onStart) { $config in
            Section {
                Picker("Variant", selection: $config.variant.animation()) {
                    Text("Lives").tag(TrebenVariant.lives)
                    Text("King of the Hill").tag(TrebenVariant.kingOfTheHill)
                }
                .pickerStyle(.segmented)
                switch config.variant {
                case .lives:
                    Stepper(config.lives == 1 ? "1 life" : "\(config.lives) lives", value: $config.lives,
                            in: TrebenConfig.livesRange)
                case .kingOfTheHill:
                    Stepper(config.pointsToWin == 1 ? "First to 1 point" : "First to \(config.pointsToWin) points",
                            value: $config.pointsToWin, in: TrebenConfig.pointsRange)
                }
                Toggle("Equal Is Enough from 100", isOn: $config.equalIsEnoughFrom100)
            } header: {
                Text("Game")
            } footer: {
                Text(footer(config))
            }
        }
    }
}

#Preview {
    NavigationStack {
        CricketSetupView { _, _ in }
    }
    .modelContainer(PreviewData.container)
    .environment(StatsStore())
}
