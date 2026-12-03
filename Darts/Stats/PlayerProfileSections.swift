import DartsCore
import SwiftUI

extension ProfilePeriod {
    var title: String {
        switch self {
        case .today: "Today"
        case .lastTenSessions: "10 Sessions"
        case .last30Days: "30 Days"
        case .allTime: "All Time"
        }
    }

    /// The longer title, for example in the header of the board.
    var longTitle: String {
        switch self {
        case .today: "Today"
        case .lastTenSessions: "Last 10 Sessions"
        case .last30Days: "Last 30 Days"
        case .allTime: "All Time"
        }
    }

    /// The previous period of the change of a key number, or `nil` for all time.
    var comparisonTitle: String? {
        switch self {
        case .today: "vs last session"
        case .lastTenSessions: "vs previous 10 sessions"
        case .last30Days: "vs previous 30 days"
        case .allTime: nil
        }
    }
}

/// Calculates the player profile off the main thread. A newer request replaces an older one,
/// and an older result never replaces a newer one.
@Observable
final class PersonalStatsModel {
    private(set) var report: PlayerProfileReport?
    private var key: Key?
    private var task: Task<Void, Never>?

    struct Key: Hashable {
        var playerID: UUID
        var period: ProfilePeriod
        var version: Int
        /// The toggle "Include old app stats".
        var includeLegacy: Bool
        /// The `Segment.code` of the usual scoring target of the player, or `nil`.
        var usualTarget: String?
        /// The start of the current day: "Today" and the other periods move at midnight.
        var day: Date
    }

    func update(analyses: [GameAnalysis], legacy: LegacyStats?, key: Key) {
        guard key != self.key else { return }
        self.key = key
        task?.cancel()
        task = Task {
            let result = await Task.detached(priority: .userInitiated) {
                PlayerProfileReport.calculate(analyses: analyses, playerID: key.playerID, period: key.period,
                                              now: .now, legacy: key.includeLegacy ? legacy : nil,
                                              usualTarget: key.usualTarget.flatMap(Segment.init(code:)))
            }.value
            guard !Task.isCancelled, self.key == key else { return }
            report = result
        }
    }

    /// The report if it belongs to the current player and period, else `nil` (the view shows placeholders).
    var currentReport: PlayerProfileReport? {
        guard let report, let key, report.playerID == key.playerID, report.period == key.period else { return nil }
        return report
    }
}

/// The personal sections at the top of the player statistics (A1–A7): the period, key numbers with
/// the change, insights, aiming advice, consistency, the board, records, and strengths and weaknesses.
struct PlayerProfileSections: View {
    let playerName: String
    let report: PlayerProfileReport?
    @Binding var period: ProfilePeriod

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var showConsistency = false

    var body: some View {
        Section {
            // A segmented control truncates the titles at accessibility sizes: a menu then.
            if dynamicTypeSize.isAccessibilitySize {
                periodPicker.pickerStyle(.menu)
            } else {
                periodPicker.pickerStyle(.segmented)
            }
        }
        if let report {
            if report.games == 0 && !report.x01.includesLegacy {
                Section {
                    ContentUnavailableView {
                        Label("No Games", systemImage: "chart.bar")
                    } description: {
                        Text("\(playerName) has no completed games in this period.")
                    } actions: {
                        if period != .allTime {
                            Button("Show All Time") { period = .allTime }.buttonStyle(.borderedProminent)
                        }
                    }
                }
            } else {
                keyNumbers(report)
                insights(report)
                advice(report)
                yourGame(report)
                strengths(report)
            }
        } else {
            Section {
                keyGrid(cards: Self.keyItems.map { ($0.title, "00.0", nil) } + [("X01 Darts", "000", nil)])
                    .redacted(reason: .placeholder)
                    .accessibilityLabel("Loading the profile")
            }
        }
    }

    private var periodPicker: some View {
        Picker("Period", selection: $period) {
            ForEach(ProfilePeriod.allCases, id: \.self) { Text($0.title).tag($0) }
        }
        .accessibilityIdentifier("profilePeriod")
    }

    // MARK: - Key numbers

    private static let keyItems: [StatItem] = {
        let all = StatsCatalog.items(for: .x01Combined)
        return ["avg", "checkout", "doublePct"].compactMap { id in all.first { $0.id == id } }
    }()

    private func keyNumbers(_ report: PlayerProfileReport) -> some View {
        let trends = [report.averageTrend, report.checkoutTrend, report.doubleTrend]
        var cards = zip(Self.keyItems, trends).map { item, trend in
            (item.title, item.text(for: report.x01), change(trend, format: item.format))
        }
        cards.append(("X01 Darts", (report.x01.darts - report.x01.legacyDarts).formatted(), nil))
        return Section {
            keyGrid(cards: cards)
            allTimeHigh(report)
        } header: {
            Text("X01 · \(period.longTitle)")
        } footer: {
            Text(keyFooter(report))
        }
    }

    /// The highest X01 visit (3 darts) of all time, for every period. Busted visits and old-app stats do not count.
    private func allTimeHigh(_ report: PlayerProfileReport) -> some View {
        let record = report.records.first { $0.kind == .highestVisit }
        return StatCard(title: "All-Time High · 3 Darts", value: record.map { Int($0.value).formatted() } ?? "–",
                        change: StatCard.Change(text: record.map { "Thrown " + $0.date.formatted(date: .abbreviated, time: .omitted) }
                                                    ?? "No X01 visit yet", isBetter: nil))
            .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 8, trailing: 0))
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden, edges: .top)
            .accessibilityIdentifier("allTimeHigh")
    }

    private func keyGrid(cards: [(String, String, StatCard.Change?)]) -> some View {
        StatCardGrid(cards: cards.map { StatCardGrid.Card(title: $0.0, value: $0.1, change: $0.2) })
        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
        .listRowBackground(Color.clear)
    }

    private func change(_ trend: Trend?, format: StatItem.Format) -> StatCard.Change? {
        guard let trend, let comparison = period.comparisonTitle else { return nil }
        let difference = trend.change
        let text = difference == 0 ? "No change" : (difference > 0 ? "▲ " : "▼ ") + StatItem.format(abs(difference), format)
        return StatCard.Change(text: text + " " + comparison, isBetter: difference == 0 ? nil : difference > 0)
    }

    /// The sample of the key numbers, and why a change does not show.
    private func keyFooter(_ report: PlayerProfileReport) -> String {
        let darts = report.x01.darts - report.x01.legacyDarts
        guard period != .allTime else { return darts == 0 ? "No X01 darts in this period." : "" }
        guard let previous = report.previousX01 else { return "There is no period before to compare with." }
        if report.averageTrend == nil {
            let gate = Gate.trendX01Darts
            return "A change shows when this period and the period before each have \(gate.minimum) X01 darts"
                + " (now \(gate.progress(darts)) and \(gate.progress(previous.darts)))."
        }
        var text = "The change compares \(darts.formatted()) X01 darts with \(previous.darts.formatted()) darts before."
        if report.checkoutTrend == nil {
            let gate = Gate.checkoutTrendAttempts
            text += " Checkout % needs \(gate.minimum) darts at a finish in each period"
                + " (now \(gate.progress(report.x01.x01.finishDarts)) and \(gate.progress(previous.x01.finishDarts)))."
        }
        return text
    }

    // MARK: - Insights and advice

    /// At most 3 weaknesses of the period (A3).
    private func insights(_ report: PlayerProfileReport) -> some View {
        let before = "the \(Insights.profileBeforeDays) days before"
        return Section {
            ForEach(report.insights) { insight in
                AdviceRow(item: AdviceText.item(insight, before: before))
            }
            if report.insights.isEmpty {
                // Below the smallest gate of the weaknesses (G-VIS) there is no claim, not even "no weaknesses".
                if Gate.visits.passes(report.consistency.visits) {
                    Text("No clear weaknesses in this period.").foregroundStyle(.secondary)
                } else {
                    Text("Not enough data yet (\(Gate.visits.progress(report.consistency.visits)) visits with more "
                         + "than 170 left)").foregroundStyle(.secondary)
                }
            }
        } header: {
            Text("Insights")
        } footer: {
            Text(report.insights.isEmpty
                 ? "An insight needs enough X01 darts and a clear difference. Play more X01 games."
                 : "The weakness that costs you the most darts first. Tap an insight for the numbers.")
        }
        .accessibilityIdentifier("profileInsights")
    }

    /// The aiming recommendations of the period (A2).
    private func advice(_ report: PlayerProfileReport) -> some View {
        let items = AdviceText.items(report.aiming)
        return Section {
            ForEach(items) { AdviceRow(item: $0) }
            if items.isEmpty {
                Text("No aiming advice yet.").foregroundStyle(.secondary)
            }
        } header: {
            Text("Aiming Advice")
        } footer: {
            if items.isEmpty {
                Text("Advice needs \(Gate.strengthWeakness.minimum) darts at one double at a finish (now "
                     + "\(report.zones.largestDoubleSample)), or \(AimingAdvice.driftGate.minimum) misses next to a "
                     + "known target in Shanghai or Klockan.")
            }
        }
    }

    // MARK: - Your game

    private func yourGame(_ report: PlayerProfileReport) -> some View {
        Section("Your Game") {
            Button { showConsistency = true } label: {
                row(icon: "waveform.path.ecg", title: "Consistency", detail: consistencyDetail(report.consistency),
                    value: report.consistency.label.map(Self.title) ?? "")
            }
            .foregroundStyle(.primary)
            .accessibilityIdentifier("profileConsistency")
            .sheet(isPresented: $showConsistency) { ConsistencySheet(consistency: report.consistency) }
            NavigationLink {
                HeatmapView(board: report.board, assumed: report.assumed, subtitle: period.longTitle,
                            drifts: AdviceText.drifts(report.aiming))
            } label: {
                row(icon: "target", title: "Your Board",
                    detail: report.board.boardHits == 0 ? "No darts on the board"
                        : "\(report.board.boardHits.formatted()) darts on the board, all modes", value: "")
            }
            .accessibilityIdentifier("profileBoard")
            row(icon: "scope", title: "Most Hit in X01", detail: scoringText(report.zones), value: "")
            NavigationLink {
                RecordsView(records: report.records)
            } label: {
                row(icon: "trophy", title: "Records",
                    detail: report.records.isEmpty ? "No records yet" : recordsDetail(report.records), value: "")
            }
            .accessibilityIdentifier("profileRecords")
            NavigationLink {
                StrategyView(playerID: report.playerID)
            } label: {
                row(icon: "signpost.right", title: "Strategy",
                    detail: "Best scoring target and your checkout routes, all time", value: "")
            }
            .accessibilityIdentifier("profileStrategy")
        }
    }

    /// A list row with an icon. An HStack, because a `Label` wraps under the icon at accessibility sizes.
    private func row(icon: String, title: String, detail: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(.tint).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if !value.isEmpty { Text(value).font(.headline) }
        }
        .accessibilityElement(children: .combine)
    }

    static func title(_ label: Consistency.Label) -> String {
        switch label {
        case .steady: "Steady"
        case .variable: "Variable"
        case .streaky: "Streaky"
        }
    }

    private func consistencyDetail(_ consistency: Consistency) -> String {
        guard let low = consistency.lowerQuartile, let high = consistency.upperQuartile else {
            return "Not enough data yet (\(Consistency.gate.progress(consistency.visits)) visits with more than 170 left)"
        }
        return "Most visits between \(low) and \(high) · \(consistency.visits.formatted()) visits"
    }

    private func recordsDetail(_ records: [RecordEvent]) -> String {
        let average = records.filter { $0.kind == .gameAverage }.max { $0.value < $1.value }
        let visit = records.first { $0.kind == .highestVisit }
        let parts = [average.map { "Best game " + RecordText.value($0) }, visit.map { "Highest visit " + RecordText.value($0) }]
            .compactMap { $0 }
        return parts.isEmpty ? "\(records.count) records" : parts.joined(separator: " · ")
    }

    // MARK: - Strengths and weaknesses

    private func strengths(_ report: PlayerProfileReport) -> some View {
        let zones = report.zones
        let lists: [(Zone, String)] = zones.doubles.map { ($0, "\($0.label) at a finish") }
            + zones.knownDoubles.map { ($0, "\($0.label) when it is the target") }
            + zones.checkoutRanges.map { ($0, "Checkout from \($0.label)") }
        return Section {
            ForEach(lists, id: \.1) { zone, title in
                zoneRow(zone, title: title)
            }
            if lists.isEmpty {
                Text("No clear strengths or weaknesses yet.").foregroundStyle(.secondary)
            }
        } header: {
            Text("Strengths and Weaknesses")
        } footer: {
            Text(strengthsFooter(zones, empty: lists.isEmpty))
        }
    }

    private func zoneRow(_ zone: Zone, title: String) -> some View {
        let strong = zone.kind == .strong
        return HStack(spacing: 12) {
            Image(systemName: strong ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                .foregroundStyle(strong ? .green : .orange).frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                Text((strong ? "Better" : "Worse") + " than the others: " + percent(zone.proportion)
                     + " (\(zone.proportion.successes)/\(zone.proportion.attempts)) vs " + percent(zone.others))
                    .font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func percent(_ proportion: Proportion) -> String {
        (proportion.rate ?? 0).formatted(.percent.precision(.fractionLength(0)))
    }

    /// For example "20 · 31 %, 5 · 9 %, 1 · 8 % of 312 scoring darts". Frequency only (`HC-SCORE`).
    private func scoringText(_ zones: HotColdZones) -> String {
        guard !zones.scoringNumbers.isEmpty else {
            return "Not enough data yet (\(Gate.scoringDarts.progress(zones.scoringDarts)) darts with more than 170 left)"
        }
        let parts = zones.scoringNumbers.map { share in
            (share.number == 25 ? "Bull" : "\(share.number)") + " · "
                + share.share.formatted(.percent.precision(.fractionLength(0)))
        }
        return parts.joined(separator: ", ") + " of \(zones.scoringDarts.formatted()) scoring darts"
    }

    private func strengthsFooter(_ zones: HotColdZones, empty: Bool) -> String {
        var parts: [String] = []
        if !(zones.doubles.isEmpty && zones.checkoutRanges.isEmpty) {
            parts.append("Doubles at a finish and checkouts count the darts when you follow the suggested route.")
        }
        if empty {
            parts.append("A strength or weakness needs \(Gate.strengthWeakness.minimum) attempts at one double or "
                         + "checkout range, and a clear difference to the others. Your most darts at one double: "
                         + "\(zones.largestDoubleSample).")
        }
        return parts.joined(separator: " ")
    }
}

/// The explanation of the consistency (A6).
struct ConsistencySheet: View {
    let consistency: Consistency
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let label = consistency.label, let low = consistency.lowerQuartile,
                       let high = consistency.upperQuartile {
                        Text(PlayerProfileSections.title(label)).font(.title2.bold())
                        Text("Most of your scoring visits are between \(low) and \(high) points.")
                        if let mean = consistency.mean, let deviation = consistency.standardDeviation {
                            LabeledContent("Average Visit", value: mean.formatted(.number.precision(.fractionLength(1))))
                            LabeledContent("Spread", value: deviation.formatted(.number.precision(.fractionLength(1)))
                                           + " (" + (deviation / mean).formatted(.percent.precision(.fractionLength(0)))
                                           + " of the average)")
                        }
                        LabeledContent("Visits", value: consistency.visits.formatted())
                    } else {
                        Text("Not enough data yet: \(consistency.visits) of \(Consistency.gate.minimum) visits "
                             + "with more than 170 left. Play more 501 or 301 games.")
                    }
                }
                Section("What It Means") {
                    Text("The app uses your complete 3-dart X01 visits when you have more than 170 left. "
                         + "Busts do not count.")
                    Text("The spread shows how far a usual visit is from your average visit.")
                    Text("Steady: the spread is less than 35 % of your average visit. Variable: 35 % to 50 %. "
                         + "Streaky: 50 % or more.")
                    Text("A steady player scores about the same each visit. A streaky player has big and small visits.")
                }
            }
            .navigationTitle("Consistency")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// The texts of the records, for the records list and the result screen.
enum RecordText {
    static func title(_ record: RecordEvent) -> String {
        let start = record.startScore.map { " (\($0))" } ?? ""
        switch record.kind {
        case .gameAverage: return "Best Game Average" + start
        case .sessionAverage: return "Best Session Average"
        case .highestVisit: return "Highest Visit"
        case .highestCheckout: return "Highest Checkout"
        case .bestLeg: return "Best Leg" + start
        case .session180s: return "Most 180s in a Session"
        case .session100s: return "Most 100+ in a Session"
        case .doubleStreak: return "Longest Double Streak"
        case .legStreak: return "Longest Leg Streak"
        default: return title(record.kind)
        }
    }

    /// The title of an achievement.
    static func title(_ kind: RecordKind) -> String {
        switch kind {
        case .first180: "First 180"
        case .first100Checkout: "First 100+ Checkout"
        case .firstWin: "First Win"
        case .firstAverage60: "First 60+ Game Average"
        case .firstAverage80: "First 80+ Game Average"
        case .firstAverage100: "First 100+ Game Average"
        case .first100Visit: "First 100+ Visit"
        case .first140Visit: "First 140+ Visit"
        case .firstBullCheckout: "First Bull Finish"
        case .first170Checkout: "First 170 Checkout"
        case .firstLeg15: "First 501 Leg in 15 Darts"
        case .nineDarter: "Nine-Darter"
        default: ""
        }
    }

    /// How to get an achievement, for the achievements that the player does not have yet.
    static func goal(_ kind: RecordKind) -> String {
        switch kind {
        case .firstWin: "Win an X01 game against another player."
        case .firstAverage60, .firstAverage80, .firstAverage100: "A 3-dart average in one game, with at least 9 darts."
        case .first100Visit, .first140Visit, .first180: "Points in one visit of 3 darts."
        case .firstBullCheckout: "Finish a leg with the bull."
        case .first100Checkout, .first170Checkout: "Points of a checkout visit."
        case .firstLeg15, .nineDarter: "Darts in a won 501 leg."
        default: ""
        }
    }

    static func value(_ record: RecordEvent) -> String { value(record.value, kind: record.kind) }

    static func value(_ value: Double, kind: RecordKind) -> String {
        let count = Int(value.rounded())
        switch kind {
        case .gameAverage, .sessionAverage: return value.formatted(.number.precision(.fractionLength(2)))
        case .bestLeg, .firstLeg15, .nineDarter: return "\(count) darts"
        case .firstAverage60, .firstAverage80, .firstAverage100:
            return value.formatted(.number.precision(.fractionLength(2)))
        case .firstWin: return ""
        case .doubleStreak: return "\(count) in a row"
        case .legStreak: return "\(count) legs in a row"
        case .highestVisit, .highestCheckout, .session180s, .session100s, .first180, .first100Checkout,
             .first100Visit, .first140Visit, .firstBullCheckout, .first170Checkout:
            return count.formatted()
        }
    }
}

/// The current records and the achievements of a player (A7).
struct RecordsView: View {
    let records: [RecordEvent]

    var body: some View {
        List {
            let best = records.filter { !$0.kind.isFirstTime }
            ForEach(Self.groups, id: \.title) { group in
                let rows = best.filter { group.kinds.contains($0.kind) }
                if !rows.isEmpty {
                    Section(group.title) {
                        ForEach(rows, id: \.self) { row($0) }
                    }
                }
            }

            if !records.isEmpty {
                let reached = Dictionary(records.filter(\.kind.isFirstTime).map { ($0.kind, $0) }) { a, _ in a }
                Section {
                    ForEach(RecordKind.achievements, id: \.self) { kind in
                        if let record = reached[kind] { row(record) } else { lockedRow(kind) }
                    }
                } header: {
                    Text("Achievements · \(reached.count) of \(RecordKind.achievements.count)")
                } footer: {
                    Text("Records and achievements come from completed X01 games.")
                }
            }
        }
        .overlay {
            if records.isEmpty {
                ContentUnavailableView("No Records Yet", systemImage: "trophy",
                                       description: Text("Play X01 games. Your best values show here."))
            }
        }
        .navigationTitle("Records")
        .navigationBarTitleDisplayMode(.inline)
    }

    /// The groups of the best values (P3). Each record kind that is not an achievement is in one group.
    static let groups: [(title: String, kinds: Set<RecordKind>)] = [
        ("Averages", [.gameAverage, .sessionAverage]),
        ("Scoring", [.highestVisit, .session180s, .session100s]),
        ("Finishing", [.highestCheckout, .bestLeg, .doubleStreak]),
        ("Winning", [.legStreak]),
    ]

    private func lockedRow(_ kind: RecordKind) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(RecordText.title(kind))
                Spacer(minLength: 8)
                Text("Not yet").font(.subheadline).foregroundStyle(.secondary)
            }
            Text(RecordText.goal(kind)).font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ record: RecordEvent) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(alignment: .firstTextBaseline) {
                Text(RecordText.title(record))
                Spacer(minLength: 8)
                Text(RecordText.value(record)).font(.headline).monospacedDigit()
            }
            Text(record.date.formatted(date: .abbreviated, time: .omitted)
                 + (record.previous.map { " · before: " + RecordText.value($0, kind: record.kind) } ?? ""))
                .font(.subheadline).foregroundStyle(.secondary)
        }
        .accessibilityElement(children: .combine)
    }
}

#Preview("Profile") {
    @Previewable @State var period = ProfilePeriod.lastTenSessions
    NavigationStack {
        List {
            PlayerProfileSections(playerName: "Anna", report: PreviewData.profile, period: $period)
        }
    }
}

#Preview("Records") {
    NavigationStack { RecordsView(records: PreviewData.profile.records) }
}

#Preview("Consistency") {
    ConsistencySheet(consistency: PreviewData.profile.consistency)
}
