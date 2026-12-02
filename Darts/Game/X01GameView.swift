import DartsCore
import SwiftUI

/// The X01 game: scoreboard rows, the panel of the active player and the result screen in the shared game shell.
struct X01GameView: View {
    let session: GameSession<X01State>
    let onClose: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GameScreen(session: session, title: session.config.summary, progress: progressText,
                   bustText: { "\(session.players[$0].name) back to \(session.state.players[$0].remaining)" },
                   persistentMessage: LegWonBanner.text(for: session.state, players: session.players),
                   onClose: onClose) {
            scoreboard
        } accessory: {
            X01ActivePanel(player: session.players[session.state.currentPlayerIndex], state: session.state)
        } result: {
            X01ResultView(players: session.players, state: session.state, onContinue: session.continuePlaying,
                          onUndo: session.undo, onDone: onClose)
        }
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
                LazyVStack(spacing: 6) {
                    ForEach(session.players.indices, id: \.self) { index in
                        X01ScoreboardRow(player: session.players[index], index: index, state: session.state)
                            .id(index)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)
                // Room for the message capsule over the bottom of the board.
                .padding(.bottom, 56)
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
}
