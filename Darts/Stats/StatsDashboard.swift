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
    /// The statistics of each selected player in the previous period, or empty for all time.
    var previousPlayers: [PlayerStats] = []
    /// The heatmap data, only for exactly one selected player.
    var board: BoardData?
    /// The advanced statistics (A8), only for exactly one selected player with X01 visits or known targets.
    var advanced: AdvancedStats?

    /// True if the numbers of the selected players include old-app stats.
    var includesLegacy: Bool { players.contains(where: \.includesLegacy) }

    nonisolated static func calculate(_ analyses: [GameAnalysis], filter: StatsFilter,
                                      granularity: StatsEngine.Granularity,
                                      legacy: [UUID: LegacyStats] = [:], previous: StatsFilter? = nil) -> StatsReport {
        let games = StatsEngine.filtered(analyses, by: filter)
        let players = StatsEngine.playerStats(games, filter: filter, legacy: legacy)
        // The previous period never includes old-app stats: they apply only to all time.
        let previousPlayers = previous.map {
            StatsEngine.playerStats(StatsEngine.filtered(analyses, by: $0), filter: $0)
        } ?? []
        return StatsReport(
            filter: filter, games: games,
            players: players,
            everyone: StatsEngine.allPlayerStats(games, filter: filter, legacy: legacy),
            timeline: StatsEngine.timeline(games, filter: filter, granularity: granularity),
            headToHead: filter.playerIDs.count == 1
                ? StatsEngine.headToHead(games, playerID: filter.playerIDs[0], filter: filter) : [],
            previousPlayers: previousPlayers,
            board: players.count == 1 ? BoardData(stats: players[0], analyses: games) : nil,
            advanced: filter.playerIDs.count == 1
                ? AdvancedStats(playerID: filter.playerIDs[0], analyses: games).nonEmpty : nil)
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
    /// True while the statistics load for the first time: the dashboard shows placeholders.
    var isLoading = false
    /// For example "vs last week", or `nil` for all time.
    var comparisonTitle: String?
    /// The filter as text, for example "X01 (all) · All Time", for the header of the board.
    var filterSummary = ""
    /// Sets the period to All Time. The "No Games" state offers it when the period is not All Time.
    var onShowAllTime: (() -> Void)?

    @Query private var allPlayers: [Player]

    private var names: StatsPlayers { StatsPlayers(allPlayers) }

    var body: some View {
        if let report, !isLoading {
            content(report)
        } else {
            placeholder
        }
    }

    /// The layout of the key numbers with placeholder values, while the statistics load.
    private var placeholder: some View {
        Section {
            StatCardGrid(cards: StatsCatalog.keyItems(for: filter.gameType).map { .init(title: $0.title, value: "00.0") })
            .redacted(reason: .placeholder)
            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            .listRowBackground(Color.clear)
            .accessibilityLabel("Loading the statistics")
        }
    }

    @ViewBuilder
    private func content(_ report: StatsReport) -> some View {
        if filter.playerIDs.isEmpty {
            Section {
                ContentUnavailableView("No Players Selected", systemImage: "person.2",
                                       description: Text("Choose one or more players."))
            }
        } else if report.players.allSatisfy({ $0.gamesPlayed == 0 && $0.darts == 0 }) {
            Section {
                ContentUnavailableView {
                    Label("No Games", systemImage: "chart.bar")
                } description: {
                    Text("There are no completed games for this filter.")
                } actions: {
                    if let onShowAllTime, filter.period != nil {
                        Button("Show All Time", action: onShowAllTime).buttonStyle(.borderedProminent)
                    }
                }
            }
        } else {
            keyNumbers(report)
            // 60+, 100+, 140+ and 180 of each player, for X01 and "All Modes" with X01 visits.
            if showsVisitCounts, report.players.contains(where: { $0.x01.darts > 0 }) {
                Section("Scoring") {
                    ComparisonTable(items: StatsCatalog.visitCounts, players: report.players, names: names)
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
                    if let takeaway = timelineTakeaway(report.timeline) {
                        Text(takeaway).font(.subheadline.weight(.semibold))
                    }
                    TimelineChart(points: report.timeline, names: names, valueTitle: timelineTitle)
                } header: {
                    Text(timelineTitle + " over Time")
                }
            }
            Section("Segment Distribution") {
                SegmentDistributionChart(players: report.players, names: names)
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
                if let board = report.board {
                    NavigationLink("Board") {
                        HeatmapView(board: board, subtitle: filterSummary)
                    }
                    .accessibilityIdentifier("statsBoard")
                }
                if let advanced = report.advanced {
                    NavigationLink("Advanced") {
                        AdvancedStatsView(stats: advanced, subtitle: filterSummary)
                    }
                    .accessibilityIdentifier("statsAdvanced")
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
                        HeadToHeadView(records: report.headToHead, names: names)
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
                StatCardGrid(cards: items.map { item in
                    .init(title: item.title, value: item.text(for: stats), change: change(of: item, for: stats, in: report))
                })
                .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                .listRowBackground(Color.clear)
            }
        } else {
            Section("Key Numbers") {
                ComparisonTable(items: items, players: report.players, names: names)
            }
        }
    }

    /// The change of a statistic against the previous period, or `nil` without a previous value.
    private func change(of item: StatItem, for stats: PlayerStats, in report: StatsReport) -> StatCard.Change? {
        guard let comparisonTitle,
              let previous = report.previousPlayers.first(where: { $0.playerID == stats.playerID }),
              let now = item.value(stats), let before = item.value(previous) else { return nil }
        let difference = now - before
        let text = difference == 0 ? "No change" : (difference > 0 ? "▲ " : "▼ ") + StatItem.format(abs(difference), item.format)
        let isBetter: Bool? = difference == 0 ? nil : (difference > 0) == item.higherIsBetter
        return StatCard.Change(text: text + " " + comparisonTitle, isBetter: isBetter)
    }

    /// The main message of the timeline. One player: the trend of the later half against the earlier half.
    /// More players: the best player on average.
    private func timelineTakeaway(_ points: [StatsEngine.TimelinePoint]) -> String? {
        let higherIsBetter = filter.gameType != .klockan && filter.gameType != .showdown
        // Checkout Clash and The Heist have a percentage timeline.
        let format: StatItem.Format = filter.gameType == .checkoutClash || filter.gameType == .heist ? .percent : .decimal
        let byPlayer = Dictionary(grouping: points, by: \.playerID)
        func mean(_ values: some Collection<Double>) -> Double { values.reduce(0, +) / Double(max(values.count, 1)) }
        if byPlayer.count == 1, let series = byPlayer.values.first {
            let values = series.sorted { $0.date < $1.date }.map(\.value)
            guard values.count >= 4 else { return nil }
            let difference = mean(values.suffix(values.count / 2)) - mean(values.prefix(values.count / 2))
            if abs(difference) < 0.005 { return "\(timelineTitle) is steady" }
            let isBetter = (difference > 0) == higherIsBetter
            return "\(timelineTitle) is " + (difference > 0 ? "up " : "down ") + StatItem.format(abs(difference), format)
                + (isBetter ? ": better in the later half" : ": worse in the later half")
        }
        let means = byPlayer.mapValues { mean($0.map(\.value)) }
        guard let best = (higherIsBetter ? means.max { $0.value < $1.value } : means.min { $0.value < $1.value }) else {
            return nil
        }
        return "Best: \(names.name(best.key)), " + StatItem.format(best.value, format) + " on average"
    }

    private var timelineTitle: String {
        switch filter.gameType {
        case .x01Combined, .x01: "3-Dart Average"
        case .cricket: "MPR"
        case .shanghai: "Average Score"
        case .klockan: "Darts to Finish"
        case .treben: "Visit Average"
        case .colours: "Points per Round"
        case .showdown: "Darts to Finish"
        case .checkoutClash: "Checkout %"
        case .cartographer: "Wedges per Game"
        case .heist: "Lock Hit %"
        case .doubleOrNothing: "Points per Round"
        case .all: ""
        }
    }

    private var showsVisitCounts: Bool {
        switch filter.gameType {
        case .all, .x01Combined, .x01: true
        case .cricket, .shanghai, .klockan, .treben, .colours, .showdown, .checkoutClash, .cartographer, .heist, .doubleOrNothing: false
        }
    }

    private var detailsTitle: String? {
        switch filter.gameType {
        case .x01Combined, .x01: "Double Hit Rates"
        case .cricket: "Marks per Target"
        case .shanghai: "Hit % per Number"
        case .klockan: "Hit % per Target"
        case .treben, .colours, .showdown, .checkoutClash, .cartographer, .heist, .doubleOrNothing, .all: nil
        }
    }
}

/// A card with one key number.
struct StatCard: View {
    /// The change against the previous period, for example "▲ 2.10 vs last week".
    struct Change {
        var text: String
        /// True if the change is an improvement, `nil` for no change.
        var isBetter: Bool?
    }

    let title: String
    let value: String
    var change: Change?
    /// True in a `StatCardGrid`: the card fills the height of its row.
    var fillsHeight = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            Text(value).font(.title2.weight(.bold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            if let change {
                // The arrow and the words carry the meaning. The colour only supports them.
                Text(change.text)
                    .font(.caption2.weight(.semibold)).monospacedDigit()
                    .foregroundStyle(change.isBetter.map { $0 ? Color.goodText : Color.red } ?? Color.secondary)
                    .lineLimit(3)
                    .minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .frame(maxHeight: fillsHeight ? .infinity : nil, alignment: .top)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// Stat cards in 2 columns. The cards of a row have the same height, also at large text sizes.
struct StatCardGrid: View {
    struct Card {
        var title: String
        var value: String
        var change: StatCard.Change?
    }

    let cards: [Card]

    var body: some View {
        Grid(horizontalSpacing: 10, verticalSpacing: 10) {
            ForEach(Array(stride(from: 0, to: cards.count, by: 2)), id: \.self) { start in
                GridRow {
                    ForEach(start..<min(start + 2, cards.count), id: \.self) { index in
                        StatCard(title: cards[index].title, value: cards[index].value, change: cards[index].change,
                                 fillsHeight: true)
                    }
                    if start + 1 == cards.count {
                        Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
                    }
                }
            }
        }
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
