import DartsCore
import SwiftData
import SwiftUI

/// The Stats tab: filters at the top, then the dashboard.
struct StatsView: View {
    @Environment(\.modelContext) private var context
    @Environment(StatsStore.self) private var store
    @Query(sort: \Player.createdAt) private var players: [Player]

    @State private var gameType = StatsGameType.all
    @State private var period = StatsPeriod.allTime
    @State private var customStart = Calendar.current.date(byAdding: .month, value: -1, to: .now) ?? .now
    @State private var customEnd = Date.now
    @State private var selectedIDs: [UUID] = []
    @State private var didSelectDefault = false

    var body: some View {
        NavigationStack {
            List {
                filterSection
                StatsDashboard(filter: filter)
            }
            .navigationTitle("Stats")
            .overlay(alignment: .top) {
                if store.isLoading { ProgressView().padding(.top, 4) }
            }
            .refreshable { await store.refreshIfNeeded(container: context.container) }
        }
        .task { await store.refreshIfNeeded(container: context.container) }
        .onAppear(perform: selectDefaultPlayers)
    }

    private var filter: StatsFilter {
        StatsFilter(gameType: gameType, period: period.range(custom: customStart...max(customStart, customEnd)),
                    playerIDs: selectedIDs)
    }

    /// The X01 start scores that the completed games use.
    private var x01StartScores: [Int] {
        Set(store.analyses.compactMap(\.x01StartScore)).sorted()
    }

    private var filterSection: some View {
        Section {
            Picker("Game", selection: $gameType) {
                Text(StatsGameType.all.title).tag(StatsGameType.all)
                Text(StatsGameType.x01Combined.title).tag(StatsGameType.x01Combined)
                ForEach(x01StartScores, id: \.self) { score in
                    Text("X01 · \(score)").tag(StatsGameType.x01(startScore: score))
                }
                Text("Cricket").tag(StatsGameType.cricket)
                Text("Shanghai").tag(StatsGameType.shanghai)
                Text("Klockan").tag(StatsGameType.klockan)
            }
            Picker("Period", selection: $period) {
                ForEach(StatsPeriod.allCases) { Text($0.title).tag($0) }
            }
            if period == .custom {
                DatePicker("From", selection: $customStart, displayedComponents: .date)
                DatePicker("To", selection: $customEnd, in: customStart..., displayedComponents: .date)
            }
            NavigationLink {
                PlayerSelectionView(players: players, selectedIDs: $selectedIDs)
            } label: {
                LabeledContent("Players", value: playersSummary)
            }
        }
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
    @State private var gameType = StatsGameType.all
    @State private var period = StatsPeriod.allTime
    @State private var showEditor = false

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
            Section {
                Picker("Game", selection: $gameType) {
                    Text(StatsGameType.all.title).tag(StatsGameType.all)
                    Text(StatsGameType.x01Combined.title).tag(StatsGameType.x01Combined)
                    Text("Cricket").tag(StatsGameType.cricket)
                    Text("Shanghai").tag(StatsGameType.shanghai)
                    Text("Klockan").tag(StatsGameType.klockan)
                }
                Picker("Period", selection: $period) {
                    ForEach(StatsPeriod.allCases.filter { $0 != .custom }) { Text($0.title).tag($0) }
                }
            }
            StatsDashboard(filter: StatsFilter(gameType: gameType, period: period.range(custom: Date.now...Date.now),
                                               playerIDs: [player.id]),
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
    }
}

#Preview {
    StatsView()
        .modelContainer(PreviewData.container)
        .environment(StatsStore())
}
