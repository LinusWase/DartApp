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

    /// The views give a fixed `now` (see `StatsView.now`), so that the filter is the same at each redraw.
    func filter(playerIDs: [UUID], now: Date) -> StatsFilter {
        StatsFilter(gameType: gameType, period: period.range(custom: customRange, now: now), playerIDs: playerIDs)
    }

    /// The filter of the previous period, for the change of the key numbers. `nil` for all time.
    /// The previous period stops at the same point as `now` in the current period, so the views must give
    /// a fixed `now`: with `Date.now` the filter changed at each redraw, and the report never stopped.
    func previousFilter(playerIDs: [UUID], now: Date) -> StatsFilter? {
        period.previousRange(custom: customRange, now: now).map {
            StatsFilter(gameType: gameType, period: $0, playerIDs: playerIDs)
        }
    }

    private var customRange: ClosedRange<Date> { customStart...max(customStart, customEnd) }

    /// True if the old-app stats apply to this filter (SPEC §7.4).
    var legacyApplies: Bool {
        includeLegacy && period == .allTime && (gameType == .all || gameType == .x01Combined)
    }

    /// For example "X01 (all) · All Time".
    var summary: String {
        let periodText = period == .custom
            ? (customStart.formatted(date: .abbreviated, time: .omitted) + " – "
               + customEnd.formatted(date: .abbreviated, time: .omitted))
            : period.title
        let type = if case .x01(let score) = gameType { "X01 · \(score)" } else { gameType.title }
        return "\(type) · \(periodText)"
    }

    // MARK: Remembered values

    /// The game type, the period and the old-app switch as one string, for `@AppStorage`.
    /// A custom range is not remembered: it starts again at the last month.
    var storageValue: String {
        let type = switch gameType {
        case .all: "all"
        case .x01Combined: "x01"
        case .x01(let score): "x01-\(score)"
        case .cricket: "cricket"
        case .shanghai: "shanghai"
        case .klockan: "klockan"
        case .treben: "treben"
        case .colours: "colours"
        case .showdown: "showdown"
        case .checkoutClash: "checkoutClash"
        case .cartographer: "cartographer"
        case .heist: "heist"
        case .doubleOrNothing: "doubleOrNothing"
        }
        return [type, period.rawValue, includeLegacy ? "1" : "0"].joined(separator: "|")
    }

    /// Reads a value of `storageValue`. Unknown parts keep their default.
    mutating func restore(_ value: String) {
        let parts = value.split(separator: "|").map(String.init)
        guard parts.count == 3 else { return }
        switch parts[0] {
        case "all": gameType = .all
        case "x01": gameType = .x01Combined
        case "cricket": gameType = .cricket
        case "shanghai": gameType = .shanghai
        case "klockan": gameType = .klockan
        case "treben": gameType = .treben
        case "colours": gameType = .colours
        case "showdown": gameType = .showdown
        case "checkoutClash": gameType = .checkoutClash
        case "cartographer": gameType = .cartographer
        case "heist": gameType = .heist
        case "doubleOrNothing": gameType = .doubleOrNothing
        case let text where text.hasPrefix("x01-"):
            if let score = Int(text.dropFirst(4)) { gameType = .x01(startScore: score) }
        default: break
        }
        if let stored = StatsPeriod(rawValue: parts[1]) { period = stored }
        includeLegacy = parts[2] != "0"
    }
}

/// One row with the filter summary. A tap opens the filter sheet (UX audit S1).
struct StatsFilterSummaryRow: View {
    let text: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: "line.3.horizontal.decrease.circle.fill")
                    .font(.title2).foregroundStyle(Color.accentColor)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Filters").font(.caption).foregroundStyle(.secondary)
                    Text(text).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.up.chevron.down").font(.footnote).foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityLabel("Filters: \(text)")
        .accessibilityIdentifier("Filters")
    }
}

/// The filter controls in a sheet, with Done.
struct StatsFilterSheet<Extra: View>: View {
    @Binding var values: StatsFilterValues
    let x01StartScores: [Int]
    var hasLegacy = false
    @ViewBuilder var extra: () -> Extra

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                StatsFilterSection(values: $values, x01StartScores: x01StartScores, hasLegacy: hasLegacy, extra: extra)
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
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
                // A remembered start score shows also before the statistics load.
                ForEach(scoresWithSelection, id: \.self) { score in
                    Text("X01 · \(score)").tag(StatsGameType.x01(startScore: score))
                }
                Text("Cricket").tag(StatsGameType.cricket)
                Text("Shanghai").tag(StatsGameType.shanghai)
                Text("Klockan").tag(StatsGameType.klockan)
                Text("Treben").tag(StatsGameType.treben)
                Text("Colours").tag(StatsGameType.colours)
                Text("Showdown").tag(StatsGameType.showdown)
                Text("Checkout Clash").tag(StatsGameType.checkoutClash)
                Text("Dart Cartographer").tag(StatsGameType.cartographer)
                Text("The Heist").tag(StatsGameType.heist)
                Text("Double or Nothing").tag(StatsGameType.doubleOrNothing)
            }
            Picker("Period", selection: $values.period) {
                ForEach(StatsPeriod.allCases) { Text($0.title).tag($0) }
            }
            if values.period == .custom {
                DatePicker("From", selection: $values.customStart, displayedComponents: .date)
                DatePicker("To", selection: $values.customEnd, in: values.customStart..., displayedComponents: .date)
            }
            if hasLegacy {
                Toggle("Include Old App Stats", isOn: $values.includeLegacy)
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

extension StatsFilterSection {
    /// The start scores of the games, and the selected one if it is not in the list.
    var scoresWithSelection: [Int] {
        guard case .x01(let selected) = values.gameType, !x01StartScores.contains(selected) else { return x01StartScores }
        return (x01StartScores + [selected]).sorted()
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
    @State private var showFilters = false
    /// The time of the periods. It changes only at appear and after a load, so that the report key is stable.
    @State private var now = Date.now
    @AppStorage(SettingsKeys.statsFilter) private var storedFilter = ""

    private var filter: StatsFilter { values.filter(playerIDs: selectedIDs, now: now) }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    StatsFilterSummaryRow(text: filterSummary) { showFilters = true }
                }
                StatsDashboard(filter: filter, report: model.currentReport,
                               granularity: chosenGranularity($granularity, chosen: $granularityChosen),
                               isLoading: !store.hasLoaded, comparisonTitle: values.period.comparisonTitle,
                               filterSummary: values.summary, onShowAllTime: { values.period = .allTime })
            }
            .navigationTitle("Stats")
            .refreshable { await store.refreshIfNeeded(container: context.container) }
            .sheet(isPresented: $showFilters) {
                StatsFilterSheet(values: $values, x01StartScores: store.x01StartScores, hasLegacy: !store.legacy.isEmpty) {
                    NavigationLink {
                        PlayerSelectionView(players: players, selectedIDs: $selectedIDs)
                    } label: {
                        LabeledContent("Players", value: playersSummary)
                    }
                }
            }
        }
        .task { await store.refreshIfNeeded(container: context.container) }
        .onAppear {
            now = .now
            selectDefaultPlayers()
            // The Stats tab and the player statistics share the remembered filter: read it at each appear.
            values.restore(storedFilter)
        }
        .onChange(of: values) { storedFilter = values.storageValue }
        .onChange(of: reportKey, initial: true) { _, key in
            model.update(analyses: store.analyses, legacy: store.legacy, key: key)
        }
        .onChange(of: store.version, initial: true) {
            now = .now
            if !granularityChosen { granularity = defaultGranularity(gameCount: store.analyses.count) }
        }
    }

    private var reportKey: StatsReportModel.Key {
        StatsReportModel.Key(filter: filter, version: store.version, granularity: granularity,
                             includeLegacy: values.includeLegacy, previous: values.previousFilter(playerIDs: selectedIDs, now: now))
    }

    /// For example "X01 (all) · All Time · 4 Players · Old App Stats".
    private var filterSummary: String {
        let count = selectedIDs.count
        let players = count == 0 ? "No Players" : (count <= 2 ? playersSummary : "\(count) Players")
        return values.summary + " · " + players
            + (!store.legacy.isEmpty && values.legacyApplies ? " · Old App Stats" : "")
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
    @State private var showFilters = false
    @State private var profile = PersonalStatsModel()
    /// The time of the periods, as in `StatsView`.
    @State private var now = Date.now
    @AppStorage(SettingsKeys.statsFilter) private var storedFilter = ""
    @AppStorage(SettingsKeys.profilePeriod) private var profilePeriod = ProfilePeriod.lastTenSessions

    private var filter: StatsFilter { values.filter(playerIDs: [player.id], now: now) }

    private var profileKey: PersonalStatsModel.Key {
        PersonalStatsModel.Key(playerID: player.id, period: profilePeriod, version: store.version,
                               includeLegacy: values.includeLegacy, usualTarget: player.usualScoringTargetCode,
                               day: Calendar.current.startOfDay(for: now))
    }

    var body: some View {
        List {
            Section {
                // A small header: the navigation bar shows the name too, and the key numbers come first.
                HStack(spacing: 12) {
                    PlayerAvatarView(player: PlayerSnapshot(player), size: 40)
                    VStack(alignment: .leading) {
                        Text(player.name).font(.title3.bold())
                        if player.isArchived { Text("Archived").font(.subheadline).foregroundStyle(.secondary) }
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 16))
            }
            .listSectionSpacing(.compact)
            PlayerProfileSections(playerName: player.name, report: store.hasLoaded ? profile.currentReport : nil,
                                  period: $profilePeriod)
            Section("All Statistics") {
                StatsFilterSummaryRow(text: values.summary
                                      + (store.legacy[player.id] != nil && values.legacyApplies ? " · Old App Stats" : "")) {
                    showFilters = true
                }
            }
            StatsDashboard(filter: filter, report: model.currentReport,
                           granularity: chosenGranularity($granularity, chosen: $granularityChosen),
                           showsLeaderboard: false, isLoading: !store.hasLoaded,
                           comparisonTitle: values.period.comparisonTitle, filterSummary: values.summary,
                           onShowAllTime: { values.period = .allTime })
        }
        .adviceSheetHost()
        .sheet(isPresented: $showFilters) {
            StatsFilterSheet(values: $values, x01StartScores: store.x01StartScores,
                             hasLegacy: store.legacy[player.id] != nil) { EmptyView() }
        }
        .onAppear {
            now = .now
            // The Stats tab and the player statistics share the remembered filter: read it at each appear.
            values.restore(storedFilter)
        }
        .onChange(of: values) { storedFilter = values.storageValue }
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
                                           includeLegacy: values.includeLegacy,
                                           previous: values.previousFilter(playerIDs: [player.id], now: now)),
                  initial: true) { _, key in
            model.update(analyses: store.analyses, legacy: store.legacy, key: key)
        }
        .onChange(of: profileKey, initial: true) { _, key in
            profile.update(analyses: store.analyses, legacy: store.legacy[player.id], key: key)
        }
        .onChange(of: store.version, initial: true) {
            now = .now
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
