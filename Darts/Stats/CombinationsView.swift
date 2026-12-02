import DartsCore
import SwiftData
import SwiftUI

/// The visit combinations: the most common ones, and the combinations for each visit score.
struct CombinationsView: View {
    let report: StatsReport
    let names: StatsPlayers

    enum Mode: String, CaseIterable { case mostCommon = "Most Common", byScore = "By Score" }

    @State private var mode = Mode.mostCommon
    @State private var exactOrder = false
    @State private var shownCount = 20
    @State private var results: [CombinationStats]?
    @State private var scoreText = ""
    @State private var scorePlayerID: UUID?

    private struct Key: Hashable { var exactOrder: Bool; var players: [UUID]; var games: [UUID] }

    var body: some View {
        List {
            Section {
                Picker("View", selection: $mode) {
                    ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                Toggle("Exact order", isOn: $exactOrder)
            } footer: {
                Text((exactOrder ? "Different orders are different combinations."
                      : "The order does not matter: 1 · 20 · 5 is the same as 20 · 5 · 1. Miss is 0, bounce-out is B.")
                     + (report.selectedHaveLegacy ? " Only games from this app: the old app has no visit data." : ""))
            }
            if let results {
                if results.allSatisfy({ $0.visitCount == 0 }) {
                    Section { Text("No visits in this filter.").foregroundStyle(.secondary) }
                } else {
                    switch mode {
                    case .mostCommon: mostCommon(results)
                    case .byScore: byScore(results)
                    }
                }
            } else {
                Section { ProgressView().frame(maxWidth: .infinity) }
            }
        }
        .navigationTitle("Visit Combinations")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: Key(exactOrder: exactOrder, players: report.filter.playerIDs, games: report.games.map(\.gameID))) {
            let games = report.games
            let ids = report.filter.playerIDs
            let exact = exactOrder
            results = nil
            let calculated = await Task.detached(priority: .userInitiated) {
                ids.map { CombinationStats.calculate(playerID: $0, analyses: games, exactOrder: exact) }
            }.value
            // A newer key cancelled this task: do not show the older result.
            guard !Task.isCancelled else { return }
            results = calculated
        }
    }

    // MARK: - Most common

    @ViewBuilder
    private func mostCommon(_ results: [CombinationStats]) -> some View {
        if results.count == 1, let stats = results.first {
            Section {
                ForEach(stats.ranked.prefix(shownCount), id: \.combination) { item in
                    NavigationLink {
                        OccurrencesView(combination: item.combination, occurrences: stats.occurrences[item.combination] ?? [])
                    } label: {
                        CombinationRow(item: item)
                    }
                }
                if stats.ranked.count > shownCount {
                    Button("Show More") { shownCount += 20 }
                }
            } header: {
                Text("\(stats.visitCount.formatted()) visits")
            }
        } else {
            // Compare: the top combinations of each player side by side.
            Section {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 16) {
                        ForEach(results, id: \.playerID) { stats in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(names.name(stats.playerID)).font(.headline)
                                ForEach(stats.ranked.prefix(10), id: \.combination) { item in
                                    HStack {
                                        Text(item.combination.label).font(.subheadline.monospacedDigit())
                                        Spacer(minLength: 8)
                                        Text("×\(item.count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                                    }
                                }
                            }
                            .frame(width: 150, alignment: .leading)
                        }
                    }
                    .padding(.vertical, 4)
                }
            } header: {
                Text("Top 10 for each player")
            }
        }
    }

    // MARK: - By score

    @ViewBuilder
    private func byScore(_ results: [CombinationStats]) -> some View {
        Section {
            TextField("Type a score, for example 50", text: $scoreText)
                .keyboardType(.numberPad)
        }
        if let score = Int(scoreText), (0...180).contains(score) {
            ForEach(results, id: \.playerID) { stats in
                Section(results.count > 1 ? "\(names.name(stats.playerID)) · \(score)" : "Score \(score)") {
                    let items = stats.combinations(withScore: score)
                    if items.isEmpty {
                        Text("Not thrown").foregroundStyle(.secondary)
                    }
                    ForEach(items, id: \.combination) { item in
                        NavigationLink {
                            OccurrencesView(combination: item.combination, occurrences: stats.occurrences[item.combination] ?? [])
                        } label: {
                            CombinationRow(item: item)
                        }
                    }
                }
            }
        } else if let stats = results.first(where: { $0.playerID == scorePlayerID }) ?? results.first {
            if results.count > 1 {
                Section {
                    Picker("Player", selection: Binding { scorePlayerID ?? stats.playerID } set: { scorePlayerID = $0 }) {
                        ForEach(results, id: \.playerID) { Text(names.name($0.playerID)).tag($0.playerID) }
                    }
                }
            }
            Section {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 4), spacing: 6) {
                    ForEach(stats.scoreCounts.keys.sorted(by: >), id: \.self) { score in
                        Button {
                            scoreText = "\(score)"
                        } label: {
                            VStack(spacing: 2) {
                                Text("\(score)").font(.headline.monospacedDigit())
                                Text("×\(stats.scoreCounts[score] ?? 0)").font(.caption2.monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Score \(score), \(stats.scoreCounts[score] ?? 0) times")
                    }
                }
            } header: {
                Text(results.count > 1 ? "Scores of \(names.name(stats.playerID))" : "Scores thrown")
            } footer: {
                Text("Tap a score to see the combinations that gave it.")
            }
        }
    }
}

private struct CombinationRow: View {
    let item: CombinationCount

    var body: some View {
        HStack {
            Text(item.combination.label).font(.body.monospacedDigit())
            Spacer()
            VStack(alignment: .trailing, spacing: 0) {
                Text("×\(item.count)").font(.headline.monospacedDigit())
                Text(item.share.formatted(.percent.precision(.fractionLength(1))))
                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// The games in which a combination happened, most recent first.
struct OccurrencesView: View {
    let combination: Combination
    let occurrences: [CombinationOccurrence]

    @Environment(\.modelContext) private var context
    @State private var titles: [UUID: String] = [:]

    var body: some View {
        List {
            Section {
                ForEach(Array(groups.enumerated()), id: \.offset) { _, group in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(title(of: group.gameID)).lineLimit(1)
                            Text(group.date, format: .dateTime.weekday().day().month().year().hour().minute())
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if group.count > 1 {
                            Text("×\(group.count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            } header: {
                Text("\(combination.label) · score \(combination.score)")
            }
        }
        .navigationTitle("Where It Happened")
        .navigationBarTitleDisplayMode(.inline)
        .task {
            // Fetch only the games of the occurrences.
            let ids = Array(Set(occurrences.map(\.gameID)))
            let games = (try? context.fetch(FetchDescriptor<Game>(predicate: #Predicate { ids.contains($0.id) }))) ?? []
            titles = Dictionary(games.map { ($0.id, $0.summaryTitle) }, uniquingKeysWith: { first, _ in first })
        }
    }

    /// The occurrences grouped by game, most recent first.
    private var groups: [(gameID: UUID, date: Date, count: Int)] {
        var result: [(gameID: UUID, date: Date, count: Int)] = []
        for occurrence in occurrences {
            if let index = result.firstIndex(where: { $0.gameID == occurrence.gameID }) {
                result[index].count += 1
            } else {
                result.append((occurrence.gameID, occurrence.date, 1))
            }
        }
        return result
    }

    private func title(of id: UUID) -> String {
        titles[id] ?? " "
    }
}
