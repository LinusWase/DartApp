import DartsCore
import SwiftData
import SwiftUI

/// The common setup screen of all modes: the mode options, the players in throw order and Start.
/// The screen remembers the last used configuration, players and random order for each mode.
struct ModeSetupView<Config: GameConfig, Options: View>: View {
    let title: String
    let mode: GameMode?
    let summary: (Config) -> String
    let onStart: (Config, [UUID]) -> Void
    @ViewBuilder let options: (Binding<Config>) -> Options

    @Query(filter: #Predicate<Player> { !$0.isArchived }, sort: \Player.createdAt) private var players: [Player]
    @AppStorage private var storedConfig: Data
    @AppStorage private var storedPlayers: Data
    @AppStorage private var randomOrder: Bool

    @State private var config: Config
    @State private var selectedIDs: [UUID] = []
    @State private var didLoad = false
    @State private var showNewPlayer = false
    @State private var showRules = false

    /// The supported number of players in all modes.
    static var playerRange: ClosedRange<Int> { 1...8 }

    init(modeID: String, title: String, defaultConfig: Config, summary: @escaping (Config) -> String,
         onStart: @escaping (Config, [UUID]) -> Void, @ViewBuilder options: @escaping (Binding<Config>) -> Options) {
        self.title = title
        self.mode = GameMode(rawValue: modeID)
        self.summary = summary
        self.onStart = onStart
        self.options = options
        _config = State(initialValue: defaultConfig)
        _storedConfig = AppStorage(wrappedValue: Data(), SettingsKeys.setup(modeID, "lastConfig"))
        _storedPlayers = AppStorage(wrappedValue: Data(), SettingsKeys.setup(modeID, "lastPlayers"))
        _randomOrder = AppStorage(wrappedValue: false, SettingsKeys.setup(modeID, "randomOrder"))
    }

    private var selectedPlayers: [Player] {
        let byID = Dictionary(players.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return selectedIDs.compactMap { byID[$0] }
    }

    private var availablePlayers: [Player] { players.filter { !selectedIDs.contains($0.id) } }

    private var canStart: Bool { config.isValid && Self.playerRange.contains(selectedPlayers.count) }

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
                Toggle("Random order", isOn: $randomOrder)
            } header: {
                Text("Players in Throw Order")
            } footer: {
                Text(randomOrder
                     ? "The app draws a random throw order when you tap Start. 1 to 8 players."
                     : "Touch and hold a player, then drag to change the throw order. 1 to 8 players.")
            }

            Section("Add Players") {
                let isFull = selectedPlayers.count >= Self.playerRange.upperBound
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
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 6) {
                Text(summary(config)).font(.footnote).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
                Button(action: start) {
                    Text("Start").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .disabled(!canStart)
            }
            .padding(.horizontal)
            .padding(.vertical, 8)
            .background(.bar)
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showNewPlayer) { PlayerEditorView(player: nil) }
        .toolbar {
            if mode != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button("Rules", systemImage: "questionmark.circle") { showRules = true }
                }
            }
        }
        .sheet(isPresented: $showRules) {
            if let mode { RulesView(mode: mode) }
        }
        .onAppear(perform: loadLastSettings)
    }

    private func loadLastSettings() {
        guard !didLoad else { return }
        didLoad = true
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
        onStart(config, randomOrder ? ids.shuffled() : ids)
    }
}
