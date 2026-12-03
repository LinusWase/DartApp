import DartsCore
import SwiftData
import SwiftUI

// MARK: - Drill

/// A drill (daily challenge, target practice, three-dart challenge): the target, the score and the next targets.
struct DrillGameView: View {
    let session: GameSession<DrillState>
    let onClose: () -> Void

    @Environment(StatsStore.self) private var stats
    @Environment(\.modelContext) private var context
    /// The best earlier result of the same drill (`TR-DAILY`, `TR-3DC`), for the result screen.
    @State private var previousBest: TrainingBest?

    private var state: DrillState { session.state }

    var body: some View {
        GameScreen(session: session, title: session.config.summary, progress: progressText,
                   highlightedNumbers: state.target?.number.map { [$0] } ?? [], onClose: onClose) {
            DrillBoard(state: state)
        } accessory: {
            VisitStrip(player: session.players[0], visit: state.currentVisit,
                       resultText: state.currentVisit.count == 0 ? "" : "+\(state.currentVisit.points)")
        } result: {
            TrainingResultView(title: "Training Complete", subtitle: session.config.summary, player: session.players[0],
                               value: "\(state.score)", unit: state.score == 1 ? "point" : "points",
                               best: previousBest?.text(for: Double(state.score)),
                               onUndo: session.undo, onDone: onClose) {
                LabeledContent("Target hits", value: TrainingText.rate(state.exactHits, of: state.dartCount))
                LabeledContent("Number hits (1 point)", value: "\(state.numberHits)")
                LabeledContent("Maximum", value: "\(state.config.maximumScore) points")
            }
        }
        .task(id: [session.showsResult ? session.dartCount : -1, stats.hasLoaded ? stats.version : -1]) {
            previousBest = await TrainingBest.load(for: session, stats: stats) { counters in
                Double(counters.score)
            }
        }
        .task { await stats.refreshIfNeeded(container: context.container) }
    }

    private var progressText: String {
        guard let index = state.targetIndex else { return "Complete" }
        let config = state.config
        if config.dartsPerTarget == 1 { return "Dart \(state.dartCount + 1) of \(config.totalDarts)" }
        let dart = config.dartsPerTarget - state.dartsLeftAtTarget + 1
        return "Target \(index + 1) of \(config.targets.count) · Dart \(dart) of \(config.dartsPerTarget)"
    }
}

/// The current target in large text, the score and the next targets.
struct DrillBoard: View {
    let state: DrillState

    /// The name under the target. A single has the same label and name ("18"), so the caption says the ring.
    private func caption(for target: Segment) -> String {
        if case .single(let number) = target { return "Single \(number)" }
        return target.spokenName
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if let target = state.target {
                    VStack(spacing: 4) {
                        Text("Target").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        Text(target.label)
                            .font(.system(size: 96, weight: .heavy, design: .rounded))
                            .lineLimit(1).minimumScaleFactor(0.5)
                            .foregroundStyle(Color.accentColor)
                            .contentTransition(.opacity)
                        Text(caption(for: target)).font(.headline).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Target \(target.spokenName)")
                }
                HStack(spacing: 12) {
                    TrainingNumberCard(title: "Score", value: "\(state.score)",
                                       detail: "of \(state.config.maximumScore)")
                    TrainingNumberCard(title: "Target Hits", value: "\(state.exactHits)",
                                       detail: "of \(state.dartCount) darts")
                }
                if !nextTargets.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Next").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        Text(nextTargets.map(\.label).joined(separator: " · "))
                            .font(.title3.weight(.semibold)).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
                Text("3 points for the target, 1 point for the number in another ring.")
                    .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
        }
    }

    /// The next targets after the current one, at most 6.
    private var nextTargets: [Segment] {
        guard let index = state.targetIndex else { return [] }
        return Array(state.config.targets.dropFirst(index + 1).prefix(6))
    }
}

// MARK: - Checkout trainer

/// The checkout trainer: the number, the score left, the darts left and the route.
struct CheckoutTrainerGameView: View {
    let session: GameSession<CheckoutTrainerState>
    let onClose: () -> Void

    @Environment(StatsStore.self) private var stats
    @Environment(\.modelContext) private var context
    @State private var planner: CheckoutPlanner?
    @State private var pendingPlanner: CheckoutPlanner??
    @State private var previousBest: TrainingBest?

    private var state: CheckoutTrainerState { session.state }

    var body: some View {
        GameScreen(session: session, title: session.config.summary, progress: progressText,
                   bustText: { _ in "back to \(state.remaining)" }, persistentMessage: attemptMessage,
                   persistentStyle: state.attempts.last?.finished == false ? .bust : .info,
                   onClose: onClose) {
            CheckoutTrainerBoard(state: state)
        } accessory: {
            CheckoutTrainerPanel(player: session.players[0], state: state, route: route)
        } result: {
            TrainingResultView(title: "Training Complete", subtitle: session.config.summary, player: session.players[0],
                               value: "\(state.finishedCount) of \(state.attempts.count)", unit: "finished",
                               best: previousBest?.text(for: Double(state.finishedCount)),
                               onUndo: session.undo, onDone: onClose) {
                let counters = analysisCounters
                LabeledContent("Conversion", value: TrainingText.rate(state.finishedCount, of: state.attempts.count))
                LabeledContent("Darts per finish", value: counters.dartsPerFinish.map(TrainingText.decimal) ?? "–")
                ForEach(Array(state.attempts.enumerated()), id: \.offset) { _, attempt in
                    LabeledContent("\(attempt.number)", value: attempt.finished
                                   ? "Finished · \(attempt.darts) darts" : "Not finished · \(attempt.darts) darts")
                }
            }
        }
        // The same personal routes as X01. New planners wait for the start of a visit.
        .task(id: stats.version) {
            let outRule = session.config.outRule
            let request = session.players[0].checkoutProfileRequest
            let analyses = stats.analyses
            let made = await Task.detached(priority: .userInitiated) {
                request.resolve(analyses: analyses).map { CheckoutPlanner(outRule: outRule, profile: $0) }
            }.value
            guard !Task.isCancelled else { return }
            if state.currentVisit.count == 0 { planner = made } else { pendingPlanner = .some(made) }
        }
        .onChange(of: state.currentVisit.count) { _, count in
            if count == 0, let pending = pendingPlanner {
                planner = pending
                pendingPlanner = nil
            }
        }
        .onChange(of: route?.first, initial: true) { _, next in session.suggestedNextTarget = next }
        .task(id: [session.showsResult ? session.dartCount : -1, stats.hasLoaded ? stats.version : -1]) {
            previousBest = await TrainingBest.load(for: session, stats: stats) { Double($0.score) }
        }
        .task { await stats.refreshIfNeeded(container: context.container) }
    }

    private var route: [Segment]? { state.checkoutRoute(planner: planner) }

    private var analysisCounters: TrainingCounters {
        var counters = TrainingCounters(mode: .checkout(difficulty: session.config.difficulty,
                                                        dartLimit: session.config.dartLimit,
                                                        outRule: session.config.outRule))
        counters.attempts = state.attempts
        return counters
    }

    private var progressText: String {
        guard !state.isOver else { return "Complete" }
        return "Number \(state.numberIndex + 1) of \(state.config.numbers.count) · \(state.finishedCount) finished"
    }

    /// The result of the last number, until the first dart at the next number. It comes from the state only.
    private var attemptMessage: String? {
        guard !state.isOver, state.dartsAtNumber == 0, let last = state.attempts.last else { return nil }
        return last.finished ? "\(last.number) finished in \(last.darts) darts" : "\(last.number) not finished"
    }
}

/// The number of the attempt and the results so far.
struct CheckoutTrainerBoard: View {
    let state: CheckoutTrainerState

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    TrainingNumberCard(title: "Number", value: state.number.map { "\($0)" } ?? "–",
                                       detail: "\(state.numberIndex + 1) of \(state.config.numbers.count)")
                    TrainingNumberCard(title: "Darts Left", value: "\(state.dartsLeft)",
                                       detail: "of \(state.config.dartLimit)")
                }
                if !state.attempts.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Results").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        ForEach(Array(state.attempts.enumerated().reversed()), id: \.offset) { _, attempt in
                            HStack(spacing: 8) {
                                Image(systemName: attempt.finished ? "checkmark.circle.fill" : "xmark.circle")
                                    .foregroundStyle(attempt.finished ? Color.green : Color.secondary)
                                    .accessibilityHidden(true)
                                Text("\(attempt.number)").font(.headline.monospacedDigit())
                                Spacer()
                                Text(attempt.finished ? "\(attempt.darts) darts" : "Not finished · \(attempt.darts) darts")
                                    .font(.subheadline).foregroundStyle(.secondary)
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .padding(12)
        }
    }
}

/// The panel above the pad: the score left in large text, the route and the darts of the visit.
/// The panel has the same height in each state, so that the pad does not move.
struct CheckoutTrainerPanel: View {
    let player: PlayerSnapshot
    let state: CheckoutTrainerState
    let route: [Segment]?

    @Environment(\.padModifier) private var modifier

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .center, spacing: 10) {
                PlayerAvatarView(player: player, size: 40)
                VStack(alignment: .leading, spacing: 4) {
                    Text(player.name).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.6)
                    Text(routeText).font(.headline).foregroundStyle(route == nil ? .secondary : Color.accentColor)
                        .lineLimit(1).minimumScaleFactor(0.6)
                }
                .layoutPriority(1)
                Spacer(minLength: 4)
                Text("\(state.remaining)")
                    .font(.system(size: 84, weight: .heavy, design: .rounded))
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                    .contentTransition(.numericText(value: Double(state.remaining)))
            }
            VisitSlots(visit: state.currentVisit, modifier: modifier,
                       total: state.currentVisit.count == 0 ? "" : "\(state.currentVisit.points)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name), \(state.remaining) left, \(state.dartsLeft) darts left. \(routeText)")
    }

    private var routeText: String {
        if let route { return "Checkout " + route.map(\.label).joined(separator: " ") }
        return state.dartsLeft == 1 ? "No checkout with 1 dart" : "No checkout with \(min(state.dartsLeft, 3)) darts"
    }
}

// MARK: - Scoring drill

/// "Beat Your Average": the average against the target, the average needed and the visits.
struct ScoringDrillGameView: View {
    let session: GameSession<ScoringDrillState>
    let onClose: () -> Void

    @Environment(StatsStore.self) private var stats
    @Environment(\.modelContext) private var context
    @State private var previousBest: TrainingBest?

    private var state: ScoringDrillState { session.state }

    var body: some View {
        GameScreen(session: session, title: session.config.summary, progress: progressText, onClose: onClose) {
            ScoringDrillBoard(state: state)
        } accessory: {
            VisitStrip(player: session.players[0], visit: state.currentVisit,
                       resultText: state.currentVisit.count == 0 ? "" : "\(state.currentVisit.points)")
        } result: {
            TrainingResultView(title: state.isBeaten ? "Target Beaten" : "Target Not Beaten",
                               subtitle: session.config.summary, player: session.players[0],
                               value: state.average.map(TrainingText.decimal) ?? "–", unit: "average",
                               best: previousBest?.text(for: state.average ?? 0, decimals: true),
                               success: state.isBeaten, onUndo: session.undo, onDone: onClose) {
                LabeledContent("Target", value: TrainingText.decimal(state.config.targetAverage))
                LabeledContent("Points", value: "\(state.points) · \(state.dartCount) darts")
                LabeledContent("Best visit", value: "\(state.visitTotals.max() ?? 0)")
            }
        }
        .task(id: [session.showsResult ? session.dartCount : -1, stats.hasLoaded ? stats.version : -1]) {
            previousBest = await TrainingBest.load(for: session, stats: stats) { $0.average ?? 0 }
        }
        .task { await stats.refreshIfNeeded(container: context.container) }
    }

    private var progressText: String {
        state.isOver ? "Complete" : "Visit \(state.visitTotals.count + 1) of \(state.config.visits)"
    }
}

struct ScoringDrillBoard: View {
    let state: ScoringDrillState

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    TrainingNumberCard(title: "Average", value: state.average.map(TrainingText.decimal) ?? "–",
                                       detail: "target " + TrainingText.decimal(state.config.targetAverage),
                                       highlight: state.average == nil ? nil : state.isBeaten)
                    TrainingNumberCard(title: "Needed", value: neededText, detail: "for the visits left")
                }
                if !state.visitTotals.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Visits").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                        Text(state.visitTotals.map(String.init).joined(separator: " · "))
                            .font(.title3.weight(.semibold)).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
                }
                Text("Each dart scores its face value. There is no bust.")
                    .font(.footnote).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(12)
        }
    }

    private var neededText: String {
        guard let needed = state.neededAverage else { return "–" }
        if needed == 0 { return "Safe" }
        return needed > 180 ? "Out of reach" : TrainingText.decimal(needed)
    }
}

// MARK: - Shared

/// A number with a title and a detail, for the training boards.
struct TrainingNumberCard: View {
    let title: String
    let value: String
    let detail: String
    /// `true` green, `false` orange, `nil` no colour. Text says the same, so colour is never alone.
    var highlight: Bool?

    var body: some View {
        VStack(spacing: 2) {
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Text(value).font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.5)
                .foregroundStyle(highlight.map { $0 ? Color.green : Color.orange } ?? Color.primary)
                .contentTransition(.numericText())
            Text(detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// The best earlier result of the same training, without the game on screen.
nonisolated struct TrainingBest: Equatable, Sendable {
    /// The best earlier value, or `nil` when there is no earlier result.
    var value: Double?

    /// "New personal best", "Personal best: 54" or "First result", for the result screen.
    func text(for current: Double, decimals: Bool = false) -> String {
        guard let value else { return "No personal best yet" }
        let format = { (v: Double) in decimals ? TrainingText.decimal(v) : "\(Int(v))" }
        return current > value ? "New personal best (before: \(format(value)))" : "Personal best: \(format(value))"
    }

    /// The best value (higher is better) of the earlier completed games of the same training (§3.5): the same
    /// daily challenge, the same three-dart difficulty, the same checkout trainer settings, or any scoring drill.
    /// `nil` before the statistics load, and for target practice (its targets differ from session to session).
    @MainActor
    static func load<State: DartGame>(for session: GameSession<State>, stats: StatsStore,
                                      value: @escaping @Sendable (TrainingCounters) -> Double) async -> TrainingBest? {
        guard session.showsResult, stats.hasLoaded else { return nil }
        let input = session.statsInput()
        let history = stats.analyses
        let playerID = session.players[0].id
        return await Task.detached(priority: .userInitiated) { () -> TrainingBest? in
            guard let mode = GameAnalysis.analyze(input)?.player(playerID)?.training?.mode, mode != .targetPractice
            else { return nil }
            let earlier = TrainingResults.results(playerID: playerID, analyses: history) { other in
                switch (other, mode) {
                case (.daily(let a, _), .daily(let b, _)): a == b
                case (.scoring, .scoring): true
                default: other == mode
                }
            }.filter { $0.gameID != input.id }
            return TrainingBest(value: earlier.map { value($0.counters) }.max())
        }.value
    }
}

/// The result screen of a training: the main value, the personal best, details, and Done, Again and Undo.
struct TrainingResultView<Details: View>: View {
    let title: String
    let subtitle: String
    let player: PlayerSnapshot
    let value: String
    let unit: String
    /// The personal best text, or `nil` to show none.
    let best: String?
    /// `true` for a success icon, `false` for a miss, `nil` for a neutral result.
    var success: Bool?
    let onUndo: () -> Void
    let onDone: () -> Void
    @ViewBuilder let details: () -> Details

    @Environment(\.rematchCurrentGame) private var again

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    Image(systemName: icon)
                        .font(.system(size: 44))
                        .foregroundStyle(success == false ? AnyShapeStyle(Color.orange) : AnyShapeStyle(Color.yellow.gradient))
                    PlayerAvatarView(player: player, size: 48)
                    Text(title).font(.largeTitle.bold()).multilineTextAlignment(.center)
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(value).font(.system(size: 56, weight: .heavy, design: .rounded)).monospacedDigit()
                            .lineLimit(1).minimumScaleFactor(0.5)
                        Text(unit).font(.title3).foregroundStyle(.secondary)
                    }
                    if let best {
                        Text(best).font(.headline)
                            .foregroundStyle(best.hasPrefix("New") ? Color.accentColor : .secondary)
                    }
                }
                .accessibilityElement(children: .combine)

                VStack(spacing: 10) { details() }
                    .padding()
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding()
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    Button(action: onDone) {
                        Text("Done").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    if let again {
                        Button { again(()) } label: {
                            Label("Again", systemImage: "arrow.clockwise").font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                // A small text button: Undo is rare, and it must not compete with Done and Again (UX audit G14).
                Button(action: onUndo) {
                    Label("Undo Last Dart", systemImage: "arrow.uturn.backward")
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderless)
                .tint(.red)
            }
            .padding()
            .background(.bar)
        }
    }

    private var icon: String {
        switch success {
        case true: "checkmark.seal.fill"
        case false: "target"
        case nil: "flag.checkered"
        }
    }
}

/// Number formats of the training screens.
nonisolated enum TrainingText {
    static func decimal(_ value: Double) -> String { value.formatted(.number.precision(.fractionLength(1))) }

    /// For example "12 of 30 · 40 %".
    static func rate(_ part: Int, of whole: Int) -> String {
        guard whole > 0 else { return "–" }
        let percent = (Double(part) / Double(whole) * 100).formatted(.number.precision(.fractionLength(0)))
        return "\(part) of \(whole) · \(percent) %"
    }
}

#Preview("Drill") {
    let config = DailyChallenge.config(forDay: 20261203)
    let state = DrillState.replay(config: config, playerCount: 1, darts: [.double(1), .single(2), .miss])
    DrillBoard(state: state)
}

#Preview("Checkout trainer") {
    let config = CheckoutTrainerConfig(numbers: [40, 81, 121], dartLimit: 9)
    let state = CheckoutTrainerState.replay(config: config, playerCount: 1, darts: [.single(20), .double(10), .triple(19)])
    VStack {
        CheckoutTrainerBoard(state: state)
        CheckoutTrainerPanel(player: PreviewData.snapshots(1)[0], state: state,
                             route: state.checkoutRoute())
    }
}

#Preview("Scoring drill") {
    let state = ScoringDrillState.replay(config: ScoringDrillConfig(targetAverage: 55), playerCount: 1,
                                         darts: [.triple(20), .single(20), .single(5)])
    ScoringDrillBoard(state: state)
}

#Preview("Result") {
    TrainingResultView(title: "Training Complete", subtitle: "Beat Your Average · 10 visits", player: PreviewData.snapshots(1)[0],
                       value: "57.3", unit: "average", best: "Best 61.0", success: true, onUndo: {}, onDone: {}) {
        LabeledContent("Target", value: "55.0")
        LabeledContent("Darts", value: "30")
    }
}
