import DartsCore
import SwiftData
import SwiftUI

/// The filter values that the Stats tab and the player statistics share.
struct StatsFilterValues: Equatable {
    var gameType = StatsGameType.all
    /// The toggle "Include old app stats" (SPEC §7.4).
    var includeLegacy = true
    var period = StatsPeriod.allTime
    var customStart = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
    var customEnd = Date.now

    func filter(playerIDs: [UUID]) -> StatsFilter {
        StatsFilter(gameType: gameType, period: period.range(custom: customStart...max(customStart, customEnd)),
                    playerIDs: playerIDs)
    }
}

/// The game type and period controls (SPEC §7.1). The X01 start scores come from the completed games.
struct StatsFilterSection<Extra: View>: View {
    @Binding var values: StatsFilterValues
    let x01StartScores: [Int]
    /// True if any player (StatsView) or this player (PlayerStatsView) has old-app stats.
    var hasLegacy = false
    @ViewBuilder var extra: () -> Extra

    var body: some View {
        Section {
            Picker("Game", selection: $values.gameType) {
                Text(StatsGameType.all.title).tag(StatsGameType.all)
                Text(StatsGameType.x01Combined.title).tag(StatsGameType.x01Combined)
                ForEach(x01StartScores, id: \.self) { score in
                    Text("X01 · \(score)").tag(StatsGameType.x01(startScore: score))
                }
                Text("Cricket").tag(StatsGameType.cricket)
                Text("Shanghai").tag(StatsGameType.shanghai)
                Text("Klockan").tag(StatsGameType.klockan)
            }
            Picker("Period", selection: $values.period) {
                ForEach(StatsPeriod.allCases) { Text($0.title).tag($0) }
            }
            if values.period == .custom {
                DatePicker("From", selection: $values.customStart, displayedComponents: .date)
                DatePicker("To", selection: $values.customEnd, in: values.customStart..., displayedComponents: .date)
            }
            if hasLegacy {
                Toggle("Include old app stats", isOn: $values.includeLegacy)
            }
            extra()
        } footer: {
            if hasLegacy, values.includeLegacy,
               !(values.period == .allTime && (values.gameType == .all || values.gameType == .x01Combined)) {
                Text("Old app stats apply only to \"All Modes\" or \"X01 (all)\" with \"All Time\".")
            }
        }
    }
}

/// The Stats tab: filters at the top, then the dashboard.
struct StatsView: View {
    @Environment(\.modelContext) private var context
    @Environment(StatsStore.self) private var store
    @Query(sort: \Player.createdAt) private var players: [Player]

    @State private var values = StatsFilterValues()
    @State private var selectedIDs: [UUID] = []
    @State private var didSelectDefault = false
    @State private var granularity = StatsEngine.Granularity.game
    @State private var granularityChosen = false
    @State private var model = StatsReportModel()

    private var filter: StatsFilter { values.filter(playerIDs: selectedIDs) }

    var body: some View {
        NavigationStack {
            List {
                StatsFilterSection(values: $values, x01StartScores: store.x01StartScores, hasLegacy: !store.legacy.isEmpty) {
                    NavigationLink {
                        PlayerSelectionView(players: players, selectedIDs: $selectedIDs)
                    } label: {
                        LabeledContent("Players", value: playersSummary)
                    }
                }
                StatsDashboard(filter: filter, report: model.currentReport,
                               granularity: chosenGranularity($granularity, chosen: $granularityChosen))
            }
            .navigationTitle("Stats")
            .overlay(alignment: .top) {
                if store.isLoading { ProgressView().padding(.top, 4) }
            }
            .refreshable { await store.refreshIfNeeded(container: context.container) }
        }
        .task { await store.refreshIfNeeded(container: context.container) }
        .onAppear(perform: selectDefaultPlayers)
        .onChange(of: reportKey, initial: true) { _, key in
            model.update(analyses: store.analyses, legacy: store.legacy, key: key)
        }
        .onChange(of: store.version, initial: true) {
            if !granularityChosen { granularity = defaultGranularity(gameCount: store.analyses.count) }
        }
    }

    private var reportKey: StatsReportModel.Key {
        StatsReportModel.Key(filter: filter, version: store.version, granularity: granularity,
                             includeLegacy: values.includeLegacy)
    }

    private var playersSummary: String {
        let names = selectedIDs.compactMap { id in players.first { $0.id == id }?.name }
        if names.isEmpty { return "None" }
        return names.count <= 2 ? names.formatted(.list(type: .and)) : "\(names.count) players"
    }

    /// The first time, select the active players (at most 4).
    private func selectDefaultPlayers() {
        guard !didSelectDefault, selectedIDs.isEmpty else { return }
        didSelectDefault = true
        selectedIDs = Array(players.filter { !$0.isArchived }.prefix(4).map(\.id))
    }
}

extension StatsStore {
    /// The X01 start scores that the completed games use.
    var x01StartScores: [Int] { Set(analyses.compactMap(\.x01StartScore)).sorted() }
}

/// Selects one or more players for the statistics. Archived players are in their own section.
struct PlayerSelectionView: View {
    let players: [Player]
    @Binding var selectedIDs: [UUID]

    var body: some View {
        List {
            Section {
                Button("Select All Active") { selectedIDs = players.filter { !$0.isArchived }.map(\.id) }
                Button("Clear") { selectedIDs = [] }
            }
            section(players.filter { !$0.isArchived }, title: "Players")
            let archived = players.filter(\.isArchived)
            if !archived.isEmpty { section(archived, title: "Archived") }
        }
        .navigationTitle("Players")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(_ list: [Player], title: String) -> some View {
        Section(title) {
            ForEach(list) { player in
                Button {
                    if let index = selectedIDs.firstIndex(of: player.id) {
                        selectedIDs.remove(at: index)
                    } else {
                        selectedIDs.append(player.id)
                    }
                } label: {
                    HStack(spacing: 12) {
                        PlayerAvatarView(player: PlayerSnapshot(player), size: 28)
                        Text(player.name).foregroundStyle(.primary)
                        Spacer()
                        if selectedIDs.contains(player.id) {
                            Image(systemName: "checkmark").foregroundStyle(Color.accentColor)
                        }
                    }
                }
                .accessibilityAddTraits(selectedIDs.contains(player.id) ? .isSelected : [])
            }
        }
    }
}

/// The statistics of one player, from the Players tab. Edit opens the player editor.
struct PlayerStatsView: View {
    let player: Player

    @Environment(\.modelContext) private var context
    @Environment(StatsStore.self) private var store
    @State private var values = StatsFilterValues()
    @State private var granularity = StatsEngine.Granularity.game
    @State private var granularityChosen = false
    @State private var model = StatsReportModel()
    @State private var showEditor = false

    private var filter: StatsFilter { values.filter(playerIDs: [player.id]) }

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    PlayerAvatarView(player: PlayerSnapshot(player), size: 56)
                    VStack(alignment: .leading) {
                        Text(player.name).font(.title2.bold())
                        if player.isArchived { Text("Archived").font(.subheadline).foregroundStyle(.secondary) }
                    }
                }
                .listRowBackground(Color.clear)
            }
            StatsFilterSection(values: $values, x01StartScores: store.x01StartScores,
                               hasLegacy: store.legacy[player.id] != nil) { EmptyView() }
            StatsDashboard(filter: filter, report: model.currentReport,
                           granularity: chosenGranularity($granularity, chosen: $granularityChosen),
                           showsLeaderboard: false)
        }
        .navigationTitle(player.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { showEditor = true }
            }
        }
        .sheet(isPresented: $showEditor) { PlayerEditorView(player: player) }
        .task { await store.refreshIfNeeded(container: context.container) }
        .onChange(of: StatsReportModel.Key(filter: filter, version: store.version, granularity: granularity,
                                           includeLegacy: values.includeLegacy),
                  initial: true) { _, key in
            model.update(analyses: store.analyses, legacy: store.legacy, key: key)
        }
        .onChange(of: store.version, initial: true) {
            if !granularityChosen {
                let games = store.analyses.filter { $0.player(player.id) != nil }.count
                granularity = defaultGranularity(gameCount: games)
            }
        }
    }
}

/// The default grouping of the timeline: by game for few games, by week for many (a chart with
/// thousands of points is slow and hard to read).
func defaultGranularity(gameCount: Int) -> StatsEngine.Granularity {
    gameCount > 150 ? .week : .game
}

/// A binding that remembers that the user chose a grouping, so that the default does not change it again.
func chosenGranularity(_ value: Binding<StatsEngine.Granularity>, chosen: Binding<Bool>) -> Binding<StatsEngine.Granularity> {
    Binding {
        value.wrappedValue
    } set: {
        value.wrappedValue = $0
        chosen.wrappedValue = true
    }
}

#Preview {
    StatsView()
        .modelContainer(PreviewData.container)
        .environment(StatsStore())
}
