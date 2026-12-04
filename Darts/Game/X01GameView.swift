import DartsCore
import SwiftData
import SwiftUI

/// The X01 game: scoreboard rows, the panel of the active player and the result screen in the shared game shell.
struct X01GameView: View {
    let session: GameSession<X01State>
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(StatsStore.self) private var stats
    @Environment(\.modelContext) private var context
    /// The checkout planner of each player in throw order. Empty until the task made them: standard routes.
    @State private var planners: [CheckoutPlanner?] = []
    /// New planners that wait for the end of the visit, so that the route stays stable in a visit.
    @State private var pendingPlanners: [CheckoutPlanner?]?
    /// The records that this game set, by player. Calculated off the main thread when the result shows.
    @State private var newRecords: [UUID: [RecordEvent]] = [:]
    /// The session insights of the players after this game (A9). Only on the result screen, never during play.
    @State private var insights: [UUID: [Insight]] = [:]
    /// The all-time X01 average of each player (with the old-app stats), for the colour of "Avg" on the cards.
    @State private var baselines: [UUID: FormBaseline] = [:]

    var body: some View {
        GameScreen(session: session, title: session.config.summary, progress: progressText,
                   bustText: { "\(session.players[$0].name) back to \(session.state.players[$0].remaining)" },
                   persistentMessage: LegWonBanner.text(for: session.state, players: session.players),
                   onClose: onClose) {
            scoreboard
        } accessory: {
            let index = session.state.currentPlayerIndex
            X01ActivePanel(player: session.players[index], state: session.state,
                           planner: planners.indices.contains(index) ? planners[index] : nil)
        } result: {
            X01ResultView(players: session.players, state: session.state, newRecords: newRecords, insights: insights,
                          onContinue: session.continuePlaying, onUndo: session.undo, onDone: onClose)
        }
        // The records and the session insights of this game against all earlier completed games. Undo or more darts calculate again.
        // Without the loaded history every value looks new: wait for the first load.
        .task(id: [session.showsResult ? session.dartCount : -1, stats.hasLoaded ? stats.version : -1]) {
            guard session.showsResult, stats.hasLoaded else {
                newRecords = [:]
                insights = [:]
                return
            }
            let input = session.statsInput()
            let history = stats.analyses
            let result = await Task.detached(priority: .userInitiated) {
                GameAnalysis.analyze(input).map {
                    (PersonalRecords.newRecords(in: $0, history: history), Insights.session(after: $0, history: history))
                }
            }.value
            guard !Task.isCancelled else { return }
            newRecords = result?.0 ?? [:]
            insights = result?.1 ?? [:]
        }
        // The learned profiles change when the statistics load. A planner builds its tables off the main thread.
        .task(id: stats.version) {
            let ids = session.players.map(\.id)
            let history = stats.analyses
            let legacy = stats.legacy
            let made = await Task.detached(priority: .userInitiated) {
                FormComparison.x01Baselines(history, legacy: legacy, playerIDs: ids)
            }.value
            guard !Task.isCancelled else { return }
            baselines = made
        }
        .task(id: stats.version) {
            let outRule = session.config.outRule
            let requests = session.players.map(\.checkoutProfileRequest)
            let analyses = stats.analyses
            let made = await Task.detached(priority: .userInitiated) {
                requests.map { request in
                    request.planner(outRule: outRule, analyses: analyses)
                }
            }.value
            guard !Task.isCancelled else { return }
            if session.state.currentVisit.count == 0 {
                planners = made
            } else {
                pendingPlanners = made
            }
        }
        // Games that ended since the last load count for "Learned". A changed load starts the task above again.
        .task { await stats.refreshIfNeeded(container: context.container) }
        .onChange(of: session.state.currentVisit.count) { _, count in
            if count == 0, let pending = pendingPlanners {
                planners = pending
                pendingPlanners = nil
            }
        }
        // The session stores the next dart of the shown route with each dart (suggested target).
        .onChange(of: shownSuggestion, initial: true) { _, suggestion in
            session.suggestedNextTarget = suggestion
        }
    }

    /// The next dart of the route that the checkout banner shows now, or `nil`.
    private var shownSuggestion: Segment? {
        let index = session.state.currentPlayerIndex
        guard case .route(let route) = CheckoutHint(state: session.state,
                                                    planner: planners.indices.contains(index) ? planners[index] : nil)
        else { return nil }
        return route.first
    }

    private var progressText: String {
        let state = session.state
        var parts: [String] = []
        if state.config.format.sets != nil { parts.append("Set \(state.setIndex + 1)") }
        parts.append("Leg \(state.legIndex + 1)")
        parts.append("Round \(state.visitIndex + 1)")
        return parts.joined(separator: " · ")
    }

    private var scoreboard: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 12) {
                    ForEach(session.players.indices, id: \.self) { index in
                        X01ScoreboardRow(player: session.players[index], index: index, state: session.state,
                                         baseline: baselines[session.players[index].id],
                                         isRoomy: session.players.count <= 3)
                            .id(index)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: session.state.currentPlayerIndex)
            }
            .onChange(of: session.state.currentPlayerIndex) { _, newValue in
                withAnimation(reduceMotion ? nil : .snappy(duration: 0.2)) { proxy.scrollTo(newValue, anchor: .center) }
            }
        }
    }
}

#Preview {
    X01GameView(session: PreviewData.x01Game(), onClose: {})
        .environment(StatsStore())
}
