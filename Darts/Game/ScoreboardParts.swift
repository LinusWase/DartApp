import DartsCore
import SwiftUI

/// The last visit of a player on a scoreboard card: one chip for each dart, then "= 30" or "Bust".
/// The chips and the result have fixed widths, and empty placeholders keep the space before the first visit.
struct LastVisitChips: View {
    let visit: Visit?

    @ScaledMetric(relativeTo: .caption) private var resultWidth: CGFloat = 46

    private var hasDarts: Bool { (visit?.count ?? 0) > 0 }

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { slot in
                DartChip(segment: hasDarts ? visit?[slot] : nil)
            }
            Text(resultText)
                .font(.subheadline.weight(.bold)).monospacedDigit()
                .foregroundStyle(visit?.isBust == true ? Color.badText : Color.primary)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(width: resultWidth, alignment: .trailing)
        }
        .accessibilityHidden(true)
    }

    private var resultText: String {
        guard let visit, hasDarts else { return "" }
        return visit.isBust ? "Bust" : "= \(visit.points)"
    }
}

/// One dart of a last visit. Doubles and triples have the tint of the DOUBLE and TRIPLE keys.
struct DartChip: View {
    let segment: Segment?

    @ScaledMetric(relativeTo: .caption) private var width: CGFloat = 44
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 24

    var body: some View {
        Text(segment.map(Self.label) ?? "–")
            .font(.caption.weight(.semibold)).monospacedDigit()
            .lineLimit(1).minimumScaleFactor(0.7)
            .padding(.horizontal, 2)
            .foregroundStyle(foreground)
            .frame(width: width, height: height)
            .background(background, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }

    /// The full name of the segment: "9", "D16", "T20", "25", "Bull", "Miss", "Bounce".
    static func label(_ segment: Segment) -> String {
        switch segment {
        case .miss: "Miss"
        case .bounceOut: "Bounce"
        default: segment.label
        }
    }

    private var foreground: Color {
        switch segment {
        case nil: .secondary
        case .double: .doubleText
        case .triple: .tripleText
        default: .primary
        }
    }

    private var background: AnyShapeStyle {
        switch segment {
        case .double: AnyShapeStyle(Color.orange.opacity(0.16))
        case .triple: AnyShapeStyle(Color.purple.opacity(0.16))
        default: AnyShapeStyle(.fill.tertiary)
        }
    }
}

/// A label in the secondary colour and a value in the primary colour, for example "Legs 2".
struct LabeledStat: View {
    let label: String
    let value: String

    var body: some View {
        HStack(spacing: 4) {
            Text(label).foregroundStyle(.secondary)
            Text(value).fontWeight(.semibold)
        }
        .font(.subheadline).monospacedDigit()
        .lineLimit(1)
    }
}

/// A value of the game in progress and the all-time value of the player ("Avg" in X01, "MPR" in Cricket).
struct FormValue {
    let label: String
    /// The name for VoiceOver, for example "average" or "marks per round".
    let spokenName: String
    let value: Double?
    let fractionDigits: Int
    /// The darts of the player in the game in progress.
    let gameDarts: Int
    let baseline: FormBaseline?
    let threshold: Double
    let gameGate: Gate

    var trend: FormTrend? {
        FormComparison.trend(current: value, gameDarts: gameDarts, baseline: baseline, threshold: threshold,
                             gameGate: gameGate)
    }

    func format(_ number: Double) -> String { number.formatted(.number.precision(.fractionLength(fractionDigits))) }

    /// For example "This Game 32.3 (120 darts) · All-Time 30.1 (2,400 darts)", and the gates below the minimum.
    var detailText: String {
        var text = "This Game " + (value.map(format) ?? "–") + " (\(gameDarts) darts)"
        text += " · All-Time " + (baseline.map { format($0.value) + " (\($0.darts) darts)" } ?? "–")
        if trend == nil {
            text += "\nNot enough data yet (game \(gameGate.progress(gameDarts)), all-time "
                + FormComparison.allTimeGate.progress(baseline?.darts ?? 0) + ")"
        }
        return text
    }

    /// For VoiceOver, for example "average 32.3, above your all-time average of 30.1". Empty without a value.
    var spoken: String {
        guard let value else { return "" }
        let text = "\(spokenName) " + format(value)
        guard let baseline, let trend else { return text }
        let allTime = format(baseline.value)
        return switch trend {
        case .above: text + ", above your all-time \(spokenName) of \(allTime)"
        case .below: text + ", below your all-time \(spokenName) of \(allTime)"
        case .level: text + ", near your all-time \(spokenName) of \(allTime)"
        }
    }
}

/// Shows a `FormValue`. Above: green with ▲. Below: red with ▼. A tap shows both values and their darts.
/// The popover closes after 3 seconds and at the next dart, so that it does not take a tap from the pad for long.
struct FormStatItem: View {
    let form: FormValue
    var font: Font = .subheadline

    @State private var showsDetail = false

    var body: some View {
        Button { showsDetail = true } label: {
            HStack(spacing: 4) {
                Text(form.label).foregroundStyle(.secondary)
                Text((form.value.map(form.format) ?? "–") + arrow).fontWeight(.semibold).foregroundStyle(valueColor)
            }
            .font(font).monospacedDigit()
            .lineLimit(1)
            // A larger tap area without a change to the layout.
            .padding(.vertical, 12)
            .contentShape(Rectangle())
            .padding(.vertical, -12)
        }
        .buttonStyle(.plain)
        .disabled(form.value == nil)
        .popover(isPresented: $showsDetail) {
            Text(form.detailText)
                .font(.subheadline).monospacedDigit()
                .padding()
                .presentationCompactAdaptation(.popover)
        }
        .task(id: showsDetail) {
            guard showsDetail else { return }
            try? await Task.sleep(for: .seconds(3))
            showsDetail = false
        }
        .onChange(of: form.gameDarts) { showsDetail = false }
    }

    private var arrow: String {
        switch form.trend {
        case .above: " ▲"
        case .below: " ▼"
        default: ""
        }
    }

    private var valueColor: Color {
        switch form.trend {
        case .above: .goodText
        case .below: .badText
        default: .primary
        }
    }
}

/// Places the subviews in rows from the leading edge, and starts a new row when the width is used.
struct FlowRow: Layout {
    var spacing: CGFloat = 12
    var lineSpacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = rows(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + lineSpacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indexes {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y + (row.height - size.height) / 2), proposal: .unspecified)
                x += size.width + spacing
            }
            y += row.height + lineSpacing
        }
    }

    private struct Row {
        var indexes: [Int] = []
        var width: CGFloat = 0
        var height: CGFloat = 0
    }

    private func rows(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = []
        var row = Row()
        for index in subviews.indices {
            let size = subviews[index].sizeThatFits(.unspecified)
            let needed = row.indexes.isEmpty ? size.width : row.width + spacing + size.width
            if !row.indexes.isEmpty, needed > width {
                rows.append(row)
                row = Row()
            }
            row.width = row.indexes.isEmpty ? size.width : row.width + spacing + size.width
            row.height = max(row.height, size.height)
            row.indexes.append(index)
        }
        if !row.indexes.isEmpty { rows.append(row) }
        return rows
    }
}
