import DartsCore
import SwiftUI

/// The X01 leaderboard as in the old app: one table for each category, players as rows.
/// Each table is ranked by its main column. Tap a column header to sort by that column.
struct LeaderboardTablesView: View {
    let report: StatsReport
    let names: StatsPlayers

    struct Category: Identifiable {
        let id: String
        let title: String
        let columns: [StatItem]
        /// The index of the main column, which ranks the table at first.
        let main: Int
    }

    private static func item(_ id: String) -> StatItem {
        (StatsCatalog.x01 + StatsCatalog.common).first { $0.id == id }!
    }

    static let categories: [Category] = [
        Category(id: "matches", title: "Games",
                 columns: ["matchesPlayed", "matchesWon", "matchWinPct"].map { item($0) }, main: 2),
        Category(id: "legs", title: "Legs", columns: ["legsPlayed", "legsWon", "legWinPct"].map { item($0) }, main: 2),
        Category(id: "darts", title: "Darts",
                 columns: ["darts", "dartsPerMatch", "doublePct", "triplePct"].map { item($0) }, main: 0),
        Category(id: "averages", title: "Averages", columns: ["avg", "first9"].map { item($0) }, main: 0),
        Category(id: "visits", title: "Visits",
                 columns: ["highVisit", "v60", "v100", "v140", "v180"].map { item($0) }, main: 0),
        Category(id: "checkout", title: "Checkout",
                 columns: ["highOut", "bestLeg", "checkout"].map { item($0) }, main: 2),
    ]

    /// Short column titles, so that the tables fit on a phone.
    private static let shortTitles: [String: String] = [
        "matchesPlayed": "Played", "matchesWon": "Won", "matchWinPct": "Win %",
        "legsPlayed": "Played", "legsWon": "Won", "legWinPct": "Win %",
        "darts": "Total", "dartsPerMatch": "Per Game", "doublePct": "Double %", "triplePct": "Triple %",
        "avg": "3-Dart", "first9": "First 9", "highVisit": "Max", "highOut": "Max", "bestLeg": "Min Darts",
        "checkout": "Checkout %",
    ]

    private static func title(_ item: StatItem) -> String { shortTitles[item.id] ?? item.title }

    /// The sort column and direction of each table.
    @State private var sort: [String: (column: Int, descending: Bool)] = [:]

    private var players: [PlayerStats] { report.everyone.filter { $0.gamesPlayed > 0 } }

    var body: some View {
        List {
            ForEach(Self.categories) { category in
                Section(category.title) {
                    ScrollView(.horizontal) {
                        table(category)
                            .padding(.vertical, 4)
                    }
                }
            }
        }
        .navigationTitle("Leaderboard")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func state(_ category: Category) -> (column: Int, descending: Bool) {
        sort[category.id] ?? (category.main, category.columns[category.main].higherIsBetter)
    }

    private func ranked(_ category: Category) -> [PlayerStats] {
        let (column, descending) = state(category)
        let item = category.columns[column]
        return players.sorted { a, b in
            switch (item.value(a), item.value(b)) {
            case let (x?, y?) where x != y: return descending ? x > y : x < y
            case (nil, _?): return false // players without a value go last
            case (_?, nil): return true
            default: return names.name(a.playerID) < names.name(b.playerID)
            }
        }
    }

    private func table(_ category: Category) -> some View {
        let (sortColumn, descending) = state(category)
        return Grid(alignment: .trailing, horizontalSpacing: 14, verticalSpacing: 8) {
            GridRow {
                Text("#").gridColumnAlignment(.leading)
                Text("Player").gridColumnAlignment(.leading)
                ForEach(category.columns.indices, id: \.self) { index in
                    Button {
                        let current = state(category)
                        sort[category.id] = current.column == index
                            ? (index, !current.descending) : (index, category.columns[index].higherIsBetter)
                    } label: {
                        HStack(spacing: 2) {
                            Text(Self.title(category.columns[index]))
                            if index == sortColumn {
                                Image(systemName: descending ? "chevron.down" : "chevron.up").font(.caption2)
                            }
                        }
                        .font(.caption.weight(index == sortColumn ? .bold : .semibold))
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel("Sort \(category.title) by \(category.columns[index].title)")
                    .accessibilityAddTraits(index == sortColumn ? .isSelected : [])
                }
            }
            Divider()
            ForEach(Array(ranked(category).enumerated()), id: \.element.playerID) { rank, stats in
                // The leader of the sort column is bold, in the accent colour, with a crown.
                let isLeader = rank == 0 && category.columns[sortColumn].value(stats) != nil
                GridRow {
                    Group {
                        if isLeader {
                            Image(systemName: "crown.fill").font(.caption).foregroundStyle(Color.accentColor)
                                .accessibilityLabel("Leader")
                        } else {
                            Text("\(rank + 1)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    HStack(spacing: 6) {
                        PlayerAvatarView(player: names.snapshot(stats.playerID), size: 22)
                        Text(names.name(stats.playerID)).lineLimit(1).truncationMode(.middle)
                            .fontWeight(isLeader ? .bold : .regular)
                            .frame(maxWidth: 140, alignment: .leading)
                    }
                    ForEach(category.columns.indices, id: \.self) { index in
                        Text(category.columns[index].text(for: stats))
                            .font(.subheadline.monospacedDigit().weight(index == sortColumn ? .semibold : .regular))
                            .foregroundStyle(isLeader && index == sortColumn ? Color.accentColor : Color.primary)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        }
    }
}
