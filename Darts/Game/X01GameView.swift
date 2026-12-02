import DartsCore
import SwiftUI

/// The X01 game: scoreboard rows, checkout banner and result screen in the shared game shell.
struct X01GameView: View {
    let session: GameSession<X01State>
    let onClose: () -> Void

    var body: some View {
        GameScreen(session: session, title: session.config.summary, progress: progressText, onClose: onClose) {
            scoreboard
        } accessory: {
            if let hint = CheckoutHint(state: session.state) {
                CheckoutBanner(playerName: session.players[session.state.currentPlayerIndex].name, hint: hint)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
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
                LazyVStack(spacing: 8) {
                    if let text = LegWonBanner.text(for: session.state, players: session.players) {
                        LegWonBanner(text: text)
                            .transition(.move(edge: .top).combined(with: .opacity))
                    }
                    ForEach(session.players.indices, id: \.self) { index in
                        X01ScoreboardRow(player: session.players[index], index: index, state: session.state)
                            .id(index)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .animation(.snappy(duration: 0.2), value: session.state.currentPlayerIndex)
                .animation(.snappy(duration: 0.25), value: LegWonBanner.text(for: session.state, players: session.players))
            }
            .onChange(of: session.state.currentPlayerIndex) { _, newValue in
                withAnimation(.snappy(duration: 0.2)) { proxy.scrollTo(newValue, anchor: .center) }
            }
        }
    }
}

#Preview {
    X01GameView(session: PreviewData.x01Game(), onClose: {})
}
