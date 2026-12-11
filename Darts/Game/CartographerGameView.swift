import DartsCore
import SwiftUI

/// The Dart Cartographer game: the board with the claimed wedges, a row for each player, and the result screen.
struct CartographerGameView: View {
    let session: GameSession<CartographerState>
    let onClose: () -> Void

    private var state: CartographerState { session.state }

    var body: some View {
        GameScreen(session: session, title: session.config.summary(playerCount: session.players.count),
                   progress: "Round \(state.round + 1)", highlightedNumbers: highlighted,
                   claimText: { index in "\(session.players[index].name) claims \(state.lastClaimedNumber.map { "\($0)" } ?? "a wedge")" },
                   onClose: onClose) {
            ScrollView {
                VStack(spacing: 8) {
                    // Small enough that the rows of 2 players show above the pad.
                    CartographerBoard(players: session.players, state: state)
                        .frame(maxWidth: 200)
                        .padding(.top, 4)
                    ForEach(session.players.indices, id: \.self) { index in
                        CartographerRow(player: session.players[index], state: state, index: index,
                                        isActive: !state.isOver && state.currentPlayerIndex == index)
                    }
                }
                .padding(12)
                .animation(.snappy(duration: 0.2), value: state.currentPlayerIndex)
            }
        } accessory: {
            VisitStrip(player: session.players[state.currentPlayerIndex], visit: state.currentVisit,
                       resultText: state.currentVisit.points == 1 ? "1 mark" : "\(state.currentVisit.points) marks")
        } result: {
            CartographerResultView(players: session.players, state: state, onUndo: session.undo, onDone: onClose)
        }
    }

    /// The free wedges that help the current player: wedges with a mark, and the free neighbours of own wedges.
    private var highlighted: Set<Int> {
        let p = state.currentPlayerIndex
        var numbers = Set((1...20).filter { state.owners[$0] == nil && state.marks[p][$0] > 0 })
        for number in state.wedges(of: p) {
            for neighbour in [DartboardLayout.leftNeighbour(of: number), DartboardLayout.rightNeighbour(of: number)]
            where state.owners[neighbour] == nil {
                numbers.insert(neighbour)
            }
        }
        return numbers
    }
}

extension CartographerConfig {
    /// For example "Dart Cartographer · Connect 4".
    nonisolated func summary(playerCount: Int) -> String {
        "Dart Cartographer · Connect \(CartographerState.chainToWin(playerCount: playerCount))"
    }
}

/// The board: each claimed wedge has the colour and the initials of its owner.
struct CartographerBoard: View {
    let players: [PlayerSnapshot]
    let state: CartographerState

    var body: some View {
        DartboardView(fills: fills, wedgeLabels: labels) { _ in }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spokenBoard)
    }

    private var fills: [Int: Color] {
        var fills: [Int: Color] = [:]
        for number in 1...20 {
            guard let owner = state.owners[number] else { continue }
            let colour = PlayerColor.named(players[owner].colorName).color
            for segment in [Segment.single(number), .double(number), .triple(number)] {
                fills[segment.statsIndex] = colour
            }
        }
        return fills
    }

    private var labels: [Int: DartboardView.WedgeLabel] {
        var labels: [Int: DartboardView.WedgeLabel] = [:]
        for number in 1...20 {
            guard let owner = state.owners[number] else { continue }
            let colour = PlayerColor.named(players[owner].colorName)
            labels[number] = DartboardView.WedgeLabel(text: players[owner].initials,
                                                      colour: colour.needsDarkText ? .black : .white)
        }
        return labels
    }

    private var spokenBoard: String {
        let claimed = players.indices.compactMap { index -> String? in
            let wedges = state.wedges(of: index)
            guard !wedges.isEmpty else { return nil }
            return "\(players[index].name): " + wedges.map(String.init).joined(separator: ", ")
        }
        return "Board. " + (claimed.isEmpty ? "No wedges claimed." : claimed.joined(separator: ". "))
    }
}

/// One player: the longest chain against the chain to win, the wedges, and the wedges with a mark.
struct CartographerRow: View {
    let player: PlayerSnapshot
    let state: CartographerState
    let index: Int
    let isActive: Bool

    var body: some View {
        HStack(spacing: 10) {
            PlayerAvatarView(player: player, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if isActive {
                        Image(systemName: "arrowtriangle.right.fill").font(.caption2).foregroundStyle(Color.accentColor)
                    }
                    Text(player.name).font(.headline).lineLimit(1)
                    if let place = state.place(of: index) { PlaceBadge(place: place) }
                }
                Text(wedgesText).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 0) {
                Text("\(state.longestChain(of: index))")
                    .font(.system(.title, design: .rounded, weight: .bold)).monospacedDigit()
                    .contentTransition(.numericText(value: Double(state.longestChain(of: index))))
                Text("of \(state.chainToWin)").font(.caption).foregroundStyle(.secondary)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name), " + (state.place(of: index).map { "\(ordinal($0)) place, " } ?? "")
            + "chain \(state.longestChain(of: index)) of \(state.chainToWin). \(wedgesText)"
            + (isActive ? ", throwing now" : ""))
    }

    /// For example "Wedges 20, 1 · 1 mark on 5".
    private var wedgesText: String {
        let wedges = state.wedges(of: index)
        let marked = DartboardLayout.order.filter { state.owners[$0] == nil && state.marks[index][$0] > 0 }
        var parts = [wedges.isEmpty ? "No wedges" : "Wedges " + wedges.map(String.init).joined(separator: ", ")]
        if !marked.isEmpty { parts.append("1 mark on " + marked.map(String.init).joined(separator: ", ")) }
        return parts.joined(separator: " · ")
    }
}

/// The result screen of Dart Cartographer: the longest chain and the wedges of each player.
struct CartographerResultView: View {
    let players: [PlayerSnapshot]
    let state: CartographerState
    let onUndo: () -> Void
    let onDone: () -> Void

    var body: some View {
        ResultScaffold(placements: state.placements.map { $0.map { players[$0] } },
                       subtitle: state.config.summary(playerCount: players.count), onUndo: onUndo, onDone: onDone) {
            VStack(spacing: 16) {
                CartographerBoard(players: players, state: state).frame(maxWidth: 240)
                Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 8) {
                    GridRow {
                        Text("Player").gridColumnAlignment(.leading)
                        Text("Chain")
                        Text("Wedges")
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    Divider()
                    ForEach(state.placements.flatMap { $0 }, id: \.self) { index in
                        GridRow {
                            Text(players[index].name).lineLimit(1).gridColumnAlignment(.leading)
                            Text("\(state.longestChain(of: index))")
                            Text("\(state.wedges(of: index).count)")
                        }
                        .font(.body.monospacedDigit())
                    }
                }
            }
        }
    }
}

#Preview {
    let state = CartographerState.replay(config: CartographerConfig(), playerCount: 2,
                                         darts: [.double(20), .single(1), .single(1), .triple(19), .single(3), .miss])
    ScrollView {
        CartographerBoard(players: PreviewData.snapshots(2), state: state).frame(maxWidth: 260)
        CartographerRow(player: PreviewData.snapshots(2)[0], state: state, index: 0, isActive: true)
        CartographerRow(player: PreviewData.snapshots(2)[1], state: state, index: 1, isActive: false)
    }
    .padding()
}
