import DartsCore
import SwiftData
import SwiftUI

/// The common setup screen of all modes: the main options, the players in throw order, the other
/// options ("More Options") and Start. The screen remembers the last used configuration, players and
/// random order for each mode. The players who played most in the last 30 days show first.
struct ModeSetupView<Config: GameConfig, Options: View, MoreOptions: View>: View {
    let title: String
    let mode: GameMode?
    let summary: (Config) -> String
    let onStart: (Config, [UUID]) -> Void
    @ViewBuilder let options: (Binding<Config>) -> Options
    /// The options that most games do not change. They show after the players.
    @ViewBuilder let moreOptions: (Binding<Config>) -> MoreOptions
    /// Options for the selected players (in throw order), for example the X01 handicap. They show after the players.
    var playerOptions: ((Config, [UUID]) -> AnyView)?
    /// Changes the configuration for the players in the final throw order when the game starts
    /// (for example the start score of each player). The remembered configuration does not include the change.
    var finalize: ((Config, [UUID]) -> Config)?
    /// The meaning of the player order, for the texts: "throw order", or "seed order" for a tournament.
    var orderName = "throw order"
    /// The rules for the "?" button when the screen has no game mode (a tournament).
    var rules: RulesView?
    private let modeID: String

    @Environment(\.modelContext) private var context

    @Query(filter: #Predicate<Player> { !$0.isArchived }, sort: \Player.createdAt) private var players: [Player]
    @AppStorage private var storedConfig: Data
    @AppStorage private var storedPlayers: Data
    @AppStorage private var randomOrder: Bool

    @State private var config: Config
    @State private var selectedIDs: [UUID] = []
    @State private var didLoad = false
    @State private var showNewPlayer = false
    @State private var showRules = false
    /// Made on the first appearance (a View init runs often).
    @State private var presetStore: SetupPresetStore?
    @State private var showSavePreset = false
    @State private var presetName = ""
    @State private var presetsFull = false
    @State private var presetToDelete: SetupPreset?
    /// The number of games of each player in the last 30 days, for the order of "Add Players".
    @State private var recentGameCounts: [UUID: Int] = [:]

    /// The supported number of players of the mode.
    private let playerRange: ClosedRange<Int>

    init(modeID: String, title: String, defaultConfig: Config, summary: @escaping (Config) -> String,
         onStart: @escaping (Config, [UUID]) -> Void, @ViewBuilder options: @escaping (Binding<Config>) -> Options,
         @ViewBuilder moreOptions: @escaping (Binding<Config>) -> MoreOptions,
         playerOptions: ((Config, [UUID]) -> AnyView)? = nil, finalize: ((Config, [UUID]) -> Config)? = nil,
         playerRange: ClosedRange<Int>? = nil, orderName: String = "throw order", rules: RulesView? = nil) {
        self.playerOptions = playerOptions
        self.orderName = orderName
        self.rules = rules
        self.finalize = finalize
        self.title = title
        self.mode = GameMode(rawValue: modeID)
        self.playerRange = playerRange ?? GameModes.type(for: modeID)?.playerCountRange ?? 1...8
        self.summary = summary
        self.onStart = onStart
        self.options = options
        self.moreOptions = moreOptions
        _config = State(initialValue: defaultConfig)
        _storedConfig = AppStorage(wrappedValue: Data(), SettingsKeys.setup(modeID, "lastConfig"))
        _storedPlayers = AppStorage(wrappedValue: Data(), SettingsKeys.setup(modeID, "lastPlayers"))
        _randomOrder = AppStorage(wrappedValue: false, SettingsKeys.setup(modeID, "randomOrder"))
        self.modeID = modeID
    }

    private var selectedPlayers: [Player] {
        let byID = Dictionary(players.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return selectedIDs.compactMap { byID[$0] }
    }

    /// The players who are not selected: the most games in the last 30 days first, then in creation order.
    private var availablePlayers: [Player] {
        players.enumerated()
            .filter { !selectedIDs.contains($0.element.id) }
            .sorted { (recentGameCounts[$0.element.id] ?? 0, -$0.offset) > (recentGameCounts[$1.element.id] ?? 0, -$1.offset) }
            .map(\.element)
    }

    /// The configuration that Start uses for the selected players (for example with the handicap).
    private var finalConfig: Config { finalize?(config, selectedPlayers.map(\.id)) ?? config }

    private var canStart: Bool {
        let count = selectedPlayers.count
        return config.isValid && finalConfig.isValid(playerCount: count) && playerRange.contains(count)
    }

    var body: some View {
        Form {
            options($config)

            Section {
                ForEach(selectedPlayers) { player in
                    HStack(spacing: 12) {
                        Text(randomOrder ? "?" : "\((selectedIDs.firstIndex(of: player.id) ?? 0) + 1)")
                            .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary).frame(width: 18)
                        PlayerAvatarView(player: PlayerSnapshot(player), size: 30)
                        Text(player.name)
                        Spacer()
                        Button("Remove", systemImage: "minus.circle.fill") {
                            withAnimation { selectedIDs.removeAll { $0 == player.id } }
                        }
                        .labelStyle(.iconOnly)
                        .foregroundStyle(.red)
                        .buttonStyle(.borderless)
                    }
                }
                .onMove { selectedIDs.move(fromOffsets: $0, toOffset: $1) }
                if selectedPlayers.isEmpty {
                    Text("Tap players below to add them.").foregroundStyle(.secondary)
                }
                Toggle("Random Order", isOn: $randomOrder)
            } header: {
                Text("Players in \(orderName.capitalized)")
            } footer: {
                Text(randomOrder
                     ? "The app draws a random \(orderName) when you tap Start. \(playerRangeText)."
                     : "Touch and hold a player, then drag to change the \(orderName). \(playerRangeText).")
            }

            if let playerOptions, !selectedPlayers.isEmpty {
                playerOptions(config, selectedPlayers.map(\.id))
            }

            Section("Add Players") {
                let isFull = selectedPlayers.count >= playerRange.upperBound
                ForEach(availablePlayers) { player in
                    Button {
                        withAnimation { selectedIDs.append(player.id) }
                    } label: {
                        HStack(spacing: 12) {
                            PlayerAvatarView(player: PlayerSnapshot(player), size: 30)
                            Text(player.name).foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "plus.circle.fill").foregroundStyle(Color.accentColor)
                        }
                    }
                    .disabled(isFull)
                    .accessibilityLabel("Add \(player.name)")
                }
                Button("New Player…", systemImage: "person.badge.plus") { showNewPlayer = true }
            }

            moreOptions($config)
        }
        .environment(\.setupPlayerCount, selectedPlayers.count)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                // The summary of the game that Start makes: with the players, so that it shows a handicap.
                Text(summary(finalConfig))
                    .font(.footnote).foregroundStyle(.secondary)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
                Button(action: start) {
                    Text(startTitle).font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canStart)
                .accessibilityIdentifier("Start")
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showNewPlayer) {
            // A new player is selected at once.
            PlayerEditorView(player: nil) { player in
                if selectedPlayers.count < playerRange.upperBound { selectedIDs.append(player.id) }
            }
        }
        .toolbar {
            if let presetStore {
                ToolbarItem(placement: .primaryAction) {
                    SetupPresetMenu(store: presetStore, canSave: config.isValid, onSave: {
                        presetName = summary(config)
                        showSavePreset = true
                    }, apply: apply, onDelete: { presetToDelete = $0 }, detail: { preset in
                        (try? JSONDecoder().decode(Config.self, from: preset.config)).map(summary)
                    })
                }
            }
            if mode != nil || rules != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button("Rules", systemImage: "questionmark.circle") { showRules = true }
                }
            }
        }
        .sheet(isPresented: $showRules) {
            if let rules {
                rules
            } else if let mode {
                RulesView(mode: mode)
            }
        }
        .sheet(isPresented: $showSavePreset) {
            PresetNameSheet(name: presetName, onSave: savePreset)
        }
        .confirmationDialog("Delete the preset \"\(presetToDelete?.name ?? "")\"?",
                            isPresented: Binding(get: { presetToDelete != nil }, set: { if !$0 { presetToDelete = nil } }),
                            titleVisibility: .visible, presenting: presetToDelete) { preset in
            Button("Delete Preset", role: .destructive) { presetStore?.delete(preset) }
        } message: { _ in
            Text("The options and players of the preset are removed. Games do not change.")
        }
        .alert("Too Many Presets", isPresented: $presetsFull) {
            Button("OK", role: .cancel) {}
        } message: {
            Text("A mode can have \(SetupPresets.maximum) presets. Delete a preset first.")
        }
        .onAppear(perform: loadLastSettings)
        .task { recentGameCounts = loadRecentGameCounts() }
    }

    // MARK: - Presets (G7)

    private func savePreset(_ newName: String) {
        guard let name = SetupPresets.cleanName(newName), let data = try? JSONEncoder().encode(config) else { return }
        let preset = SetupPreset(name: name, config: data, playerIDs: selectedIDs, randomOrder: randomOrder)
        if presetStore?.save(preset) == false { presetsFull = true }
    }

    /// Applies a preset. Players who are archived or deleted drop out.
    private func apply(_ preset: SetupPreset) {
        if let saved = try? JSONDecoder().decode(Config.self, from: preset.config), saved.isValid {
            config = saved
        }
        let activeIDs = Set(players.map(\.id))
        withAnimation { selectedIDs = preset.playerIDs.filter { activeIDs.contains($0) } }
        randomOrder = preset.randomOrder
    }

    /// For example "1 to 8 players".
    private var playerRangeText: String { "\(playerRange.lowerBound) to \(playerRange.upperBound) players" }

    /// "Start · 3 Players", or "Start" without players.
    private var startTitle: String {
        switch selectedPlayers.count {
        case 0: "Start"
        case 1: "Start · 1 Player"
        case let count: "Start · \(count) Players"
        }
    }

    /// Reads only the player IDs of the games of the last 30 days.
    private func loadRecentGameCounts() -> [UUID: Int] {
        let since = Calendar.current.date(byAdding: .day, value: -30, to: .now) ?? .distantPast
        var descriptor = FetchDescriptor<Game>(predicate: #Predicate { $0.createdAt > since })
        descriptor.propertiesToFetch = [\.playerIDs]
        let games = (try? context.fetch(descriptor)) ?? []
        var counts: [UUID: Int] = [:]
        for ids in games.map(\.playerIDs) {
            for id in ids { counts[id, default: 0] += 1 }
        }
        return counts
    }

    private func loadLastSettings() {
        guard !didLoad else { return }
        didLoad = true
        presetStore = SetupPresetStore(modeID: modeID)
        if let saved = try? JSONDecoder().decode(Config.self, from: storedConfig), saved.isValid {
            config = saved
        }
        if let ids = try? JSONDecoder().decode([UUID].self, from: storedPlayers) {
            let activeIDs = Set(players.map(\.id))
            selectedIDs = ids.filter { activeIDs.contains($0) }
        }
    }

    private func start() {
        let ids = selectedPlayers.map(\.id)
        storedConfig = (try? JSONEncoder().encode(config)) ?? Data()
        storedPlayers = (try? JSONEncoder().encode(ids)) ?? Data()
        let order = randomOrder ? ids.shuffled() : ids
        onStart(finalize?(config, order) ?? config, order)
    }
}

extension ModeSetupView where MoreOptions == EmptyView {
    /// A setup without "More Options".
    init(modeID: String, title: String, defaultConfig: Config, summary: @escaping (Config) -> String,
         onStart: @escaping (Config, [UUID]) -> Void, @ViewBuilder options: @escaping (Binding<Config>) -> Options) {
        self.init(modeID: modeID, title: title, defaultConfig: defaultConfig, summary: summary, onStart: onStart,
                  options: options, moreOptions: { _ in EmptyView() })
    }
}

extension EnvironmentValues {
    /// The number of selected players on the setup screen, for options that depend on it.
    @Entry var setupPlayerCount = 0
}
