import DartsCore
import SwiftData
import SwiftUI

/// The setup of a knockout tournament: the name, the X01 rules, the players in seed order and the legs
/// of each round.
struct TournamentSetupView: View {
    let onCreate: (String, TournamentConfig, [UUID]) -> Void

    @State private var name = ""

    var body: some View {
        ModeSetupView(modeID: "tournament", title: "New Tournament", defaultConfig: TournamentConfig.standard,
                      summary: \.summary, onStart: { config, seeds in
            onCreate(resolvedName, config, seeds)
        }, options: { config in
            Section("Name") {
                TextField("Tournament", text: $name)
                    .accessibilityIdentifier("tournamentName")
            }
            X01StartScore(config: config.x01)
        }, moreOptions: { config in
            TournamentRoundOptions(config: config)
        }, finalize: { config, seeds in
            config.forPlayers(seeds.count)
        }, playerRange: TournamentConfig.playerCountRange, orderName: "seed order", rules: RulesView.tournament)
    }

    /// The typed name, or "Tournament" with the date.
    private var resolvedName: String {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? "Tournament " + Date.now.formatted(.dateTime.day().month(.abbreviated)) : trimmed
    }
}

/// The in and out rules and the legs of each round.
private struct TournamentRoundOptions: View {
    @Binding var config: TournamentConfig

    @Environment(\.setupPlayerCount) private var playerCount

    var body: some View {
        Section {
            Picker("In", selection: $config.x01.inRule) {
                ForEach(InRule.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Picker("Out", selection: $config.x01.outRule) {
                ForEach(OutRule.allCases, id: \.self) { Text($0.title).tag($0) }
            }
        } header: {
            Text("Rules")
        }
        ForEach(Array(Self.roundTitles.enumerated()), id: \.offset) { index, title in
            // 3 or 4 players play no Quarter-Finals (`TournamentConfig.forPlayers`).
            if index < config.rounds.count, index > 0 || playerCount > 4 {
                Section {
                    MatchTargetEditor(title: title, unit: "leg", target: $config.rounds[index])
                } header: {
                    Text(title)
                }
            }
        }
    }

    /// The titles of the 3 legs targets in the stored order.
    static let roundTitles = ["Quarter-Finals", "Semi-Finals", "Final"]
}

extension TournamentConfig {
    /// For example "501 · Double Out · Final first to 3 legs".
    nonisolated var summary: String {
        var parts = ["\(x01.startScore)"]
        if x01.inRule != .straight { parts.append(x01.inRule.title + " In") }
        parts.append(x01.outRule.title + " Out")
        if let final = rounds.last { parts.append("Final " + final.summary(unit: "leg").lowercasedFirst) }
        return parts.joined(separator: " · ")
    }
}

private extension String {
    nonisolated var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}

#Preview {
    NavigationStack {
        TournamentSetupView { _, _, _ in }
    }
    .modelContainer(PreviewData.container)
}
