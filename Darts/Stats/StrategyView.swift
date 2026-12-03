import DartsCore
import SwiftData
import SwiftUI

/// Strategy (Phase 5): the best scoring target (E1) and the personal checkout routes (E2) of one player,
/// from all completed games. The screen calculates both off the main thread.
struct StrategyView: View {
    let playerID: UUID

    @Environment(StatsStore.self) private var stats
    @Environment(\.modelContext) private var context
    @State private var result: (targets: ScoringTargets, checkouts: CheckoutComparison)?
    @State private var usualTarget: Segment?
    @State private var style = CheckoutStyle.learned

    var body: some View {
        List {
            if let result {
                scoringSection(result.targets)
                checkoutSection(result.checkouts)
            } else {
                Section {
                    ProgressView("Calculating").frame(maxWidth: .infinity)
                }
            }
        }
        .navigationTitle("Strategy")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: stats.version) {
            let id = playerID
            if let player = try? context.fetch(FetchDescriptor<Player>(predicate: #Predicate { $0.id == id })).first {
                usualTarget = player.usualScoringTargetCode.flatMap(Segment.init(code:))
                style = player.checkoutStyle
            }
            await stats.refreshIfNeeded(container: context.container)
            let analyses = stats.analyses
            let target = usualTarget
            let calculated = await Task.detached(priority: .userInitiated) {
                (ScoringTargets.calculate(playerID: id, analyses: analyses, usualTarget: target),
                 CheckoutComparison.calculate(playerID: id, analyses: analyses))
            }.value
            // An older calculation never replaces a newer one.
            guard !Task.isCancelled else { return }
            result = calculated
        }
    }

    // MARK: - E1

    private func scoringSection(_ targets: ScoringTargets) -> some View {
        Section {
            if targets.entries.isEmpty {
                Text(usualTarget == nil
                     ? "No darts at a known scoring target yet. Set your usual scoring target in the player editor, "
                        + "or train with Target Practice."
                     : "No darts at a known scoring target yet. Play X01 or train with Target Practice.")
                    .foregroundStyle(.secondary)
            }
            ForEach(targets.entries.prefix(6), id: \.target) { entry in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.target.label).font(.headline)
                        Text(detail(entry)).font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if entry.passesGate {
                        Text(entry.mean.formatted(.number.precision(.fractionLength(1))))
                            .font(.title3.weight(.semibold)).monospacedDigit()
                    }
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            Text("Scoring Targets")
        } footer: {
            Text(scoringFooter(targets))
        }
    }

    private func detail(_ entry: ScoringTargets.Entry) -> String {
        guard entry.passesGate else {
            return "Not enough data yet (\(ScoringTargets.gate.progress(entry.darts)))"
        }
        let low = entry.interval.lowerBound.formatted(.number.precision(.fractionLength(1)))
        let high = entry.interval.upperBound.formatted(.number.precision(.fractionLength(1)))
        var text = "Points per dart, \(low)–\(high) · \(entry.darts.formatted()) darts"
        if entry.assumedDarts > 0 {
            text += entry.assumedDarts == entry.darts ? " · assuming you aim at \(entry.target.label)"
                : " · \(entry.assumedDarts.formatted()) assumed"
        }
        return text
    }

    private func scoringFooter(_ targets: ScoringTargets) -> String {
        if let best = targets.best, let entry = targets.entries.first(where: { $0.target == best }) {
            return "Based on \(entry.darts.formatted()) recorded darts, your expected score is higher aiming at "
                + "\(best.label) (estimate, not a guarantee)."
        }
        let compared = targets.entries.filter(\.passesGate).count
        return compared < 2
            ? "A comparison needs \(ScoringTargets.gate.minimum) darts at each of 2 targets."
            : "No target is clearly better: the 95 % ranges overlap."
    }

    // MARK: - E2

    private func checkoutSection(_ comparison: CheckoutComparison) -> some View {
        Section {
            if comparison.entries.isEmpty {
                Text(checkoutEmptyText(comparison.model)).foregroundStyle(.secondary)
            }
            ForEach(comparison.entries, id: \.remaining) { entry in
                DisclosureGroup {
                    Text(why(entry, model: comparison.model)).font(.subheadline).foregroundStyle(.secondary)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("\(entry.remaining)").font(.headline).monospacedDigit()
                        Text("Standard: \(route(entry.standard)) · \(percent(entry.standardProbability))")
                            .font(.subheadline).foregroundStyle(.secondary)
                        Text("Yours: \(route(entry.personal)) · \(percent(entry.personalProbability))")
                            .font(.subheadline.weight(.semibold))
                    }
                }
            }
        } header: {
            Text("Your Checkouts · Double Out")
        } footer: {
            Text("The chance to finish in one visit of 3 darts. A personal route needs "
                 + "\(SegmentModel.minimumDarts) darts at each segment and a chance "
                 + "\(Int(CheckoutPlanner.probabilityMargin * 100)) percentage points higher. "
                 + "Games use these routes with the checkout style \"Learned\"."
                 + (style == .learned ? "" : " Your checkout style is \"\(style.title)\"."))
        }
    }

    /// The empty state: the progress of the double with the most darts.
    private func checkoutEmptyText(_ model: SegmentModel) -> String {
        let doubles = (1...20).map { Segment.double($0) } + [.bull]
        guard let most = doubles.max(by: { model.darts(at: $0) < model.darts(at: $1) }), model.darts(at: most) > 0 else {
            return "Not enough data yet. Play X01 or the Checkout Trainer: each double needs "
                + "\(SegmentModel.minimumDarts) darts."
        }
        let darts = model.darts(at: most)
        if darts < SegmentModel.minimumDarts {
            return "Not enough data yet (\(darts)/\(SegmentModel.minimumDarts) darts at \(most.label), your most-used double)."
        }
        return "Your darts do not make a route clearly better than the standard route yet. Your routes are the standard routes."
    }

    /// The hit rates of the segments of both routes, for "Why?".
    private func why(_ entry: CheckoutComparison.Entry, model: SegmentModel) -> String {
        var seen = Set<Segment>()
        let segments = (entry.personal + entry.standard).filter { seen.insert($0).inserted }
        let rates = segments.map { segment in
            let darts = model.darts(at: segment)
            let estimate = percent(model.spread(aiming: segment).hit)
            guard darts > 0 else { return "\(segment.label): no darts (standard estimate \(estimate))" }
            let hits = model.hits(at: segment)
            let observed = percent(Double(hits) / Double(darts))
            return "\(segment.label): \(hits) of \(darts.formatted()) hit (\(observed), estimate \(estimate))"
        }
        var text = "Your darts: " + rates.joined(separator: "; ") + "."
        if entry.personalProbability < entry.standardProbability {
            text += " Your route leaves a better finish after a miss."
        }
        return text
    }

    private func route(_ segments: [Segment]) -> String { segments.map(\.label).joined(separator: " ") }

    private func percent(_ value: Double) -> String { value.formatted(.percent.precision(.fractionLength(0))) }
}

#Preview {
    NavigationStack {
        StrategyView(playerID: UUID())
    }
    .modelContainer(PreviewData.container)
    .environment(StatsStore())
}
