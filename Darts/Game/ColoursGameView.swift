import DartsCore
import SwiftUI

/// The Colours game: the colour of the round above the pad, a score grid with one row for each round,
/// and the result screen.
struct ColoursGameView: View {
    let session: GameSession<ColoursState>
    let onClose: () -> Void

    private var state: ColoursState { session.state }

    var body: some View {
        GameScreen(session: session, title: session.config.summary,
                   progress: "Round \(min(state.round, state.config.rounds - 1) + 1) of \(state.config.rounds)",
                   highlightedNumbers: highlighted, onClose: onClose) {
            RoundScoreBoard(players: session.players, state: state) { round in
                HStack(spacing: 4) {
                    ColourSwatch(colour: state.colours[round], size: 12)
                    Text("\(round + 1)").lineLimit(1).minimumScaleFactor(0.6)
                }
            } spokenRound: { round in
                "Round \(round + 1), \(state.colours[round].title.lowercased())"
            }
        } accessory: {
            VStack(spacing: 6) {
                ColourBanner(colour: state.colour)
                VisitStrip(player: session.players[state.currentPlayerIndex], visit: state.currentVisit,
                           resultText: "+\(state.currentVisit.points)")
            }
        } result: {
            ColoursResultView(players: session.players, state: state, onContinue: session.continuePlaying,
                              onUndo: session.undo, onDone: onClose)
        }
    }

    /// The numbers of the pad with an area of the colour. Green includes 25 (outer bull), red includes Bull.
    private var highlighted: Set<Int> {
        var numbers = Set(ColoursState.numbers(with: state.colour))
        if state.colour == .green || state.colour == .red { numbers.insert(25) }
        return numbers
    }
}

extension BoardColour {
    var title: String {
        switch self {
        case .white: "White"
        case .dark: "Dark"
        case .green: "Green"
        case .red: "Red"
        }
    }

    /// Where the colour is on the board, for the banner and the rules.
    var hint: String {
        switch self {
        case .white: "Singles of the white numbers"
        case .dark: "Singles of the dark numbers"
        case .green: "Doubles and triples of the white numbers, and 25"
        case .red: "Doubles and triples of the dark numbers, and Bull"
        }
    }

    /// The colour of the board area. White and dark get an outline, so that they show on all backgrounds.
    var swatch: Color {
        switch self {
        case .white: Color(red: 0.96, green: 0.94, blue: 0.86)
        case .dark: Color(white: 0.12)
        case .green: Color(red: 0.05, green: 0.55, blue: 0.27)
        case .red: Color(red: 0.82, green: 0.11, blue: 0.11)
        }
    }
}

/// A round sample of a board colour, with an outline.
struct ColourSwatch: View {
    let colour: BoardColour
    var size: CGFloat = 22

    var body: some View {
        Circle()
            .fill(colour.swatch)
            .overlay(Circle().strokeBorder(.secondary, lineWidth: 1))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// The colour of the round: a sample, the name and where it is on the board.
struct ColourBanner: View {
    let colour: BoardColour

    var body: some View {
        HStack(spacing: 10) {
            ColourSwatch(colour: colour, size: 26)
            VStack(alignment: .leading, spacing: 0) {
                Text(colour.title).font(.headline)
                // One line that gets smaller: the banner has the same height in each round.
                Text(colour.hint).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Colour \(colour.title). \(colour.hint).")
        .contentTransition(.opacity)
        .animation(.easeInOut(duration: 0.2), value: colour)
    }
}

/// The result screen of Colours: the totals.
struct ColoursResultView: View {
    let players: [PlayerSnapshot]
    let state: ColoursState
    var onContinue: () -> Void = {}
    let onUndo: () -> Void
    let onDone: () -> Void

    var body: some View {
        ResultScaffold(placements: state.placements.map { $0.map { players[$0] } }, subtitle: state.config.summary,
                       nextPlace: state.nextPlace, onContinue: onContinue, onUndo: onUndo, onDone: onDone) {
            Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 8) {
                GridRow {
                    Text("Player").gridColumnAlignment(.leading)
                    Text("Total")
                    Text("Darts")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                Divider()
                ForEach(state.placements.flatMap { $0 }, id: \.self) { index in
                    GridRow {
                        Text(players[index].name).lineLimit(1).gridColumnAlignment(.leading)
                        Text("\(state.players[index].total)")
                        Text("\(state.players[index].darts)")
                    }
                    .font(.body.monospacedDigit())
                }
            }
        }
    }
}

#Preview {
    let state = ColoursState.replay(config: ColoursConfig(rounds: 5, seed: 7), playerCount: 2,
                                    darts: [.double(20), .single(19), .bull, .miss, .single(5), .double(19)])
    VStack {
        RoundScoreBoard(players: PreviewData.snapshots(2), state: state) { Text("\($0 + 1)") }
        ColourBanner(colour: state.colour).padding()
    }
}
