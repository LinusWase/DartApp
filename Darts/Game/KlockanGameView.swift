import DartsCore
import SwiftUI

/// The Klockan game: each player's target and progress, and the result screen.
struct KlockanGameView: View {
    let session: GameSession<KlockanState>
    let onClose: () -> Void

    private var state: KlockanState { session.state }

    var body: some View {
        GameScreen(session: session, title: session.config.summary, progress: "Round \(state.round + 1)",
                   highlightedNumbers: highlighted, onClose: onClose) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 8) {
                        ForEach(session.players.indices, id: \.self) { index in
                            KlockanRow(player: session.players[index], state: state.players[index], lastHits: state.lastVisitHits(of: index),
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
            VisitStrip(player: session.players[state.currentPlayerIndex], visit: state.currentVisit,
                       resultText: state.currentVisit.points == 1 ? "1 hit" : "\(state.currentVisit.points) hits",
                       hits: state.currentVisitHits)
        } result: {
            KlockanResultView(players: session.players, state: state, onContinue: session.continuePlaying,
                              onUndo: session.undo, onDone: onClose)
        }
    }

    private var highlighted: Set<Int> {
        let target = state.players[state.currentPlayerIndex].target
        return target >= KlockanState.bullTarget ? [25] : [target]
    }
}

/// Text for a Klockan target: "7", "Bull" or "Done".
func klockanTargetText(_ target: Int) -> String {
    switch target {
    case ...20: "\(target)"
    case KlockanState.bullTarget: "Bull"
    default: "Done"
    }
}

/// One player in Klockan: the current target, the darts of the last visit (a hit is green) and a 1–20 + Bull track.
/// The row has the same size for all players and in all turns: the target has one font size, the dart count
/// never gets smaller, and the dart slots show placeholders before the first visit.
struct KlockanRow: View {
    let player: PlayerSnapshot
    let state: KlockanPlayerState
    /// For each dart of the last visit, true when it hit the target.
    var lastHits: [Bool] = []
    let isActive: Bool
    var place: Int?

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .subheadline) private var slotWidth: CGFloat = 40
    @ScaledMetric(relativeTo: .subheadline) private var slotHeight: CGFloat = 24
    @ScaledMetric(relativeTo: .largeTitle) private var targetSize: CGFloat = 34

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                PlayerAvatarView(player: player, size: 34)
                VStack(alignment: .leading, spacing: 4) {
                    nameLine
                    if stacksSlots {
                        dartCount
                    } else {
                        HStack(spacing: 8) {
                            dartCount
                            slots
                        }
                    }
                }
                Spacer(minLength: 8)
                target
            }
            // From xxLarge text the slots get their own line with the full width of the row, so that the row
            // never gets wider than the screen. The text size alone selects the layout (no change during play).
            if stacksSlots { slots }
            HStack(spacing: 2) {
                ForEach(1...KlockanState.bullTarget, id: \.self) { target in
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(target < state.target ? AnyShapeStyle(Color.accentColor)
                              : target == state.target ? AnyShapeStyle(Color.accentColor.opacity(0.35))
                              : AnyShapeStyle(.fill.tertiary))
                        .frame(height: 8)
                }
            }
        }
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isActive ? AnyShapeStyle(Color.accentColor.opacity(0.14)) : AnyShapeStyle(.background.secondary))
        }
        .overlay {
            if isActive {
                RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .opacity(place == nil ? 1 : 0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name), " + (place.map { "\(ordinal($0)) place, " } ?? "")
            + (state.hasFinished ? "finished" : "target \(klockanTargetText(state.target))")
            + ", \(state.darts) darts" + lastVisitText + (isActive ? ", throwing now" : ""))
    }

    private var stacksSlots: Bool { dynamicTypeSize >= .xxLarge }

    private var nameLine: some View {
        HStack(spacing: 4) {
            if isActive {
                Image(systemName: "arrowtriangle.right.fill").font(.caption2).foregroundStyle(Color.accentColor)
            }
            Text(player.name).font(.headline).lineLimit(1)
            if let place { PlaceBadge(place: place) }
        }
    }

    private var dartCount: some View {
        Text(state.darts == 1 ? "1 dart" : "\(state.darts) darts")
            .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            .lineLimit(1)
            .fixedSize()
    }

    /// The 3 darts of the last visit, or placeholders before the first visit.
    private var slots: some View {
        HStack(spacing: 4) {
            ForEach(0..<3, id: \.self) { slot in
                DartSlot(segment: state.lastVisit?[slot], isHit: lastHits.indices.contains(slot) && lastHits[slot],
                         font: .subheadline.weight(.semibold))
                    .frame(width: slotWidth, height: slotHeight)
            }
        }
    }

    @ViewBuilder private var target: some View {
        if state.hasFinished {
            Label("Done", systemImage: "checkmark.circle.fill")
                .font(.title3.weight(.bold)).foregroundStyle(Color.accentColor)
                .lineLimit(1).fixedSize()
        } else {
            Text(klockanTargetText(state.target))
                .font(.system(size: targetSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1).fixedSize()
                .contentTransition(.numericText(value: Double(state.target)))
        }
    }

    private var lastVisitText: String {
        guard let visit = state.lastVisit, visit.count > 0 else { return "" }
        return ", last visit " + spokenDarts(visit, hits: lastHits)
    }
}

/// The result screen of Klockan: finishers by darts used, then the others by progress.
struct KlockanResultView: View {
    let players: [PlayerSnapshot]
    let state: KlockanState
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
    let state = KlockanState.replay(config: KlockanConfig(), playerCount: 2,
                                    darts: [.single(1), .single(2), .miss, .single(1), .miss, .miss])
    VStack {
        KlockanRow(player: PreviewData.snapshots(1)[0], state: state.players[0], lastHits: state.lastVisitHits(of: 0), isActive: true)
        KlockanRow(player: PreviewData.snapshots(2)[1], state: state.players[1], lastHits: state.lastVisitHits(of: 1), isActive: false)
    }
    .padding()
}
