import DartsCore
import SwiftUI

/// A dartboard with one fill colour for each segment. A tap selects the segment under the finger.
struct DartboardView: View {
    /// The fill of each segment with data, by `Segment.statsIndex`. Other segments show the board colour.
    let fills: [Int: Color]
    var selected: Segment?
    /// Called with the tapped segment, or `nil` for a tap outside the board.
    var onSelect: (Segment?) -> Void

    /// The board radius (outer edge of the double ring) as a fraction of half the view size.
    /// The rest is the ring with the numbers.
    private static let boardFraction = 1 / 1.15

    var body: some View {
        GeometryReader { geometry in
            let centre = CGPoint(x: geometry.size.width / 2, y: geometry.size.height / 2)
            let radius = min(geometry.size.width, geometry.size.height) / 2 * Self.boardFraction
            Canvas { context, _ in
                for segment in Segment.allScoring {
                    let path = Self.path(for: segment, centre: centre, radius: radius)
                    context.fill(path, with: .color(Self.boardColour(segment)))
                    if let fill = fills[segment.statsIndex] { context.fill(path, with: .color(fill)) }
                    context.stroke(path, with: .color(Color(.separator)), lineWidth: 0.5)
                }
                if let selected {
                    context.stroke(Self.path(for: selected, centre: centre, radius: radius),
                                   with: .color(.primary), lineWidth: 3)
                }
                for number in 1...20 {
                    let angle = DartboardLayout.centreAngle(of: number)
                    context.draw(Text("\(number)").font(.caption.weight(.semibold)).foregroundStyle(.secondary),
                                 at: Self.point(radius: (1 + 1 / Self.boardFraction) / 2, angle: angle,
                                                centre: centre, size: radius))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { location in
                let dx = location.x - centre.x, dy = location.y - centre.y
                let distance = (dx * dx + dy * dy).squareRoot() / radius
                guard distance <= DartboardLayout.Radius.doubleOuter else {
                    onSelect(nil)
                    return
                }
                // Degrees clockwise from the top.
                let angle = atan2(dx, -dy) * 180 / .pi
                onSelect(DartboardLayout.segment(radius: distance, angle: angle))
            }
        }
        .aspectRatio(1, contentMode: .fit)
        // The numbers around the board must fit the ring.
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }

    /// The colour of a segment without data: the board's alternating sectors, lighter than the data colours.
    private static func boardColour(_ segment: Segment) -> Color {
        guard let number = segment.number, number != 25 else { return Color(.systemGray3) }
        return DartboardLayout.position(of: number) % 2 == 0 ? Color(.systemGray4) : Color(.systemGray5)
    }

    /// A point at `radius` (fraction of the board radius) and `angle` (degrees clockwise from the top).
    private static func point(radius: Double, angle: Double, centre: CGPoint, size: Double) -> CGPoint {
        let radians = (angle - 90) * .pi / 180
        return CGPoint(x: centre.x + radius * size * cos(radians), y: centre.y + radius * size * sin(radians))
    }

    /// The area of a segment. A single has two areas: inside and outside the triple ring.
    static func path(for segment: Segment, centre: CGPoint, radius: Double) -> Path {
        typealias R = DartboardLayout.Radius
        var path = Path()
        func sector(_ inner: Double, _ outer: Double, number: Int?) {
            let (from, to) = number.map {
                let mid = DartboardLayout.centreAngle(of: $0)
                return (mid - DartboardLayout.sectorAngle / 2, mid + DartboardLayout.sectorAngle / 2)
            } ?? (0, 360)
            let steps = max(2, Int((to - from) / 3))
            let angles = (0...steps).map { from + (to - from) * Double($0) / Double(steps) }
            path.move(to: point(radius: outer, angle: from, centre: centre, size: radius))
            for angle in angles.dropFirst() { path.addLine(to: point(radius: outer, angle: angle, centre: centre, size: radius)) }
            for angle in angles.reversed() { path.addLine(to: point(radius: inner, angle: angle, centre: centre, size: radius)) }
            path.closeSubpath()
        }
        switch segment {
        case .bull: sector(0, R.bull, number: nil)
        case .outerBull: sector(R.bull, R.outerBull, number: nil)
        case .single(let n):
            sector(R.outerBull, R.tripleInner, number: n)
            sector(R.tripleOuter, R.doubleInner, number: n)
        case .triple(let n): sector(R.tripleInner, R.tripleOuter, number: n)
        case .double(let n): sector(R.doubleInner, R.doubleOuter, number: n)
        case .miss, .bounceOut: break
        }
        return path
    }
}

/// The heatmap of one player (A4): the board in four modes, a tap shows the numbers of a segment.
/// The owner calculates `BoardData` off the main thread.
struct HeatmapView: View {
    let board: BoardData
    /// Accuracy with the usual scoring target, or `nil`.
    var assumed: AssumedAccuracy?
    /// The filter or period of the data, for example "Last 10 Sessions".
    var subtitle: String

    @State private var mode = HeatmapMode.hits
    @State private var selected: Segment?
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        List {
            Section {
                // A segmented control truncates the titles at accessibility sizes: a menu then.
                if dynamicTypeSize.isAccessibilitySize {
                    modePicker.pickerStyle(.menu)
                } else {
                    modePicker.pickerStyle(.segmented)
                }
                DartboardView(fills: fills, selected: selected) { selected = $0 }
                    .padding(.vertical, 4)
                    .accessibilityElement()
                    .accessibilityLabel("Dartboard, \(Self.title(mode))")
                    .accessibilityHint("The list below has the numbers of the segments")
                    .accessibilityIdentifier("dartboard")
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(selected == nil ? .secondary : .primary)
                    .accessibilityIdentifier("heatmapDetail")
            } header: {
                Text(subtitle)
            } footer: {
                Text(explanation)
            }
            if let assumed, mode == .hits || mode == .accuracy {
                assumedSection(assumed)
            }
            Section(mode == .accuracy ? "By Number" : "Most Hit") {
                if rows.isEmpty {
                    Text(mode == .accuracy ? "No darts with a known target yet." : "No darts in this mode yet.")
                        .foregroundStyle(.secondary)
                }
                ForEach(rows, id: \.segment) { row in
                    Button { selected = row.segment } label: {
                        LabeledContent(row.title, value: row.value)
                    }
                    .foregroundStyle(.primary)
                    .accessibilityAddTraits(selected == row.segment ? .isSelected : [])
                }
            }
        }
        .navigationTitle("Board")
        .navigationBarTitleDisplayMode(.inline)
        .sensoryFeedback(.selection, trigger: selected)
    }

    private var modePicker: some View {
        Picker("Show", selection: $mode) {
            ForEach(HeatmapMode.allCases, id: \.self) { Text(Self.title($0)).tag($0) }
        }
    }

    static func title(_ mode: HeatmapMode) -> String {
        switch mode {
        case .hits: "Hits"
        case .doubles: "Doubles"
        case .triples: "Triples"
        case .accuracy: "Accuracy"
        }
    }

    private var explanation: String {
        switch mode {
        case .hits:
            "All darts that hit the board. A stronger colour means more darts. "
                + "Misses: \(board.count(.miss).formatted()) · Bounce-outs: \(board.count(.bounceOut).formatted())."
        case .doubles: "Only doubles and the bull. The share is of all the doubles that you hit."
        case .triples: "Only triples. The share is of all the triples that you hit."
        case .accuracy:
            (values.isEmpty ? "Play Shanghai or Klockan to fill this view. " : "")
                + "Only darts with a known target: the number of the round in Shanghai and the target in Klockan. "
                + "A hit is any ring of the number. Grey: fewer than \(Gate.accuracy.minimum) darts at the number."
        }
    }

    /// The segments of a count mode.
    private var segments: [Segment] {
        switch mode {
        case .hits, .accuracy: Segment.allScoring
        case .doubles: Segment.allScoring.filter(\.isDouble)
        case .triples: Segment.allScoring.filter(\.isTriple)
        }
    }

    /// The value of each segment for the colour: the share, or the hit rate of the number above the gate.
    private var values: [Segment: Double] {
        var values: [Segment: Double] = [:]
        for segment in segments {
            if mode == .accuracy {
                if let number = segment.number, let accuracy = board.numberAccuracy[number],
                   Gate.accuracy.passes(accuracy.attempts), let rate = accuracy.rate {
                    values[segment] = rate
                }
            } else if let share = board.share(of: segment, mode: mode), share > 0 {
                values[segment] = share
            }
        }
        return values
    }

    private var fills: [Int: Color] {
        let values = values
        let top = max(values.values.max() ?? 1, .leastNonzeroMagnitude)
        // A square-root scale: the segments with few darts stay apart, not only the top one. 0 % still shows.
        return Dictionary(uniqueKeysWithValues: values.map {
            ($0.key.statsIndex, Color.orange.opacity(0.15 + 0.85 * ($0.value / top).squareRoot()))
        })
    }

    /// The text under the board for the selected segment.
    private var detail: String {
        guard let selected else { return "Tap a segment to see its numbers." }
        if mode == .accuracy {
            guard let number = selected.number else { return "" }
            return accuracyText(number) + ringText(selected)
        }
        let count = board.count(selected)
        let darts = "\(selected.label): \(count.formatted()) " + (count == 1 ? "dart" : "darts")
        guard let share = board.share(of: selected, mode: mode) else { return darts }
        let whole = mode == .hits ? "board hits" : (mode == .doubles ? "doubles" : "triples")
        return darts + " · " + share.formatted(.percent.precision(.fractionLength(1))) + " of your " + whole
    }

    private func numberTitle(_ number: Int) -> String { number == 25 ? "the bull" : "\(number)" }

    private func accuracyText(_ number: Int) -> String {
        guard let accuracy = board.numberAccuracy[number], let rate = accuracy.rate else {
            return "No aimed darts at \(numberTitle(number)) yet."
        }
        let hits = "\(accuracy.successes)/\(accuracy.attempts)"
        guard Gate.accuracy.passes(accuracy.attempts) else {
            return "At \(numberTitle(number)): \(hits) hit. Not enough data yet (\(Gate.accuracy.progress(accuracy.attempts)))."
        }
        return "At \(numberTitle(number)): " + rate.formatted(.percent.precision(.fractionLength(0))) + " hit (\(hits))."
    }

    /// The hit rate of a double or triple with a known ring (Klockan doubles or triples only), if there is one.
    private func ringText(_ segment: Segment) -> String {
        guard segment.isDouble || segment.isTriple, let target = Target(segment: segment),
              let ring = board.ringAccuracy[target], let rate = ring.rate else { return "" }
        return " \(segment.label): " + rate.formatted(.percent.precision(.fractionLength(0)))
            + " (\(ring.successes)/\(ring.attempts))."
    }

    private struct Row {
        var segment: Segment
        var title: String
        var value: String
    }

    /// The list under the board: the most hit segments, or the numbers by hit rate.
    private var rows: [Row] {
        if mode == .accuracy {
            let numbers = board.numberAccuracy.filter { $0.value.attempts > 0 }
            // Numbers above the gate first: a rate from a few darts is no ranking.
            func rank(_ accuracy: Proportion) -> (Int, Double) {
                (Gate.accuracy.passes(accuracy.attempts) ? 1 : 0, accuracy.rate ?? 0)
            }
            return numbers.sorted {
                (rank($0.value).0, rank($0.value).1, $0.key) > (rank($1.value).0, rank($1.value).1, $1.key)
            }.map { number, accuracy in
                let hits = "\(accuracy.successes)/\(accuracy.attempts)"
                let value = Gate.accuracy.passes(accuracy.attempts)
                    ? (accuracy.rate ?? 0).formatted(.percent.precision(.fractionLength(0))) + " (\(hits))"
                    : "\(hits) · not enough data"
                return Row(segment: number == 25 ? .outerBull : .single(number),
                           title: number == 25 ? "Bull" : "\(number)", value: value)
            }
        }
        return segments.filter { board.count($0) > 0 }
            .sorted { board.count($0) != board.count($1) ? board.count($0) > board.count($1) : $0.score > $1.score }
            .prefix(10)
            .map { segment in
                let share = board.share(of: segment, mode: mode)
                    .map { " · " + $0.formatted(.percent.precision(.fractionLength(1))) } ?? ""
                return Row(segment: segment, title: segment.label, value: board.count(segment).formatted() + share)
            }
    }

    private func assumedSection(_ assumed: AssumedAccuracy) -> some View {
        Section {
            if Gate.accuracy.passes(assumed.segment.attempts) {
                LabeledContent("Hit \(assumed.target.label)", value: rateText(assumed.segment))
                if let number = assumed.target.number {
                    LabeledContent("Hit any \(number == 25 ? "bull" : "\(number)")", value: rateText(assumed.number))
                }
            } else {
                Text("Not enough data yet (\(Gate.accuracy.progress(assumed.segment.attempts)) scoring darts).")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Usual Target \(assumed.target.label)")
        } footer: {
            Text("Assumes that you aim at \(assumed.target.label) in X01 when you have more than 170 left. "
                 + "You can change the usual target in Edit.")
        }
    }

    private func rateText(_ proportion: Proportion) -> String {
        (proportion.rate ?? 0).formatted(.percent.precision(.fractionLength(0)))
            + " (\(proportion.successes)/\(proportion.attempts))"
    }
}

#Preview {
    NavigationStack {
        HeatmapView(board: PreviewData.board, assumed: nil, subtitle: "All Time")
    }
}
