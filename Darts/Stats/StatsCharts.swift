import Charts
import DartsCore
import SwiftUI

/// The average over time: one line for each player. Tap the chart to see the values.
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
                    .accessibilityLabel("\(names.name(point.playerID)), \(point.date.formatted(date: .abbreviated, time: .omitted))")
                    .accessibilityValue(StatItem.format(point.value, format))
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
        // A tap selects. (`chartXSelection` needs a long press inside a scroll view.)
        .chartTapSelection { (date: Date?) in selectedDate = date }
        .chartLegend(position: .bottom)
        .chartXAxisLabel("Date")
        .chartYAxisLabel(valueTitle)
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
/// Tap a bar to see the exact values.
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
                        .accessibilityLabel("\(bar.kind) \(bar.number)")
                        .accessibilityValue("\(bar.count) hits")
                        .opacity(selectedNumber == nil || selectedNumber == bar.number ? 1 : 0.4)
                }
            }
            .chartForegroundStyleScale(["Single": Color.accentColor, "Double": Color.orange, "Triple": Color.purple])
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
            // A tap selects a bar. A tap on the selected bar clears the selection.
            .chartTapSelection { (number: String?) in selectedNumber = number == selectedNumber ? nil : number }
            .chartLegend(position: .bottom)
            .chartXAxisLabel("Number")
            .chartYAxisLabel("Hits")
            .frame(height: 200)
            Text(summary(stats))
                .font(.footnote.monospacedDigit())
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
        }
    }

    /// One bar part for each type: single, double, triple (for the bull: outer bull and bull).
    private func bars(_ stats: PlayerStats) -> [Bar] {
        var bars: [Bar] = []
        for n in 1...20 {
            bars.append(Bar(number: "\(n)", kind: "Single", count: stats.count(of: .single(n))))
            bars.append(Bar(number: "\(n)", kind: "Double", count: stats.count(of: .double(n))))
            bars.append(Bar(number: "\(n)", kind: "Triple", count: stats.count(of: .triple(n))))
        }
        bars.append(Bar(number: "Bull", kind: "Single", count: stats.count(of: .outerBull)))
        bars.append(Bar(number: "Bull", kind: "Double", count: stats.count(of: .bull)))
        return bars
    }

    private func percent(_ value: Double?) -> String {
        value.map { StatItem.format($0, .percent) } ?? "–"
    }

    /// For example "19: 1,204 · D19: 87 · T19: 342 · total 1,633", or the misses, bounce-outs,
    /// double % and triple % when no bar is selected.
    private func summary(_ stats: PlayerStats) -> String {
        guard let selected = selectedNumber else {
            return "Double: \(percent(stats.doublePercentage)) · Triple: \(percent(stats.triplePercentage))"
                + " · Miss: \(stats.count(of: .miss).formatted()) · Bounce-out: \(stats.count(of: .bounceOut).formatted())"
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

private extension View {
    /// Calls `select` with the x value under a tap in the plot area (`nil` outside the plot area).
    /// A tap does not block the scroll of the list, unlike the long press of `chartXSelection`.
    func chartTapSelection<Value: Plottable>(_ select: @escaping (Value?) -> Void) -> some View {
        chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle().fill(.clear).contentShape(Rectangle())
                    .onTapGesture { location in
                        guard let anchor = proxy.plotFrame else { return }
                        let x = location.x - geometry[anchor].origin.x
                        select(proxy.value(atX: x, as: Value.self))
                    }
            }
        }
    }
}
