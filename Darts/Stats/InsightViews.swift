import DartsCore
import SwiftUI

/// One insight or recommendation as text: the advice, the reason, the numbers, the sample and the confidence.
/// The same row and detail sheet show insights (A3, A9) and aiming advice (A2).
struct AdviceItem: Identifiable, Hashable {
    var id: String
    var icon: String
    /// Green for a good result, orange for a weakness, the tint for advice.
    var tone: Tone
    var title: String
    var advice: String
    var reason: String
    var numbers: [Number]
    /// For example "50 darts at D16 (minimum 50)".
    var sample: String
    /// The sample and the confidence in one short line for the list row, for example "62 darts · Medium confidence".
    var badge: String
    var confidence: Confidence?
    /// "Assuming you aim at T20" for assumed targets.
    var note: String?

    enum Tone { case good, weak, neutral }

    struct Number: Hashable {
        var label: String
        var value: String
    }

    var color: Color {
        switch tone {
        case .good: .green
        case .weak: .orange
        case .neutral: .accentColor
        }
    }

    static func confidenceText(_ confidence: Confidence?) -> String {
        switch confidence {
        case .high: "High"
        case .medium: "Medium"
        case .low: "Low"
        case nil: "A fact from your games"
        }
    }
}

// MARK: - Texts

enum AdviceText {
    static func percent(_ value: Double) -> String { value.formatted(.percent.precision(.fractionLength(0))) }
    static func decimal(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }
    static func ratio(_ proportion: Proportion) -> String {
        guard let rate = proportion.rate else { return "–" }
        return "\(proportion.successes)/\(proportion.attempts) · " + percent(rate)
    }
    static func sample(_ count: Int, _ unit: String, gate: Gate) -> String {
        "\(count.formatted()) \(unit) (minimum \(gate.minimum))"
    }

    /// The short line of a row: the sample and the confidence.
    static func badge(_ count: Int, _ unit: String, _ confidence: Confidence?) -> String {
        "\(count.formatted()) \(unit)" + (confidence.map { " · " + AdviceItem.confidenceText($0) + " confidence" } ?? "")
    }

    /// The label of the claims from darts at a finish (S level, `STATS_DEFINITIONS.md` §1.4).
    static let suggestedNote = "From your darts at a finish, when you follow the suggested route."

    /// An insight as text.
    /// - Parameter before: the earlier period of a comparison, for example "the 90 days before".
    static func item(_ insight: Insight, before: String) -> AdviceItem {
        let v = insight.value, r = insight.reference
        let cost = insight.impact > 0 ? [AdviceItem.Number(label: "Cost", value: "About \(decimal(insight.impact)) darts per 10 legs")] : []
        func item(_ icon: String, _ title: String, advice: String, reason: String, numbers: [AdviceItem.Number],
                  unit: String, note: String? = nil) -> AdviceItem {
            AdviceItem(id: insight.id, icon: icon, tone: insight.kind.isNegative ? .weak : .good, title: title,
                       advice: advice, reason: reason, numbers: numbers + cost,
                       sample: sample(insight.sample, unit, gate: insight.gate),
                       badge: badge(insight.sample, unit, insight.confidence), confidence: insight.confidence,
                       note: note)
        }
        let n = AdviceItem.Number.init
        switch insight.kind {
        case .weakDouble:
            let double = insight.subject ?? "This double"
            return item("arrow.down.circle.fill", "Weak Double: \(double)",
                        advice: "Practise \(double). When you can choose, set up another double.",
                        reason: "You hit \(double) less often than your other doubles at a finish.",
                        numbers: [n(double, percent(v)),
                                  n("Other doubles", percent(r) + " from \(insight.referenceSample) darts")],
                        unit: "darts at \(double)", note: suggestedNote)
        case .checkoutDrop:
            return item("arrow.down.right.circle.fill", "Fewer Checkout Chances Taken",
                        advice: "Practise your finishes. Follow the suggested route.",
                        reason: "You finish fewer of your checkout chances than in \(before).",
                        numbers: [n("Now", percent(v)),
                                  n("Before", percent(r) + " from \(insight.referenceSample) chances")],
                        unit: "checkout chances")
        case .slowStart:
            return item("tortoise.fill", "Slow Start",
                        advice: "Warm up before you play. Take your time with the first visits of a leg.",
                        reason: "Your first 9 darts of a leg score less than your later visits with more than 170 left.",
                        numbers: [n("First 9 darts", decimal(v) + " average"),
                                  n("Later visits", decimal(r) + " average")],
                        unit: "visits")
        case .weakFinish41to60:
            return item("arrow.down.circle.fill", "Weak Finish From 41–60",
                        advice: "Practise finishes from 41 to 60: one single to leave a good double.",
                        reason: "You finish less often from 41–60 than from 40 or less.",
                        numbers: [n("From 41–60", percent(v)),
                                  n("From 2–40", percent(r) + " from \(insight.referenceSample) chances")],
                        unit: "chances from 41–60")
        case .firstDart:
            return item("1.circle.fill", "Weak First Dart",
                        advice: "Set your stance and your aim before the first dart of each visit.",
                        reason: "Your first dart scores less than darts 2 and 3 when you score.",
                        numbers: [n("Dart 1", decimal(v) + " points"), n("Darts 2 and 3", decimal(r) + " points")],
                        unit: "visits")
        case .inconsistent:
            return item("waveform.path.ecg", "Streaky Scoring",
                        advice: "Keep the same rhythm and routine for each dart.",
                        reason: "Your visits change a lot: the spread is \(percent(v)) of your average visit.",
                        numbers: [n("Spread", percent(v) + " of the average"), n("Streaky from", percent(r))],
                        unit: "visits")
        case .finishDrop:
            return item("arrow.down.right.circle.fill", "Fewer Finishes in 3 Visits",
                        advice: "When you are on a finish, follow the suggested route.",
                        reason: "You finish fewer legs within 3 visits after you reach a finish than in \(before).",
                        numbers: [n("Now", percent(v)),
                                  n("Before", percent(r) + " from \(insight.referenceSample) finish stages")],
                        unit: "finish stages")
        case .bestAverage:
            return item("star.circle.fill", "Best Average in 30 Days",
                        advice: "A good session. Keep this routine.",
                        reason: "Your 3-dart average is higher than in each other session of the last 30 days.",
                        numbers: [n("This session", decimal(v)), n("Best before", decimal(r)),
                                  n("Sessions compared", "\(insight.referenceSample)")],
                        unit: "darts")
        case .bestCheckout:
            return item("star.circle.fill", "Best Checkout % in 30 Days",
                        advice: "A good session at the doubles. Keep this routine.",
                        reason: "Your checkout % is higher than in each other session of the last 30 days.",
                        numbers: [n("This session", percent(v)), n("Best before", percent(r)),
                                  n("Sessions compared", "\(insight.referenceSample)")],
                        unit: "darts at a finish")
        case .bestCheckoutEfficiency:
            return item("star.circle.fill", "Most Checkout Chances Taken in 30 Days",
                        advice: "A good session on your finishes. Keep this routine.",
                        reason: "You finished more of your checkout chances than in each other session of the last 30 days.",
                        numbers: [n("This session", percent(v)), n("Best before", percent(r)),
                                  n("Sessions compared", "\(insight.referenceSample)")],
                        unit: "checkout chances")
        case .doublesUp, .doublesDown:
            let up = insight.kind == .doublesUp
            return item(up ? "arrow.up.circle.fill" : "arrow.down.circle.fill",
                        up ? "Doubles Better Than Usual" : "Doubles Worse Than Usual",
                        advice: up ? "Your doubles work. Keep the same routine." : "Practise your doubles before the next game.",
                        reason: "You hit \(up ? "more" : "fewer") doubles at a finish than in \(before).",
                        numbers: [n("This session", percent(v)),
                                  n("Before", percent(r) + " from \(insight.referenceSample) darts")],
                        unit: "darts at a double", note: suggestedNote)
        case .scoringUp, .scoringDown:
            let up = insight.kind == .scoringUp
            return item(up ? "arrow.up.circle.fill" : "arrow.down.circle.fill",
                        up ? "Scoring Better Than Usual" : "Scoring Worse Than Usual",
                        advice: up ? "Your scoring works. Keep the same routine." : "Take more time for each visit.",
                        reason: "Your visits with more than 170 left score \(up ? "more" : "less") than in \(before).",
                        numbers: [n("This session", decimal(v) + " a visit"),
                                  n("Before", decimal(r) + " a visit from \(insight.referenceSample) visits")],
                        unit: "visits")
        }
    }

    /// The drift recommendations: the side of a number that the misses hit most (A2). The Board shows them too.
    static func drifts(_ aiming: AimingAdvice) -> [AdviceItem] {
        var result: [AdviceItem] = []
        let n = AdviceItem.Number.init
        for drift in aiming.drifts {
            let side = drift.isRight ? "right" : "left"
            let away = drift.isRight ? "left" : "right"
            let assumed = drift.level == .assumed
            func share(_ count: Int) -> String {
                "\(count) · " + percent(Double(count) / Double(max(1, drift.right.attempts)))
            }
            result.append(AdviceItem(
                id: "drift.\(drift.number).\(drift.level.rawValue)", icon: "arrow.left.and.right.circle",
                tone: .neutral, title: "Your Misses at \(drift.number)",
                advice: "When you miss \(drift.number), you mostly hit \(drift.mostHit), the number to the \(side) "
                    + "of \(drift.number) as you face the board. Try to aim a little more to the \(away).",
                reason: "\(percent(drift.share)) of your darts that hit a number next to \(drift.number) on the board "
                    + "hit \(drift.mostHit).",
                numbers: [n("\(drift.rightNumber) (right)", share(drift.right.successes)),
                          n("\(drift.leftNumber) (left)", share(drift.leftHits))],
                sample: sample(drift.right.attempts, "darts next to \(drift.number)", gate: AimingAdvice.driftGate),
                badge: badge(drift.right.attempts, "darts next to \(drift.number)", drift.right.confidence),
                confidence: drift.right.confidence,
                note: assumed ? "Assuming you aim at \(drift.assumedTarget?.label ?? "T\(drift.number)") "
                    + "when you have more than 170 left." : "From the darts with a known target (Shanghai, Klockan)."))
        }
        return result
    }

    /// The aiming recommendations as text, in the order best double, drifts, numbers, rings.
    static func items(_ aiming: AimingAdvice) -> [AdviceItem] {
        var result: [AdviceItem] = []
        let n = AdviceItem.Number.init
        if let zone = aiming.bestDouble {
            let finish = aiming.bestDoubleLevel != .known
            result.append(AdviceItem(
                id: "bestDouble", icon: "scope", tone: .good, title: "Best Double: \(zone.label)",
                advice: "When you can choose your route, set up \(zone.label).",
                reason: "You hit \(zone.label) more often than your other doubles"
                    + (finish ? " at a finish." : " when it is the target."),
                numbers: [n(zone.label, ratio(zone.proportion)), n("Other doubles", ratio(zone.others))],
                sample: sample(zone.proportion.attempts, "darts at \(zone.label)", gate: .strengthWeakness),
                badge: badge(zone.proportion.attempts, "darts at \(zone.label)", zone.proportion.confidence),
                confidence: zone.proportion.confidence, note: finish ? suggestedNote : nil))
        }
        result += drifts(aiming)
        for (id, comparison) in [("numbers", aiming.numbers), ("rings", aiming.rings)] {
            guard let comparison else { continue }
            result.append(AdviceItem(
                id: id, icon: "chart.bar.xaxis", tone: .neutral,
                title: "\(comparison.better) Better Than \(comparison.worse)",
                advice: "You hit \(comparison.better) more often than \(comparison.worse) when you aim at them. "
                    + "Think about \(comparison.better) when you can choose.",
                reason: "From the darts with a known target (Shanghai, Klockan).",
                numbers: [n(comparison.better, ratio(comparison.betterAccuracy)),
                          n(comparison.worse, ratio(comparison.worseAccuracy))],
                sample: sample(min(comparison.betterAccuracy.attempts, comparison.worseAccuracy.attempts),
                               "darts at each target", gate: .accuracy),
                badge: badge(comparison.betterAccuracy.attempts + comparison.worseAccuracy.attempts, "darts",
                             comparison.worseAccuracy.attempts < comparison.betterAccuracy.attempts
                                 ? comparison.worseAccuracy.confidence : comparison.betterAccuracy.confidence),
                confidence: comparison.worseAccuracy.attempts < comparison.betterAccuracy.attempts
                    ? comparison.worseAccuracy.confidence : comparison.betterAccuracy.confidence))
        }
        return result
    }
}

// MARK: - Views

extension EnvironmentValues {
    /// Opens the detail of an insight or a recommendation. `adviceSheetHost()` sets it.
    @Entry var showAdvice: EnvironmentAction<AdviceItem>?
}

extension View {
    /// Hosts the detail sheet of the advice rows inside this view. One sheet for the screen, so that a row that a
    /// lazy list removes or makes again does not close the sheet.
    func adviceSheetHost() -> some View { modifier(AdviceSheetHost()) }
}

private struct AdviceSheetHost: ViewModifier {
    @State private var selected: AdviceItem?

    func body(content: Content) -> some View {
        content
            .environment(\.showAdvice, EnvironmentAction { selected = $0 })
            .sheet(item: $selected) { AdviceDetailSheet(item: $0) }
    }
}

/// A list row of an insight or a recommendation. A tap opens the detail (`adviceSheetHost()`).
struct AdviceRow: View {
    let item: AdviceItem
    @Environment(\.showAdvice) private var showAdvice

    var body: some View {
        Button { showAdvice?(item) } label: {
            HStack(spacing: 12) {
                Image(systemName: item.icon).foregroundStyle(item.color).frame(width: 28).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                    Text(item.advice).font(.subheadline).foregroundStyle(.secondary)
                    Text(item.badge).font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            .accessibilityElement(children: .combine)
        }
        .foregroundStyle(.primary)
        .accessibilityIdentifier("advice.\(item.id)")
    }
}

/// The detail of an insight or a recommendation: advice, reason, numbers, sample and confidence.
struct AdviceDetailSheet: View {
    let item: AdviceItem
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 12) {
                        Image(systemName: item.icon).font(.title2).foregroundStyle(item.color).accessibilityHidden(true)
                        Text(item.title).font(.title3.bold())
                    }
                    Text(item.advice)
                } header: {
                    Text("Advice")
                }
                Section("Why") {
                    Text(item.reason)
                    if let note = item.note { Text(note).foregroundStyle(.secondary) }
                }
                Section {
                    ForEach(item.numbers, id: \.self) { number in
                        LabeledContent(number.label, value: number.value)
                    }
                    LabeledContent("Sample", value: item.sample)
                    LabeledContent("Confidence", value: AdviceItem.confidenceText(item.confidence))
                } header: {
                    Text("Numbers")
                } footer: {
                    Text("The app shows a claim only when the sample is large enough and the difference is clear "
                         + "(95 % intervals). It updates after each game and goes away when it is no longer true.")
                }
            }
            .navigationTitle("Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }
}

/// The advanced X01 statistics of one player (A8).
struct AdvancedStatsView: View {
    let stats: AdvancedStats
    let subtitle: String

    var body: some View {
        List {
            Section {
                rate("100+ Visits", stats.visits100, stats.rate100)
                rate("140+ Visits", stats.visits140, stats.rate140)
                rate("180s", stats.visits180, stats.rate180)
                gated("First Dart on Target", stats.firstDartAccuracy, gate: .accuracy, unit: "visits")
            } header: {
                Text("Scoring")
            } footer: {
                Text("The visit rates use your X01 visits, also busts. First dart on target uses Shanghai and Klockan, "
                     + "where the target is known.")
            }
            Section {
                pressure
            } header: {
                Text("When an Opponent Is on a Finish")
            } footer: {
                Text(pressureText)
            }
            Section {
                gated("Checkout Chances Taken", stats.checkoutEfficiency, gate: AdvancedStats.checkoutEfficiencyGate,
                      unit: "chances")
                gated("Finish Within 3 Visits", stats.finishConversion, gate: AdvancedStats.finishConversionGate,
                      unit: "finishes")
            } header: {
                Text("Finishing")
            } footer: {
                Text("A checkout chance is a visit that starts on a finish. Finish within 3 visits counts the legs "
                     + "that you finished within 3 of your visits after you reached a finish.")
            }
            Section {
                gated("Bounce Back", stats.bounceBack, gate: AdvancedStats.bounceBackGate, unit: "bad visits")
                ForEach(stats.legConsistency, id: \.startScore) { leg in
                    let gate = AdvancedStats.legConsistencyGate
                    LabeledContent("Darts per Leg (\(leg.startScore))") {
                        if gate.passes(leg.darts.count) {
                            Text("\(AdviceText.decimal(leg.darts.mean)) ± \(AdviceText.decimal(leg.darts.standardDeviation))")
                        } else {
                            Text("Not enough data yet (\(gate.progress(leg.darts.count)))")
                        }
                    }
                }
            } header: {
                Text("Consistency")
            } footer: {
                Text("Bounce back: after a visit in your lowest 20 %, the next visit is at or above your usual visit. "
                     + "Darts per leg: the average of your won legs ± the spread.")
            }
        }
        .navigationTitle("Advanced X01")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .top) {
            if !subtitle.isEmpty {
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity).padding(.vertical, 4).background(.bar)
            }
        }
    }

    /// A count and its rate in percent (`AdvancedStats.rate100` …), or "–" without visits.
    private func rate(_ title: String, _ count: Int, _ rate: Double?) -> some View {
        LabeledContent(title, value: rate.map {
            "\(count.formatted()) of \(stats.completeVisits.formatted()) · " + AdviceText.percent($0 / 100)
        } ?? "–")
    }

    private func gated(_ title: String, _ proportion: Proportion, gate: Gate, unit: String) -> some View {
        LabeledContent(title) {
            if gate.passes(proportion.attempts) {
                Text(AdviceText.ratio(proportion))
            } else {
                Text("Not enough data yet (\(gate.progress(proportion.attempts)) \(unit))")
            }
        }
    }

    @ViewBuilder private var pressure: some View {
        if let under = stats.underPressure, let calm = stats.withoutPressure, Gate.visits.passes(under.count),
           Gate.visits.passes(calm.count) {
            LabeledContent("Opponent on a Finish",
                           value: AdviceText.decimal(under.mean) + " a visit · \(under.count.formatted()) visits")
            LabeledContent("Other Visits", value: AdviceText.decimal(calm.mean) + " a visit · \(calm.count.formatted()) visits")
        } else if stats.underPressure == nil {
            // Only visits while an opponent is on a finish count: solo games never fill this row.
            LabeledContent("Opponent on a Finish", value: "Needs games with opponents")
        } else {
            // The smaller group decides: both groups need the gate.
            let smaller = min(stats.underPressure?.count ?? 0, stats.withoutPressure?.count ?? 0)
            LabeledContent("Opponent on a Finish", value: "Not enough data yet (\(Gate.visits.progress(smaller)) visits)")
        }
    }

    private var pressureText: String {
        switch stats.pressureDifference {
        case .higher: "You score clearly more when an opponent can finish the leg."
        case .lower: "You score clearly less when an opponent can finish the leg."
        case .unclear: "The difference is not clear: it can be chance (95 % intervals)."
        case nil: "Your X01 visits with more than 170 left, while an opponent can finish the leg, against the other visits."
        }
    }
}

#Preview("Advice Detail") {
    AdviceDetailSheet(item: AdviceText.item(PreviewData.insight, before: "the 90 days before"))
}
