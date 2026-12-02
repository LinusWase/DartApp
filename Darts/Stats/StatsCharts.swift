import Charts
import DartsCore
import SwiftUI

/// The average over time: one line for each player. Drag across the chart to see the values.
struct TimelineChart: View {
    let points: [StatsEngine.TimelinePoint]
    let names: StatsPlayers
    let valueTitle: String
    var format: StatItem.Format = .decimal

    @State private var selectedDate: Date?

    var body: some View {
        Chart {
            ForEach(points, id: \.self) { point in
                LineMark(x: .value("Date", point.date), y: .value(valueTitle, point.value))
                    .foregroundStyle(by: .value("Player", names.name(point.playerID)))
                    // Straight lines: a smooth curve overshoots when several games have almost the same date.
                    .interpolationMethod(.linear)
                PointMark(x: .value("Date", point.date), y: .value(valueTitle, point.value))
                    .foregroundStyle(by: .value("Player", names.name(point.playerID)))
                    .symbolSize(points.count > 60 ? 0 : 24)
            }
            if let selected = selection {
                RuleMark(x: .value("Selected", selected.date))
                    .foregroundStyle(.secondary.opacity(0.5))
                    .annotation(position: .top, overflowResolution: .init(x: .fit(to: .chart), y: .disabled)) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(selected.date, format: .dateTime.day().month().year())
                                .font(.caption2).foregroundStyle(.secondary)
                            ForEach(selected.values, id: \.playerID) { point in
                                Text("\(names.name(point.playerID)): " + StatItem.format(point.value, format))
                                    .font(.caption.weight(.semibold)).monospacedDigit()
                            }
                        }
                        .padding(6)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
                    }
            }
        }
        .chartXSelection(value: $selectedDate)
        .chartLegend(position: .bottom)
        .frame(height: 220)
        .animation(.snappy, value: points)
        .accessibilityLabel("\(valueTitle) over time")
    }

    /// The date nearest to the selection, and the values of each player on that date.
    private var selection: (date: Date, values: [StatsEngine.TimelinePoint])? {
        guard let selectedDate,
              let nearest = points.min(by: { abs($0.date.timeIntervalSince(selectedDate)) < abs($1.date.timeIntervalSince(selectedDate)) })
        else { return nil }
        return (nearest.date, points.filter { $0.date == nearest.date })
    }
}

/// The segment distribution of one player: one bar for each number, stacked by single, double and triple.
/// Tap or drag across the bars to see the exact values.
struct SegmentDistributionChart: View {
    let players: [PlayerStats]
    let names: StatsPlayers

    @State private var playerID: UUID?
    @State private var selectedNumber: String?

    private static let numbers = (1...20).map(String.init) + ["Bull"]

    private struct Bar: Identifiable {
        var number: String
        var kind: String
        var count: Int
        var id: String { number + kind }
    }

    private var stats: PlayerStats? {
        players.first { $0.playerID == playerID } ?? players.first
    }

    var body: some View {
        if players.count > 1 {
            Picker("Player", selection: Binding { playerID ?? players.first?.playerID } set: { playerID = $0 }) {
                ForEach(players, id: \.playerID) { Text(names.name($0.playerID)).tag(Optional($0.playerID)) }
            }
        }
        if let stats {
            Chart {
                ForEach(bars(stats)) { bar in
                    BarMark(x: .value("Number", bar.number), y: .value("Hits", bar.count))
                        .foregroundStyle(by: .value("Type", bar.kind))
                        .opacity(selectedNumber == nil || selectedNumber == bar.number ? 1 : 0.4)
                }
            }
            .chartForegroundStyleScale(domain: Self.colors.map(\.key).filter { stats.legacySegmentCounts.contains { $0 > 0 } || !$0.contains("old") },
                                       range: Self.colors.filter { stats.legacySegmentCounts.contains { $0 > 0 } || !$0.key.contains("old") }.map(\.value))
            .chartXScale(domain: Self.numbers)
            .chartXAxis {
                AxisMarks { value in
                    AxisGridLine()
                    AxisValueLabel(collisionResolution: .disabled) {
                        if let label = value.as(String.self), ["1", "5", "10", "15", "20"].contains(label) {
                            Text(label)
                        }
                    }
                }
            }
            .chartXSelection(value: $selectedNumber)
            .chartLegend(position: .bottom)
            .frame(height: 200)
            Text(summary(stats))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
        }
    }

    /// One bar part for each type, and a lighter part for the old-app counts (stacked on top).
    private func bars(_ stats: PlayerStats) -> [Bar] {
        var bars: [Bar] = []
        func add(_ number: String, _ kind: String, _ segment: Segment) {
            let old = stats.legacySegmentCounts[segment.statsIndex]
            bars.append(Bar(number: number, kind: kind, count: stats.count(of: segment) - old))
            if old > 0 { bars.append(Bar(number: number, kind: kind + " (old)", count: old)) }
        }
        for n in 1...20 {
            add("\(n)", "Single", .single(n))
            add("\(n)", "Double", .double(n))
            add("\(n)", "Triple", .triple(n))
        }
        add("Bull", "Single", .outerBull)
        add("Bull", "Double", .bull)
        return bars
    }

    private static let colors: KeyValuePairs<String, Color> = [
        "Single": .accentColor, "Double": .orange, "Triple": .purple,
        "Single (old)": .accentColor.opacity(0.4), "Double (old)": .orange.opacity(0.4),
        "Triple (old)": .purple.opacity(0.4),
    ]

    /// One count, as "old + new = total" when the old app has a part.
    private func part(_ stats: PlayerStats, _ segment: Segment) -> String {
        let total = stats.count(of: segment)
        let old = stats.legacySegmentCounts[segment.statsIndex]
        guard old > 0 else { return total.formatted() }
        return "\(old.formatted()) + \((total - old).formatted()) = \(total.formatted())"
    }

    /// For example "19: 1,204 · D19: 87 · T19: 342 · total 1,633", or the misses and bounce-outs.
    /// With old-app stats each part is "old + new = total".
    private func summary(_ stats: PlayerStats) -> String {
        if let selected = selectedNumber, stats.includesLegacy {
            let segments: [(String, Segment)] = selected == "Bull" ? [("25", .outerBull), ("Bull", .bull)]
                : Int(selected).map { n in [("\(n)", .single(n)), ("D\(n)", .double(n)), ("T\(n)", .triple(n))] } ?? []
            let number = selected == "Bull" ? 25 : Int(selected) ?? 0
            return "Old + new: " + segments.map { "\($0.0): \(part(stats, $0.1))" }.joined(separator: " · ")
                + " · total \(stats.total(ofNumber: number).formatted())"
        }
        guard let selected = selectedNumber else {
            return "Miss: \(stats.count(of: .miss).formatted()) · Bounce-out: \(stats.count(of: .bounceOut).formatted())"
                + " · Tap a bar for details."
        }
        if selected == "Bull" {
            return "25: \(stats.count(of: .outerBull).formatted()) · Bull: \(stats.count(of: .bull).formatted())"
                + " · total \(stats.total(ofNumber: 25).formatted())"
        }
        guard let n = Int(selected) else { return "" }
        return "\(n): \(stats.count(of: .single(n)).formatted()) · D\(n): \(stats.count(of: .double(n)).formatted())"
            + " · T\(n): \(stats.count(of: .triple(n)).formatted()) · total \(stats.total(ofNumber: n).formatted())"
    }
}
