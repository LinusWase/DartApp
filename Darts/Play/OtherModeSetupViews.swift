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
                Toggle("Round limit", isOn: Binding {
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
                Toggle("Finish on inner bull only", isOn: $config.innerBullOnly)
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

#Preview {
    NavigationStack {
        CricketSetupView { _, _ in }
    }
    .modelContainer(PreviewData.container)
}
