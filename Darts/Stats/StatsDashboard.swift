import DartsCore
import SwiftData
import SwiftUI

/// The statistics for one filter, calculated off the main thread.
nonisolated struct StatsReport: Sendable {
    var filter: StatsFilter
    /// The filtered games (game type and period).
    var games: [GameAnalysis]
    /// The statistics of each selected player, in the order of the filter.
    var players: [PlayerStats]
    /// The statistics of all players with games in the filter, for the leaderboard.
    var everyone: [PlayerStats]
    var timeline: [StatsEngine.TimelinePoint]
    /// The head-to-head records, only for exactly one selected player.
    var headToHead: [HeadToHead]
    /// True if a selected player has old-app stats (also when the filter does not include them).
    var selectedHaveLegacy = false

    /// True if the numbers of the selected players include old-app stats.
    var includesLegacy: Bool { players.contains(where: \.includesLegacy) }
    /// True if the leaderboard (all players) includes old-app stats.
    var leaderboardIncludesLegacy: Bool { everyone.contains(where: \.includesLegacy) }

    nonisolated static func calculate(_ analyses: [GameAnalysis], filter: StatsFilter,
                                      granularity: StatsEngine.Granularity,
                                      legacy: [UUID: LegacyStats] = [:]) -> StatsReport {
        let games = StatsEngine.filtered(analyses, by: filter)
        return StatsReport(
            filter: filter, games: games,
            players: StatsEngine.playerStats(games, filter: filter, legacy: legacy),
            everyone: StatsEngine.allPlayerStats(games, filter: filter, legacy: legacy),
            timeline: StatsEngine.timeline(games, filter: filter, granularity: granularity),
            headToHead: filter.playerIDs.count == 1
                ? StatsEngine.headToHead(games, playerID: filter.playerIDs[0], filter: filter) : [],
            selectedHaveLegacy: filter.playerIDs.contains { legacy[$0] != nil })
    }
}

/// The player names for the statistics, also for archived players.
struct StatsPlayers {
    let byID: [UUID: PlayerSnapshot]

    /// Names that two or more players share get a number, so that chart series stay apart.
    private let uniqueNames: [UUID: String]

    init(_ players: [Player]) {
        byID = Dictionary(players.map { ($0.id, PlayerSnapshot($0)) }, uniquingKeysWith: { first, _ in first })
        var seen: [String: Int] = [:]
        var unique: [UUID: String] = [:]
        for player in players.sorted(by: { $0.createdAt < $1.createdAt }) {
            let count = seen[player.name, default: 0] + 1
            seen[player.name] = count
            unique[player.id] = count == 1 ? player.name : "\(player.name) (\(count))"
        }
        uniqueNames = unique
    }

    func snapshot(_ id: UUID) -> PlayerSnapshot { byID[id] ?? .unknown(id: id) }
    func name(_ id: UUID) -> String { uniqueNames[id] ?? snapshot(id).name }
}

/// The content of a statistics screen for a filter: key numbers, charts and links to the details.
/// The owner (StatsView, PlayerStatsView) calculates the report with `StatsReportModel` and passes it in.
struct StatsDashboard: View {
    let filter: StatsFilter
    let report: StatsReport?
    @Binding var granularity: StatsEngine.Granularity
    var showsLeaderboard = true

    @Query private var allPlayers: [Player]

    private var names: StatsPlayers { StatsPlayers(allPlayers) }

    var body: some View {
        if let report {
            content(report)
        } else {
            Section { ProgressView().frame(maxWidth: .infinity) }
        }
    }

    @ViewBuilder
    private func content(_ report: StatsReport) -> some View {
        if filter.playerIDs.isEmpty {
            Section {
                ContentUnavailableView("No Players Selected", systemImage: "person.2",
                                       description: Text("Choose one or more players."))
            }
        } else if report.players.allSatisfy({ $0.gamesPlayed == 0 }) {
            Section {
                ContentUnavailableView("No Games", systemImage: "chart.bar",
                                       description: Text("There are no completed games for this filter."))
            }
        } else {
            keyNumbers(report)
            if report.includesLegacy {
                Section {
                    Label("Includes stats imported from the old app (segment counts estimated).",
                          systemImage: "clock.arrow.circlepath")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            if filter.gameType.modeID != nil, !report.timeline.isEmpty {
                Section {
                    Picker("Group by", selection: $granularity) {
                        Text("Game").tag(StatsEngine.Granularity.game)
                        Text("Week").tag(StatsEngine.Granularity.week)
                        Text("Month").tag(StatsEngine.Granularity.month)
                    }
                    .pickerStyle(.segmented)
                    TimelineChart(points: report.timeline, names: names, valueTitle: timelineTitle)
                } header: {
                    Text(timelineTitle + " over Time")
                } footer: {
                    if report.selectedHaveLegacy {
                        Text("Old app stats are not in this chart: the old app has no dates.")
                    }
                }
            }
            Section {
                SegmentDistributionChart(players: report.players, names: names)
            } header: {
                Text("Segment Distribution")
            } footer: {
                if report.players.contains(where: \.includesLegacy) {
                    Text("The lighter part of each bar comes from the old app (estimated). The old app counted bounce-outs as misses.")
                }
            }
            Section("More") {
                NavigationLink("All Statistics") {
                    AllStatsView(report: report, names: names)
                }
                if let details = detailsTitle {
                    NavigationLink(details) {
                        ModeDetailsView(report: report, names: names)
                    }
                }
                NavigationLink("Segments") {
                    SegmentTableView(players: report.players, names: names)
                }
                NavigationLink("Visit Combinations") {
                    CombinationsView(report: report, names: names)
                }
                if showsLeaderboard {
                    NavigationLink("Leaderboard") {
                        switch filter.gameType {
                        case .x01Combined, .x01: LeaderboardTablesView(report: report, names: names)
                        default: LeaderboardView(report: report, names: names)
                        }
                    }
                }
                if !report.headToHead.isEmpty {
                    NavigationLink("Head-to-Head") {
                        HeadToHeadView(records: report.headToHead, names: names, hasLegacy: report.selectedHaveLegacy)
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func keyNumbers(_ report: StatsReport) -> some View {
        let items = StatsCatalog.keyItems(for: filter.gameType)
        if report.players.count == 1, let stats = report.players.first {
            Section {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                    ForEach(items) { item in
                        StatCard(title: item.title, value: item.text(for: stats))
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                .listRowBackground(Color.clear)
            }
        } else {
            Section("Key Numbers") {
                ComparisonTable(items: items, players: report.players, names: names)
            }
        }
    }

    private var timelineTitle: String {
        switch filter.gameType {
        case .x01Combined, .x01: "3-Dart Average"
        case .cricket: "MPR"
        case .shanghai: "Average Score"
        case .klockan: "Darts to Finish"
        case .all: ""
        }
    }

    private var detailsTitle: String? {
        switch filter.gameType {
        case .x01Combined, .x01: "Double Hit Rates"
        case .cricket: "Marks per Target"
        case .shanghai: "Hit % per Number"
        case .klockan: "Hit % per Target"
        case .all: nil
        }
    }
}

/// A card with one key number.
struct StatCard: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            Text(value).font(.title2.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// A table with one row for each statistic and one column for each player.
struct ComparisonTable: View {
    let items: [StatItem]
    let players: [PlayerStats]
    let names: StatsPlayers

    var body: some View {
        ScrollView(.horizontal) {
            Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 8) {
                GridRow {
                    Text("").gridColumnAlignment(.leading)
                    ForEach(players, id: \.playerID) { player in
                        Text(names.name(player.playerID)).font(.caption.weight(.semibold)).lineLimit(1)
                    }
                }
                Divider()
                ForEach(items) { item in
                    let best = bestIndex(for: item)
                    GridRow {
                        Text(item.title).font(.subheadline).gridColumnAlignment(.leading)
                        ForEach(players.indices, id: \.self) { index in
                            Text(item.text(for: players[index]))
                                .font(.subheadline.monospacedDigit().weight(index == best ? .bold : .regular))
                                .foregroundStyle(index == best ? Color.accentColor : .primary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, 4)
        }
    }

    /// The index of the best player for the statistic, or `nil` with fewer than 2 values.
    private func bestIndex(for item: StatItem) -> Int? {
        let values = players.enumerated().compactMap { index, stats in item.value(stats).map { (index, $0) } }
        guard values.count > 1, Set(values.map(\.1)).count > 1 else { return nil }
        return (item.higherIsBetter ? values.max { $0.1 < $1.1 } : values.min { $0.1 < $1.1 })?.0
    }
}
