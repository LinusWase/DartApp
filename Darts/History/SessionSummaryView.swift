import DartsCore
import SwiftData
import SwiftUI

/// Calculates the session summaries of a day off the main thread. An older result never replaces a newer one.
@Observable
final class SessionSummaryModel {
    private(set) var summaries: [SessionSummary]?
    private var key: Key?
    private var task: Task<Void, Never>?

    struct Key: Hashable {
        var day: Date
        var version: Int
    }

    func update(analyses: [GameAnalysis], key: Key) {
        guard key != self.key else { return }
        self.key = key
        task?.cancel()
        task = Task {
            let result = await Task.detached(priority: .userInitiated) {
                SessionSummary.calculate(day: key.day, analyses: analyses)
            }.value
            guard !Task.isCancelled, self.key == key else { return }
            summaries = result
        }
    }
}

/// The summary of the session of each player on one day (A9): the X01 numbers, the records and the insights.
struct SessionSummaryView: View {
    let day: Date
    @Environment(StatsStore.self) private var stats
    @Environment(\.modelContext) private var context
    @Query private var players: [Player]
    @State private var model = SessionSummaryModel()

    var body: some View {
        List {
            if let summaries = model.summaries {
                // Read the names one time, not for each section.
                let names = Dictionary(players.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
                ForEach(summaries, id: \.playerID) { summary in
                    PlayerSessionSection(summary: summary, name: names[summary.playerID] ?? "Unknown player")
                }
            }
        }
        .adviceSheetHost()
        .overlay {
            if model.summaries == nil {
                ProgressView("Loading the session")
            } else if model.summaries?.isEmpty == true {
                ContentUnavailableView("No Completed Games", systemImage: "calendar",
                                       description: Text("A session summary shows the completed games of the day."))
            }
        }
        .navigationTitle("Session " + day.formatted(.dateTime.day().month(.abbreviated).year()))
        .navigationBarTitleDisplayMode(.inline)
        .task { await stats.refreshIfNeeded(container: context.container) }
        .onChange(of: stats.version, initial: true) { update() }
        .onChange(of: stats.hasLoaded) { update() }
    }

    private func update() {
        guard stats.hasLoaded else { return }
        model.update(analyses: stats.analyses, key: .init(day: day, version: stats.version))
    }
}

/// The session of one player.
struct PlayerSessionSection: View {
    let summary: SessionSummary
    let name: String

    var body: some View {
        Section {
            let stats = summary.x01
            LabeledContent("Games", value: summary.games.formatted())
            if stats.x01.darts > 0 {
                LabeledContent("3-Dart Average", value: stats.threeDartAverage.map {
                    AdviceText.decimal($0) + " · \(stats.x01.darts.formatted()) darts"
                } ?? "–")
                LabeledContent("Checkout %", value: stats.checkoutPercentage.map {
                    AdviceText.decimal($0) + " % · \(stats.x01.checkoutLegs)/\(stats.x01.finishDarts) darts"
                } ?? "–")
                LabeledContent("Legs Won", value: "\(stats.x01.legsWon) of \(stats.x01.legsPlayed)")
                LabeledContent("100+ / 140+ / 180",
                               value: "\(stats.x01.visits100to139 + stats.x01.visits140to179 + stats.x01.visits180)"
                                   + " / \(stats.x01.visits140to179 + stats.x01.visits180) / \(stats.x01.visits180)")
            }
            ForEach(summary.records, id: \.self) { record in
                HStack(spacing: 12) {
                    Image(systemName: "trophy.fill").foregroundStyle(.yellow).frame(width: 28).accessibilityHidden(true)
                    Text(RecordText.title(record))
                    Spacer(minLength: 8)
                    Text(RecordText.value(record)).font(.headline).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
            ForEach(summary.insights) { insight in
                AdviceRow(item: AdviceText.item(insight, before: "the \(Insights.sessionBeforeDays) days before"))
            }
        } header: {
            Text(name)
        } footer: {
            if summary.x01.x01.darts > 0 && summary.insights.isEmpty {
                Text("No clear changes against the \(Insights.sessionBeforeDays) days before.")
            }
        }
    }
}

#Preview {
    NavigationStack {
        List {
            PlayerSessionSection(
                summary: SessionSummary.calculate(day: PreviewData.sampleAnalyses.last!.date,
                                                  analyses: PreviewData.sampleAnalyses).first!,
                name: "Anna")
        }
    }
}
