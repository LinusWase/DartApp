import DartsCore
import SwiftData
import SwiftUI

/// The X01 setup: the start score, the players, then the rules and the format under "More Options".
struct X01SetupView: View {
    let onStart: (X01Config, [UUID]) -> Void

    @Environment(StatsStore.self) private var stats
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKeys.setup(X01State.modeID, "handicap")) private var handicapOn = false
    @State private var handicap = HandicapInput()

    var body: some View {
        ModeSetupView(modeID: X01State.modeID, title: "X01", defaultConfig: X01Config(), summary: \.summary,
                      onStart: onStart, options: { config in
            X01StartScore(config: config)
        }, moreOptions: { config in
            X01MoreOptions(config: config)
        }, playerOptions: { config, ids in
            AnyView(HandicapSection(base: config.startScore, playerIDs: ids, isOn: $handicapOn, input: $handicap))
        }, finalize: { config, ids in
            var config = config
            config.startScores = handicapOn ? handicap.startScores(base: config.startScore, playerIDs: ids) : nil
            // The same score for all players is no handicap: it is the start score of the game.
            if let scores = config.startScores, Set(scores).count == 1 {
                config.startScore = scores[0]
                config.startScores = nil
            }
            return config
        })
        // The averages of the last 10 X01 sessions, for the suggested start scores.
        .task(id: stats.version) {
            await stats.refreshIfNeeded(container: context.container)
            let analyses = stats.analyses
            let ids = Set(analyses.flatMap { $0.players.map(\.playerID) })
            let samples = await Task.detached(priority: .userInitiated) {
                Dictionary(uniqueKeysWithValues: ids.compactMap { id in
                    Handicap.recentSample(playerID: id, analyses: analyses).map { (id, $0) }
                })
            }.value
            handicap.averages = samples.mapValues(\.average)
            handicap.darts = samples.mapValues(\.darts)
            handicap.hasLoaded = true
        }
    }
}

/// The handicap values of the setup: the averages and the start scores that the owner changed.
struct HandicapInput {
    var averages: [UUID: Double] = [:]
    /// The X01 darts of each average (the sample size).
    var darts: [UUID: Int] = [:]
    var hasLoaded = false
    /// Changed start scores, for `changedBase` only. A new base score clears them.
    var changed: [UUID: Int] = [:]
    var changedBase: Int?

    /// The suggested start scores (`Handicap`), or `nil` if a player has no average.
    func suggested(base: Int, playerIDs: [UUID]) -> [Int]? {
        Handicap.suggestedStartScores(base: base, averages: playerIDs.map { averages[$0] })
    }

    /// The start score of each player: a changed value, else the suggestion, else the base score.
    func startScores(base: Int, playerIDs: [UUID]) -> [Int]? {
        let suggestion = suggested(base: base, playerIDs: playerIDs)
        let scores = playerIDs.enumerated().map { index, id in
            (changedBase == base ? changed[id] : nil) ?? suggestion?[index] ?? base
        }
        return Set(scores).count > 1 || scores.first != base ? scores : nil
    }
}

/// The X01 handicap (C2): one start score for each player, with the formula before the start.
private struct HandicapSection: View {
    let base: Int
    let playerIDs: [UUID]
    @Binding var isOn: Bool
    @Binding var input: HandicapInput

    @Query(sort: \Player.createdAt) private var players: [Player]

    var body: some View {
        Section {
            Toggle("Handicap", isOn: $isOn.animation())
            if isOn {
                let scores = input.startScores(base: base, playerIDs: playerIDs) ?? playerIDs.map { _ in base }
                ForEach(Array(playerIDs.enumerated()), id: \.element) { index, id in
                    Stepper(value: binding(for: id, current: scores[index]), in: X01Config.startScoreRange, step: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(name(id)) · starts at \(scores[index])").monospacedDigit()
                            Text(averageText(id)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityIdentifier("handicap-\(index)")
                }
                if input.changedBase == base, !input.changed.isEmpty {
                    Button("Use the Suggested Scores") { input.changed = [:] }
                }
            }
        } header: {
            Text("Handicap")
        } footer: {
            Text(footer)
        }
    }

    private var footer: String {
        guard isOn else { return "Off: all players start at \(base)." }
        let formula = "Start = \(base) × player average ÷ best average, from the X01 average of the last 10 sessions."
        if !input.hasLoaded { return formula + " Loading the averages." }
        if input.suggested(base: base, playerIDs: playerIDs) == nil {
            return formula + " A player has fewer than \(Gate.trendX01Darts.minimum) X01 darts in those sessions,"
                + " so there is no suggestion. Set the start scores with the steppers."
        }
        return formula + " Change a score with its stepper."
    }

    private func name(_ id: UUID) -> String { players.first { $0.id == id }?.name ?? "Player" }

    private func averageText(_ id: UUID) -> String {
        guard input.hasLoaded else { return "Loading the average" }
        return input.averages[id].map {
            "Average " + $0.formatted(.number.precision(.fractionLength(1))) + " · \(input.darts[id] ?? 0) darts"
        }
            ?? "Not enough X01 darts yet"
    }

    private func binding(for id: UUID, current: Int) -> Binding<Int> {
        Binding {
            current
        } set: { value in
            if input.changedBase != base {
                input.changed = [:]
                input.changedBase = base
            }
            input.changed[id] = value
        }
    }
}

/// The start score: a standard score or a custom score.
struct X01StartScore: View {
    @Binding var config: X01Config
    @State private var customChosen = false

    private var isCustom: Bool { customChosen || !X01Config.standardStartScores.contains(config.startScore) }

    var body: some View {
        Section("Start Score") {
            Picker("Start score", selection: scoreChoice) {
                ForEach(X01Config.standardStartScores, id: \.self) { Text("\($0)").tag($0) }
                Text("Custom").tag(0)
            }
            .pickerStyle(.menu)
            if isCustom {
                LabeledContent("Custom score") {
                    TextField("Score", value: $config.startScore, format: .number)
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                }
                if !X01Config.startScoreRange.contains(config.startScore) {
                    Text("Use a score from \(X01Config.startScoreRange.lowerBound) to \(X01Config.startScoreRange.upperBound).")
                        .font(.footnote).foregroundStyle(.red)
                }
            }
        }

    }

    private var scoreChoice: Binding<Int> {
        Binding {
            isCustom ? 0 : config.startScore
        } set: { value in
            if value == 0 {
                customChosen = true
            } else {
                customChosen = false
                config.startScore = value
            }
        }
    }

}

/// The in and out rules and the match format. Most games use the remembered values.
private struct X01MoreOptions: View {
    @Binding var config: X01Config
    @AppStorage(SettingsKeys.setup(X01State.modeID, "moreOptionsExpanded")) private var isExpanded = false

    var body: some View {
        Section {
            DisclosureGroup(isExpanded: $isExpanded.animation()) {
                Picker("In", selection: $config.inRule) {
                    ForEach(InRule.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                Picker("Out", selection: $config.outRule) {
                    ForEach(OutRule.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                MatchTargetEditor(title: "Legs", unit: "leg", target: $config.format.legs)
                Toggle("Play Sets", isOn: useSets.animation())
                if config.format.sets != nil {
                    MatchTargetEditor(title: "Sets", unit: "set", target: setsBinding)
                }
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text("More Options")
                    Text(rulesSummary).font(.footnote).foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Rules and Format")
        }
    }

    /// For example "Straight In · Double Out · First to 3 legs".
    private var rulesSummary: String {
        [config.inRule.title + " In", config.outRule.title + " Out", config.format.legs.summary(unit: "leg")]
            .joined(separator: " · ") + (config.format.sets.map { " · " + $0.summary(unit: "set") } ?? "")
    }

    private var useSets: Binding<Bool> {
        Binding { config.format.sets != nil } set: { config.format.sets = $0 ? .firstTo(3) : nil }
    }

    private var setsBinding: Binding<MatchTarget> {
        Binding { config.format.sets ?? .firstTo(3) } set: { config.format.sets = $0 }
    }
}

/// Two form rows: the kind (First to / Best of), then the count with a stepper.
struct MatchTargetEditor: View {
    let title: String
    let unit: String
    @Binding var target: MatchTarget

    var body: some View {
        Picker(title, selection: $target.kind) {
            Text("First to").tag(MatchTarget.Kind.firstTo)
            Text("Best of").tag(MatchTarget.Kind.bestOf)
        }
        .pickerStyle(.segmented)
        .onChange(of: target.kind) { _, kind in
            // Best of needs an odd count.
            if kind == .bestOf, target.count % 2 == 0 { target.count += 1 }
        }
        Stepper {
            Text(target.summary(unit: unit))
        } onIncrement: {
            target.count += target.kind == .bestOf ? 2 : 1
        } onDecrement: {
            target.count = max(1, target.count - (target.kind == .bestOf ? 2 : 1))
        }
    }
}

#Preview {
    NavigationStack {
        X01SetupView { _, _ in }
    }
    .modelContainer(PreviewData.container)
    .environment(StatsStore())
}
