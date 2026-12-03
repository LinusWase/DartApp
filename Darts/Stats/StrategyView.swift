import DartsCore
import SwiftData
import SwiftUI

/// Strategy (Phase 5): the best scoring target (E1) and the personal checkout routes (E2) of one player,
/// from all completed games. The screen calculates both off the main thread.
struct StrategyView: View {
    let playerID: UUID
    let playerName: String

    @Environment(StatsStore.self) private var stats
    @Environment(\.modelContext) private var context
    @State private var result: (targets: ScoringTargets, checkouts: CheckoutComparison)?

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
            await stats.refreshIfNeeded(container: context.container)
            let analyses = stats.analyses
            let id = playerID
            result = await Task.detached(priority: .userInitiated) {
                (ScoringTargets.calculate(playerID: id, analyses: analyses),
                 CheckoutComparison.calculate(playerID: id, analyses: analyses))
            }.value
        }
    }

    // MARK: - E1

    private func scoringSection(_ targets: ScoringTargets) -> some View {
        Section {
            if targets.entries.isEmpty {
                Text("No darts at a known scoring target yet. Set your usual scoring target in the player editor, "
                     + "or train with Target Practice.")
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
            Text("Best Scoring Target")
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
        if entry.assumedDarts > 0 { text += " · \(entry.assumedDarts.formatted()) assumed" }
        return text
    }

    private func scoringFooter(_ targets: ScoringTargets) -> String {
        if let best = targets.best, let entry = targets.entries.first(where: { $0.target == best }) {
            return "Based on \(entry.darts.formatted()) recorded darts, your expected score is higher aiming at "
                + "\(best.label) (estimate, not a guarantee)."
        }
        return "A target needs \(ScoringTargets.gate.minimum) darts. \"Higher\" needs a clear difference: "
            + "the 95 % ranges do not overlap. \"Assumed\" darts are X01 scoring darts at your usual target."
    }

    // MARK: - E2

    private func checkoutSection(_ comparison: CheckoutComparison) -> some View {
        Section {
            if comparison.entries.isEmpty {
                Text("Your routes are the standard routes.").foregroundStyle(.secondary)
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
            Text("The chance to finish in one visit of 3 darts, from where your darts land. A personal route needs "
                 + "\(SegmentModel.minimumDarts) darts at each segment of the route and a value "
                 + "\(Int(CheckoutPlanner.probabilityMargin * 100)) points better than the standard route. "
                 + "Games use these routes with the checkout style \"Learned\".")
        }
    }

    /// The hit rates of the segments of both routes, for "Why?".
    private func why(_ entry: CheckoutComparison.Entry, model: SegmentModel) -> String {
        var seen = Set<Segment>()
        let segments = (entry.personal + entry.standard).filter { seen.insert($0).inserted }
        let rates = segments.map { segment in
            let darts = model.darts(at: segment)
            let rate = percent(model.spread(aiming: segment).hit)
            return darts == 0 ? "\(segment.label): \(rate) (standard, no darts)" : "\(segment.label): \(rate) of \(darts.formatted()) darts"
        }
        var text = "Your hit rates: " + rates.joined(separator: ", ") + "."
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
        StrategyView(playerID: UUID(), playerName: "Anna")
    }
    .modelContainer(PreviewData.container)
    .environment(StatsStore())
}
