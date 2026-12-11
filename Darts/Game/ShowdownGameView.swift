import DartsCore
import SwiftUI

/// The Showdown game: the Klockan rows, the twist of the round above the pad, and the result screen.
struct ShowdownGameView: View {
    let session: GameSession<ShowdownState>
    let onClose: () -> Void

    private var state: ShowdownState { session.state }

    /// The twist of a new round, until the first dart of the round. It comes from the state only.
    private var twistMessage: String? {
        guard !state.isOver, state.round > 0, state.currentVisit.count == 0,
              (0..<state.currentPlayerIndex).allSatisfy({ state.players[$0].hasFinished }) else { return nil }
        return "Round \(state.round + 1) · Twist: \(state.twist.title)"
    }

    var body: some View {
        GameScreen(session: session, title: session.config.summary, progress: "Round \(state.round + 1)",
                   highlightedNumbers: highlighted, persistentMessage: twistMessage, onClose: onClose) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(session.players.indices, id: \.self) { index in
                            KlockanRow(player: session.players[index], state: state.players[index],
                                       lastHits: state.lastVisitHits[index],
                                       isActive: !state.isOver && state.currentPlayerIndex == index,
                                       place: state.place(of: index))
                                .id(index)
                        }
                    }
                    .padding(12)
                    .animation(.snappy(duration: 0.2), value: state.currentPlayerIndex)
                }
                .onChange(of: state.currentPlayerIndex) { _, index in
                    withAnimation(.snappy(duration: 0.2)) { proxy.scrollTo(index, anchor: .center) }
                }
            }
        } accessory: {
            VStack(spacing: 6) {
                TwistBanner(twist: state.twist)
                VisitStrip(player: session.players[state.currentPlayerIndex], visit: state.currentVisit,
                           resultText: state.currentVisit.points == 1 ? "1 hit" : "\(state.currentVisit.points) hits",
                           hits: state.currentVisitHits)
            }
        } result: {
            ShowdownResultView(players: session.players, state: state, onContinue: session.continuePlaying,
                               onUndo: session.undo, onDone: onClose)
        }
    }

    private var highlighted: Set<Int> {
        let target = state.players[state.currentPlayerIndex].target
        return target >= KlockanState.bullTarget ? [25] : [target]
    }
}

extension KlockanConfig.Variant {
    /// The symbol of a Showdown twist.
    var systemImage: String {
        switch self {
        case .standard: "target"
        case .skip: "forward.fill"
        case .doublesOnly: "2.circle.fill"
        case .triplesOnly: "3.circle.fill"
        }
    }
}

/// The twist of the round: a symbol, the name and what counts.
struct TwistBanner: View {
    let twist: KlockanConfig.Variant

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: twist.systemImage)
                .font(.title3)
                .foregroundStyle(Color.accentColor)
                .frame(width: 26)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text("Twist: \(twist.title)").font(.headline)
                // One line that gets smaller: the banner has the same height in each round.
                Text(twist.detail).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Twist \(twist.title). \(twist.detail)")
        .contentTransition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: twist)
    }
}

/// The result screen of Showdown: finishers by darts used, then the others by progress.
struct ShowdownResultView: View {
    let players: [PlayerSnapshot]
    let state: ShowdownState
    var onContinue: () -> Void = {}
    let onUndo: () -> Void
    let onDone: () -> Void

    var body: some View {
        ResultScaffold(placements: state.placements.map { $0.map { players[$0] } }, subtitle: state.config.summary,
                       nextPlace: state.nextPlace, onContinue: onContinue, onUndo: onUndo, onDone: onDone) {
            Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Player").gridColumnAlignment(.leading)
                    Text("Next target")
                    Text("Darts")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                Divider()
                ForEach(ranking, id: \.self) { index in
                    let player = state.players[index]
                    GridRow {
                        Text(players[index].name).lineLimit(1).gridColumnAlignment(.leading)
                        Text(player.hasFinished ? "Done" : klockanTargetText(player.target))
                        Text("\(player.finishedAfterDarts ?? player.darts)")
                    }
                    .font(.body.monospacedDigit())
                }
            }
        }
    }

    private var ranking: [Int] {
        let placed = state.placements.flatMap { $0 }
        let others = state.players.indices.filter { !placed.contains($0) }
            .sorted { state.players[$0].target > state.players[$1].target }
        return placed + others
    }
}

#Preview {
    let state = ShowdownState.replay(config: ShowdownConfig(seed: 7), playerCount: 2,
                                     darts: [.triple(1), .single(2), .miss, .single(1), .miss, .miss])
    VStack {
        KlockanRow(player: PreviewData.snapshots(1)[0], state: state.players[0], lastHits: state.lastVisitHits[0], isActive: true)
        TwistBanner(twist: state.twist)
    }
    .padding()
}
