import DartsCore
import SwiftData
import SwiftUI

/// A screen of the Train section of the Play tab.
enum TrainingRoute: String, Hashable, CaseIterable {
    case daily, targetPractice, checkoutTrainer, beatAverage, threeDart, history

    var title: String {
        switch self {
        case .daily: "Daily Challenge"
        case .targetPractice: "Target Practice"
        case .checkoutTrainer: "Checkout Trainer"
        case .beatAverage: "Beat Your Average"
        case .threeDart: "Three-Dart Challenge"
        case .history: "Training History"
        }
    }

    var detail: String {
        switch self {
        case .daily: DailyChallenge.challenge(forDay: DailyChallenge.dayKey(for: .now)).title + " · new every day."
        case .targetPractice: "Your weak targets, random targets or one target."
        case .checkoutTrainer: "Finish numbers within a dart limit."
        case .beatAverage: "Score above your recent average."
        case .threeDart: "30 targets, 1 dart each. 3 points for a hit."
        case .history: "Daily challenges and personal bests."
        }
    }

    var systemImage: String {
        switch self {
        case .daily: "calendar"
        case .targetPractice: "scope"
        case .checkoutTrainer: "flag.checkered"
        case .beatAverage: "chart.line.uptrend.xyaxis"
        case .threeDart: "3.circle"
        case .history: "trophy"
        }
    }

    /// The stored mode of the screen, for the rules.
    var mode: GameMode? {
        switch self {
        case .daily, .targetPractice, .threeDart: .drill
        case .checkoutTrainer: .checkoutTrainer
        case .beatAverage: .scoringDrill
        case .history: nil
        }
    }
}

/// Calculates the training overview of a player off the main thread. An older result never replaces a newer one.
@Observable
final class TrainingOverviewModel {
    private(set) var overview: TrainingOverview?
    private var key: Key?
    private var task: Task<Void, Never>?

    struct Key: Hashable {
        var playerID: UUID
        var version: Int
    }

    func update(analyses: [GameAnalysis], key: Key) {
        guard key != self.key else { return }
        // A new version of the same player keeps the old values until the new values are ready.
        if key.playerID != self.key?.playerID { overview = nil }
        self.key = key
        task?.cancel()
        task = Task {
            let result = await Task.detached(priority: .userInitiated) {
                TrainingOverview.calculate(playerID: key.playerID, analyses: analyses, now: .now)
            }.value
            guard !Task.isCancelled, self.key == key else { return }
            overview = result
        }
    }
}

/// The common setup of a training: the options, one player and Start. The player is remembered for all trainings.
struct TrainingSetupForm<Options: View>: View {
    let route: TrainingRoute
    /// The summary above Start, or `nil` when Start is not possible.
    let summary: (TrainingOverview?) -> String?
    let onStart: (UUID, TrainingOverview?) -> Void
    @ViewBuilder let options: (TrainingOverview?) -> Options

    @Environment(\.modelContext) private var context
    @Environment(StatsStore.self) private var stats
    @Query(filter: #Predicate<Player> { !$0.isArchived }, sort: \Player.createdAt) private var players: [Player]
    @AppStorage(SettingsKeys.setup("training", "player")) private var storedPlayer = ""
    @State private var model = TrainingOverviewModel()
    @State private var showRules = false
    @State private var showNewPlayer = false

    private var selectedID: UUID? {
        let ids = players.map(\.id)
        if let stored = UUID(uuidString: storedPlayer), ids.contains(stored) { return stored }
        return ids.first
    }

    /// The overview of the selected player, or `nil` while it loads.
    private var overview: TrainingOverview? {
        model.overview.flatMap { $0.playerID == selectedID ? $0 : nil }
    }

    var body: some View {
        Form {
            options(overview)
            Section {
                ForEach(players) { player in
                    Button {
                        storedPlayer = player.id.uuidString
                    } label: {
                        HStack(spacing: 12) {
                            PlayerAvatarView(player: PlayerSnapshot(player), size: 30)
                            Text(player.name).foregroundStyle(.primary)
                            Spacer()
                            if player.id == selectedID {
                                Image(systemName: "checkmark").foregroundStyle(Color.accentColor).font(.headline)
                            }
                        }
                    }
                    .tint(.primary)
                    .accessibilityAddTraits(player.id == selectedID ? .isSelected : [])
                }
                Button("New Player…", systemImage: "person.badge.plus") { showNewPlayer = true }
            } header: {
                Text("Player")
            } footer: {
                Text("Training is for one player. Training darts count in the board and the accuracy, not in games or wins.")
            }
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                if let text = summary(overview) {
                    Text(text).font(.footnote).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                }
                Button {
                    if let selectedID { onStart(selectedID, overview) }
                } label: {
                    Text("Start").font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .disabled(selectedID == nil || summary(overview) == nil)
                .accessibilityIdentifier("Start")
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .navigationTitle(route.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if route.mode != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button("Rules", systemImage: "questionmark.circle") { showRules = true }
                }
            }
        }
        .sheet(isPresented: $showRules) {
            if let mode = route.mode { RulesView(mode: mode) }
        }
        .sheet(isPresented: $showNewPlayer) {
            PlayerEditorView(player: nil) { storedPlayer = $0.id.uuidString }
        }
        .task { await stats.refreshIfNeeded(container: context.container) }
        .onChange(of: [stats.version, stats.hasLoaded ? 1 : 0], initial: true) { update() }
        .onChange(of: selectedID) { update() }
    }

    private func update() {
        guard stats.hasLoaded, let selectedID else { return }
        model.update(analyses: stats.analyses, key: .init(playerID: selectedID, version: stats.version))
    }
}

/// A row with a value that loads: a spinner until the overview is ready.
private struct OverviewRow: View {
    let title: String
    let value: String?

    var body: some View {
        LabeledContent(title) {
            if let value { Text(value).monospacedDigit() } else { ProgressView() }
        }
    }
}

// MARK: - Daily challenge (B1)

struct DailyChallengeSetupView: View {
    let onStart: (DrillConfig, UUID) -> Void

    private let day = DailyChallenge.dayKey(for: .now)
    private var config: DrillConfig { DailyChallenge.config(forDay: day) }
    private var challenge: DailyChallenge.Challenge { DailyChallenge.challenge(forDay: day) }

    var body: some View {
        TrainingSetupForm(route: .daily, summary: { _ in config.summary + " · \(config.totalDarts) darts" },
                          onStart: { id, _ in onStart(config, id) }) { overview in
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text(challenge.title).font(.title2.bold())
                    Text(challenge.goal)
                    Text(targetsText).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                .padding(.vertical, 4)
                .accessibilityElement(children: .combine)
                OverviewRow(title: "Your best today", value: overview.map { $0.dailyToday.map { "\($0) points" } ?? "Not played" })
                OverviewRow(title: "Personal best", value: overview.map { $0.dailyBest.map { "\($0) points" } ?? "–" })
            } header: {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            } footer: {
                Text("Each dart scores 3 points for the target and 1 point for the number in another ring. All iPhones get the same challenge on the same day.")
            }
        }
    }

    /// For example "D7 · D5 · D13 · … (30 darts)".
    private var targetsText: String {
        let unique = config.targets.reduce(into: [Segment]()) { if $0.last != $1 { $0.append($1) } }
        let shown = unique.prefix(8).map(\.label).joined(separator: " · ")
        return (unique.count > 8 ? shown + " · …" : shown) + " (\(config.totalDarts) darts)"
    }
}

// MARK: - Target practice (B2)

struct TargetPracticeSetupView: View {
    let onStart: (DrillConfig, UUID) -> Void

    enum Kind: String, CaseIterable { case weaknesses, random, specific }
    enum Ring: String, CaseIterable { case single, double, triple }

    @AppStorage(SettingsKeys.setup("targetPractice", "kind")) private var kind = Kind.weaknesses
    @AppStorage(SettingsKeys.setup("targetPractice", "ring")) private var randomRing = TargetPractice.Ring.doubles.rawValue
    @AppStorage(SettingsKeys.setup("targetPractice", "specificRing")) private var specificRing = Ring.double
    @AppStorage(SettingsKeys.setup("targetPractice", "specificNumber")) private var specificNumber = 20

    var body: some View {
        TrainingSetupForm(route: .targetPractice, summary: summary, onStart: start) { overview in
            Section {
                Picker("Targets", selection: $kind) {
                    Text("My Weaknesses").tag(Kind.weaknesses)
                    Text("Random").tag(Kind.random)
                    Text("One Target").tag(Kind.specific)
                }
                .pickerStyle(.segmented)
                switch kind {
                case .weaknesses:
                    if let overview {
                        if overview.weakTargets.isEmpty {
                            Text("No clear weak targets yet. Play more X01 finishes or drills, or choose Random.")
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(overview.weakTargets, id: \.segment) { target in
                                LabeledContent(target.segment.label, value: TrainingText.rate(
                                    target.accuracy.successes, of: target.accuracy.attempts))
                            }
                        }
                    } else {
                        OverviewRow(title: "Targets", value: nil)
                    }
                case .random:
                    Picker("Ring", selection: $randomRing) {
                        Text("Singles").tag(TargetPractice.Ring.singles.rawValue)
                        Text("Doubles").tag(TargetPractice.Ring.doubles.rawValue)
                        Text("Triples").tag(TargetPractice.Ring.triples.rawValue)
                        Text("Mixed").tag(TargetPractice.Ring.mixed.rawValue)
                    }
                case .specific:
                    Picker("Ring", selection: $specificRing.animation()) {
                        Text("Single").tag(Ring.single)
                        Text("Double").tag(Ring.double)
                        Text("Triple").tag(Ring.triple)
                    }
                    Picker("Number", selection: $specificNumber) {
                        ForEach(Array(1...20) + (specificRing == .triple ? [] : [25]), id: \.self) { number in
                            Text(number == 25 ? "Bull" : "\(number)").tag(number)
                        }
                    }
                }
            } footer: {
                Text(footer)
            }
            Section("Your Target Practice") {
                OverviewRow(title: "Target hits", value: overview.map { totals in
                    totals.targetPractice.map { TrainingText.rate($0.exactHits, of: $0.darts) } ?? "–"
                })
            }
        }
        // There is no triple bull: go back to 20.
        .onChange(of: specificRing, initial: true) { _, ring in
            if ring == .triple, specificNumber == 25 { specificNumber = 20 }
        }
    }

    private var footer: String {
        switch kind {
        case .weaknesses:
            "Your weak doubles and your weakest numbers and rings from all games, with your hit rate. \(TargetPractice.weakDartsPerTarget) darts each."
        case .random:
            "\(TargetPractice.randomTargetCount) random targets, \(TargetPractice.randomDartsPerTarget) darts each."
        case .specific:
            "\(TargetPractice.specificDarts) darts at one target."
        }
    }

    private var specificTarget: Segment {
        let number = specificRing == .triple && specificNumber == 25 ? 20 : specificNumber
        if number == 25 { return specificRing == .double ? .bull : .outerBull }
        return switch specificRing {
        case .single: .single(number)
        case .double: .double(number)
        case .triple: .triple(number)
        }
    }

    private func config(_ overview: TrainingOverview?) -> DrillConfig? {
        switch kind {
        case .weaknesses:
            guard let targets = overview?.weakTargets, !targets.isEmpty else { return nil }
            return TargetPractice.weaknesses(targets.map(\.segment))
        case .random:
            return TargetPractice.random(TargetPractice.Ring(rawValue: randomRing) ?? .doubles, seed: .random(in: .min ... .max))
        case .specific:
            return TargetPractice.specific(specificTarget)
        }
    }

    private func summary(_ overview: TrainingOverview?) -> String? {
        switch kind {
        case .weaknesses:
            guard let targets = overview?.weakTargets, !targets.isEmpty else { return nil }
            return "\(targets.count) targets · \(targets.count * TargetPractice.weakDartsPerTarget) darts"
        case .random:
            return "\(TargetPractice.randomTargetCount) targets · "
                + "\(TargetPractice.randomTargetCount * TargetPractice.randomDartsPerTarget) darts"
        case .specific:
            return "\(specificTarget.label) · \(TargetPractice.specificDarts) darts"
        }
    }

    private func start(_ playerID: UUID, _ overview: TrainingOverview?) {
        if let config = config(overview) { onStart(config, playerID) }
    }
}

// MARK: - Checkout trainer (B3)

struct CheckoutTrainerSetupView: View {
    let onStart: (CheckoutTrainerConfig, UUID) -> Void

    /// A difficulty raw value, or "weakest".
    @AppStorage(SettingsKeys.setup(CheckoutTrainerState.modeID, "level")) private var level = TrainingDifficulty.medium.rawValue
    @AppStorage(SettingsKeys.setup(CheckoutTrainerState.modeID, "dartLimit")) private var dartLimit = 9
    @AppStorage(SettingsKeys.setup(CheckoutTrainerState.modeID, "outRule")) private var outRule = OutRule.double

    var body: some View {
        TrainingSetupForm(route: .checkoutTrainer, summary: summary, onStart: start) { overview in
            Section {
                Picker("Numbers", selection: $level) {
                    ForEach(TrainingDifficulty.allCases, id: \.self) { difficulty in
                        let range = CheckoutTrainer.range(difficulty)
                        Text("\(difficulty.title) · \(range.lowerBound)–\(range.upperBound)").tag(difficulty.rawValue)
                    }
                    Text("My Weakest Range").tag("weakest")
                }
                if level == "weakest" {
                    OverviewRow(title: "Weakest range", value: overview.map { overview in
                        guard let range = overview.weakestRange else {
                            return "Not enough data yet (\(overview.largestRangeSample)/\(Gate.checkoutRange.minimum))"
                        }
                        let rate = overview.weakestRangeConversion.map {
                            " · " + TrainingText.rate($0.successes, of: $0.attempts)
                        } ?? ""
                        return "\(range.lowerBound)–\(range.upperBound)" + rate
                    })
                }
                Picker("Dart Limit", selection: $dartLimit) {
                    ForEach(CheckoutTrainerConfig.dartLimits, id: \.self) { Text("\($0) darts").tag($0) }
                }
                Picker("Out", selection: $outRule) {
                    ForEach(OutRule.allCases, id: \.self) { Text($0.title + " Out").tag($0) }
                }
            } footer: {
                Text("\(CheckoutTrainerConfig.sessionNumbers) numbers. X01 rules: a bust ends the visit and the score goes back. The attempt ends at the finish or at the dart limit. With 3 darts, no bogey numbers.")
            }
            Section {
                let settings = CheckoutTrainerSettings(dartLimit: dartLimit, outRule: outRule)
                OverviewRow(title: "Conversion", value: overview.map { overview in
                    overview.checkoutBySettings[settings].map {
                        TrainingText.rate($0.conversion.successes, of: $0.conversion.attempts)
                    } ?? "–"
                })
                OverviewRow(title: "Darts per finish", value: overview.map { overview in
                    overview.checkoutBySettings[settings]?.dartsPerFinish.map(TrainingText.decimal) ?? "–"
                })
            } header: {
                Text("Your Checkout Training")
            } footer: {
                Text("With \(dartLimit) darts and \(outRule.title) Out.")
            }
        }
    }

    private func range(_ overview: TrainingOverview?) -> ClosedRange<Int>? {
        if let difficulty = TrainingDifficulty(rawValue: level) { return CheckoutTrainer.range(difficulty) }
        return overview?.weakestRange
    }

    private func summary(_ overview: TrainingOverview?) -> String? {
        guard let range = range(overview) else { return nil }
        return "\(range.lowerBound)–\(range.upperBound) · \(dartLimit) darts · \(outRule.title) Out"
    }

    private func start(_ playerID: UUID, _ overview: TrainingOverview?) {
        guard let range = range(overview) else { return }
        let numbers = CheckoutTrainer.numbers(in: range, dartLimit: dartLimit, outRule: outRule,
                                              seed: .random(in: .min ... .max))
        let config = CheckoutTrainerConfig(numbers: numbers, dartLimit: dartLimit, outRule: outRule,
                                           difficulty: TrainingDifficulty(rawValue: level))
        if config.isValid { onStart(config, playerID) }
    }
}

// MARK: - Beat your average (B4)

struct BeatAverageSetupView: View {
    let onStart: (ScoringDrillConfig, UUID) -> Void

    @AppStorage(SettingsKeys.setup(ScoringDrillState.modeID, "visits")) private var visits = ScoringDrillConfig.defaultVisits
    /// The text that the player entered, or `nil` to use the suggestion.
    @State private var entered: String?

    var body: some View {
        TrainingSetupForm(route: .beatAverage, summary: summary, onStart: start) { overview in
            Section {
                Stepper("\(visits) visits", value: $visits, in: ScoringDrillConfig.visitRange)
                LabeledContent("Target Average") {
                    TextField("Average", text: Binding {
                        entered ?? overview?.suggestedTarget.map(TrainingText.decimal) ?? ""
                    } set: { entered = $0 })
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .monospacedDigit()
                        .accessibilityIdentifier("targetAverage")
                }
                if entered != nil, overview?.suggestedTarget != nil {
                    Button("Use the Suggested Target") { entered = nil }
                }
            } footer: {
                if entered != nil, target(overview) == nil {
                    Text("Enter an average from \(Self.format(ScoringDrillConfig.targetRange.lowerBound)) to \(Self.format(ScoringDrillConfig.targetRange.upperBound)).")
                        .foregroundStyle(.red)
                } else {
                    Text(footer(overview))
                }
            }
            Section("Your Best") {
                OverviewRow(title: "Best average", value: overview.map { $0.scoringBest.map(TrainingText.decimal) ?? "–" })
            }
        }
    }

    /// The entered target (a decimal point or a decimal comma), or the suggestion. `nil` if out of range.
    private func target(_ overview: TrainingOverview?) -> Double? {
        guard let entered else { return overview?.suggestedTarget }
        let text = entered.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: ".")
        guard let value = Double(text) else { return nil }
        let rounded = (value * 10).rounded() / 10
        return ScoringDrillConfig.targetRange.contains(rounded) ? rounded : nil
    }

    private static func format(_ value: Double) -> String { TrainingText.decimal(value) }

    private func footer(_ overview: TrainingOverview?) -> String {
        guard let overview else { return "Loading your recent average." }
        if overview.suggestedTarget != nil {
            return "Suggested: your X01 average of the last 10 sessions + 5 %. Each dart scores its face value, with no bust."
        }
        return "Not enough X01 darts in the last 10 sessions (minimum \(Gate.trendX01Darts.minimum)). Enter a target."
    }

    private func config(_ overview: TrainingOverview?) -> ScoringDrillConfig? {
        guard let target = target(overview) else { return nil }
        let config = ScoringDrillConfig(visits: visits, targetAverage: target)
        return config.isValid ? config : nil
    }

    private func summary(_ overview: TrainingOverview?) -> String? {
        config(overview).map { "\($0.visits) visits · target " + TrainingText.decimal($0.targetAverage) }
    }

    private func start(_ playerID: UUID, _ overview: TrainingOverview?) {
        if let config = config(overview) { onStart(config, playerID) }
    }
}

// MARK: - Three-dart challenge (B5)

struct ThreeDartSetupView: View {
    let onStart: (DrillConfig, UUID) -> Void

    @AppStorage(SettingsKeys.setup("threeDart", "difficulty")) private var difficulty = TrainingDifficulty.medium

    var body: some View {
        TrainingSetupForm(route: .threeDart, summary: { _ in "\(difficulty.title) · 30 darts · maximum 90 points" },
                          onStart: { id, _ in
                              onStart(ThreeDartChallenge.config(difficulty, seed: .random(in: .min ... .max)), id)
                          }) { overview in
            Section {
                Picker("Difficulty", selection: $difficulty) {
                    ForEach(TrainingDifficulty.allCases, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            } footer: {
                Text(footer)
            }
            Section("Personal Bests") {
                ForEach(TrainingDifficulty.allCases, id: \.self) { level in
                    OverviewRow(title: level.title, value: overview.map { $0.threeDartBests[level].map { "\($0) points" } ?? "–" })
                }
            }
        }
    }

    private var footer: String {
        switch difficulty {
        case .easy: "Singles 1–20 and 25. A new random order each time."
        case .medium: "Singles, doubles and triples of 15–20, 25 and the bull."
        case .hard: "All doubles and triples, and the bull."
        }
    }
}

// MARK: - History

/// The daily challenge history and the personal bests of the training player.
struct TrainingHistoryView: View {
    @Environment(\.modelContext) private var context
    @Environment(StatsStore.self) private var stats
    @Query(filter: #Predicate<Player> { !$0.isArchived }, sort: \Player.createdAt) private var players: [Player]
    @AppStorage(SettingsKeys.setup("training", "player")) private var storedPlayer = ""
    @State private var model = TrainingHistoryModel()

    private var selected: Player? {
        players.first { $0.id.uuidString == storedPlayer } ?? players.first
    }

    var body: some View {
        List {
            if let history = model.history {
                Section("Personal Bests") {
                    ForEach(TrainingDifficulty.allCases, id: \.self) { level in
                        LabeledContent("Three-Dart · \(level.title)",
                                       value: history.overview.threeDartBests[level].map { "\($0) points" } ?? "–")
                    }
                    LabeledContent("Beat Your Average", value: history.overview.scoringBest.map(TrainingText.decimal) ?? "–")
                    LabeledContent("Checkout conversion (all settings)", value: history.overview.checkout.map {
                        TrainingText.rate($0.conversion.successes, of: $0.conversion.attempts)
                    } ?? "–")
                    LabeledContent("Target practice hits", value: history.overview.targetPractice.map {
                        TrainingText.rate($0.exactHits, of: $0.darts)
                    } ?? "–")
                }
                Section {
                    if history.daily.isEmpty {
                        Text("No daily challenges yet.").foregroundStyle(.secondary)
                    }
                    ForEach(history.daily, id: \.day) { day in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(DailyChallenge.challenge(id: day.challengeID)?.title ?? day.challengeID).font(.headline)
                                Text(Self.date(of: day.day)).font(.subheadline).foregroundStyle(.secondary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("\(day.best.counters.score) points").font(.headline).monospacedDigit()
                                if day.attempts > 1 {
                                    Text("best of \(day.attempts)").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                } header: {
                    Text("Daily Challenges")
                } footer: {
                    Text("The best completed attempt of each day.")
                }
            }
        }
        .overlay {
            if players.isEmpty {
                ContentUnavailableView("No Players", systemImage: "person.2", description: Text("Add a player first."))
            } else if model.history == nil {
                ProgressView("Loading the history")
            }
        }
        .navigationTitle("Training History")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if players.count > 1 {
                ToolbarItem(placement: .primaryAction) {
                    Menu {
                        Picker("Player", selection: $storedPlayer) {
                            ForEach(players) { Text($0.name).tag($0.id.uuidString) }
                        }
                    } label: {
                        // The name shows, so that it is clear whose history this is.
                        Label(selected?.name ?? "Player", systemImage: "person.crop.circle")
                            .labelStyle(.titleAndIcon)
                    }
                }
            }
        }
        .task { await stats.refreshIfNeeded(container: context.container) }
        .onChange(of: [stats.version, stats.hasLoaded ? 1 : 0], initial: true) { update() }
        .onChange(of: storedPlayer) { update() }
    }

    private func update() {
        guard stats.hasLoaded, let id = selected?.id else { return }
        model.update(analyses: stats.analyses, key: .init(playerID: id, version: stats.version))
    }

    /// For example "Thu 3 Dec 2026".
    static func date(of day: Int) -> String {
        let components = DateComponents(year: day / 10000, month: day / 100 % 100, day: day % 100)
        return Calendar.current.date(from: components)?.formatted(.dateTime.weekday().day().month(.abbreviated).year())
            ?? "\(day)"
    }
}

@Observable
final class TrainingHistoryModel {
    nonisolated struct History: Sendable {
        var overview: TrainingOverview
        var daily: [TrainingResults.DailyDay]
    }

    private(set) var history: History?
    private var key: TrainingOverviewModel.Key?
    private var task: Task<Void, Never>?

    func update(analyses: [GameAnalysis], key: TrainingOverviewModel.Key) {
        guard key != self.key else { return }
        self.key = key
        history = nil
        task?.cancel()
        task = Task {
            let result = await Task.detached(priority: .userInitiated) {
                History(overview: TrainingOverview.calculate(playerID: key.playerID, analyses: analyses, now: .now),
                        daily: TrainingResults.dailyHistory(playerID: key.playerID, analyses: analyses))
            }.value
            guard !Task.isCancelled, self.key == key else { return }
            history = result
        }
    }
}

#Preview("Daily") {
    NavigationStack { DailyChallengeSetupView { _, _ in } }
        .modelContainer(PreviewData.container)
        .environment(StatsStore())
}

#Preview("Checkout trainer") {
    NavigationStack { CheckoutTrainerSetupView { _, _ in } }
        .modelContainer(PreviewData.container)
        .environment(StatsStore())
}

#Preview("Target practice") {
    NavigationStack { TargetPracticeSetupView { _, _ in } }
        .modelContainer(PreviewData.container)
        .environment(StatsStore())
}

#Preview("Beat your average") {
    NavigationStack { BeatAverageSetupView { _, _ in } }
        .modelContainer(PreviewData.container)
        .environment(StatsStore())
}

#Preview("Three-dart challenge") {
    NavigationStack { ThreeDartSetupView { _, _ in } }
        .modelContainer(PreviewData.container)
        .environment(StatsStore())
}

#Preview("History") {
    NavigationStack { TrainingHistoryView() }
        .modelContainer(PreviewData.container)
        .environment(StatsStore())
}
