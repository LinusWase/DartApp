import DartsCore
import SwiftUI
import UIKit

/// The full-screen shell of a game of any mode: header, board, input pad, result screen,
/// leave and discard, keep-awake, haptics and VoiceOver announcements.
struct GameScreen<State: DartGame, Board: View, Accessory: View, Result: View>: View {
    @Bindable var session: GameSession<State>
    let title: String
    let progress: String
    var highlightedNumbers: Set<Int> = []
    /// The bust text for a player, for example "Anna back to 101". X01 only.
    var bustText: ((Int) -> String)?
    /// The text of a `.claimed` event for the player who threw, for example "Anna claims 20".
    var claimText: ((Int) -> String)?
    /// The announcement at the end of the game, in place of "Anna wins." (The Heist: the result of the team).
    var gameOverText: (() -> String)?
    /// A message that stays until the state changes, for example "Leg to Anna · 81 checkout".
    var persistentMessage: String?
    /// The style of `persistentMessage`, for example `.bust` for a number that the player did not finish.
    var persistentStyle: GameMessage.Style = .info
    let onClose: () -> Void
    @ViewBuilder let board: () -> Board
    /// The view above the input pad, for example the checkout banner.
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let result: () -> Result

    @AppStorage(SettingsKeys.hapticsEnabled) private var hapticsEnabled = true
    @SwiftUI.State private var showExitDialog = false
    @SwiftUI.State private var showDiscardConfirmation = false
    @SwiftUI.State private var showLeavePlayOn = false
    @SwiftUI.State private var modifier = InputPadView.Modifier.single
    /// The short message after a bust, an undo or a turn change. It goes away after a moment.
    @SwiftUI.State private var message: GameMessage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.startRematch) private var startRematch

    var body: some View {
        VStack(spacing: 0) {
            header
            if session.showsResult {
                result()
                    .environment(\.rematchCurrentGame, session.canRematch
                                 ? startRematch.map { start in EnvironmentAction { start(session.game) } } : nil)
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else {
                board()
                    // Room for the message capsule, so that it never hides the last row of a board.
                    .contentMargins(.bottom, 56, for: .scrollContent)
                    .frame(maxHeight: .infinity)
                    // The message floats over the bottom of the board, so that nothing moves.
                    .overlay(alignment: .bottom) {
                        if let shown = message ?? persistentMessage.map({ GameMessage(id: -1, text: $0, style: persistentStyle) }) {
                            GameMessageView(message: shown)
                                .padding(.horizontal, 12)
                                .padding(.bottom, 6)
                                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                                .id(shown.id)
                        }
                    }
                    .animation(reduceMotion ? .easeInOut(duration: 0.15) : .snappy(duration: 0.25), value: message)
                    .animation(.easeInOut(duration: 0.2), value: persistentMessage)
                VStack(spacing: 8) {
                    accessory()
                        .environment(\.padModifier, modifier)
                    InputPadView(modifier: $modifier, canUndo: session.canUndo, highlightedNumbers: highlightedNumbers,
                                 onDart: session.throwDart, onUndo: session.undo, onUndoVisit: session.undoVisit)
                }
                .padding(.horizontal, 8)
                .padding(.top, 8)
                .padding(.bottom, 4)
                .background(.bar)
                .animation(reduceMotion ? nil : .snappy(duration: 0.2), value: session.state.dartCount)
            }
        }
        // The pad has fixed key sizes. Above this size, the scoreboard would show only one player.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .animation(.snappy(duration: 0.25), value: session.showsResult)
        .keepScreenAwake()
        .sensoryFeedback(trigger: session.feedback) { _, new in
            guard hapticsEnabled else { return nil }
            return switch new.kind {
            case .dart, .undo: .impact(weight: .light)
            case .bust, .lifeLost, .knockedOut: .error
            case .attemptFailed: .warning
            case .pointScored, .claimed: .impact(weight: .medium)
            case .legWon, .setWon, .playerFinished, .placed: .success
            // A game that ends without a winner (the alarm in The Heist) is a loss.
            case .matchWon: session.state.winnerIndices.isEmpty ? .error : .success
            }
        }
        .onChange(of: session.feedback) { _, new in
            message = makeMessage(for: new)
            announce(new)
        }
        .task(id: message) {
            // Hide the message after a moment. A newer message cancels this task.
            guard let current = message else { return }
            try? await Task.sleep(for: .seconds(current.style == .info ? 1.6 : 2.5))
            if message == current { message = nil }
        }
        .confirmationDialog("Leave the game?", isPresented: $showExitDialog, titleVisibility: .visible) {
            Button("Save & Exit") { onClose() }
            Button("Discard Game", role: .destructive) { showDiscardConfirmation = true }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("A saved game stays in progress. You can resume it from the Play tab.")
        }
        .confirmationDialog("Stop playing for places?", isPresented: $showLeavePlayOn, titleVisibility: .visible) {
            Button("End Game", role: .destructive) { onClose() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The game is completed. The places so far are saved, but you cannot continue the play on later.")
        }
        .alert("Discard this \(session.game.shortTitle) game?", isPresented: $showDiscardConfirmation) {
            Button("Discard Game", role: .destructive) {
                if session.discard() { onClose() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(session.dartCount == 1 ? "1 dart will be lost. You cannot undo this."
                 : "\(session.dartCount) darts will be lost. You cannot undo this.")
        }
        .alert("Save Error", isPresented: Binding(presenting: $session.errorMessage)) {
            Button("OK") {}
        } message: {
            Text(session.errorMessage ?? "")
        }
    }

    /// True for a training mode: one player, no winner text.
    private var isTraining: Bool { TrainingModes.ids.contains(State.modeID) }

    /// True if the turn moved to another player with the last dart.
    private func turnChanged(_ feedback: GameFeedback) -> Bool {
        !session.state.isOver && session.state.currentPlayerIndex != feedback.playerIndex
    }

    /// The short message for a change: bust, undo, or the next player.
    private func makeMessage(for feedback: GameFeedback) -> GameMessage? {
        let next = session.players[session.state.currentPlayerIndex].name
        let thrower = session.players[feedback.playerIndex].name
        let id = feedback.id
        switch feedback.kind {
        case .bust:
            let detail = bustText?(feedback.playerIndex) ?? thrower
            let nextText = turnChanged(feedback) ? " · Next: \(next)" : ""
            return GameMessage(id: id, text: "Bust – \(detail)" + nextText, style: .bust)
        case .undo:
            if feedback.undoneBank { return GameMessage(id: id, text: "Undid Bank · \(thrower)", style: .undo) }
            guard !feedback.undone.isEmpty else { return nil }
            let darts = feedback.undone.map(\.label).joined(separator: ", ")
            let text = feedback.undone.count == 1 ? "Undid \(darts)" : "Undid visit: \(darts)"
            return GameMessage(id: id, text: "\(text) · \(thrower)", style: .undo)
        case .dart:
            return turnChanged(feedback) ? GameMessage(id: id, text: "Next: \(next)", style: .info) : nil
        case .playerFinished:
            return GameMessage(id: id, text: "\(thrower) finished · Next: \(next)", style: .info)
        case .lifeLost:
            return GameMessage(id: id, text: "\(thrower) loses a life · Next: \(next)", style: .lifeLost)
        case .knockedOut:
            return GameMessage(id: id, text: "\(thrower) is out · Next: \(next)", style: .lifeLost)
        case .pointScored:
            return GameMessage(id: id, text: "\(thrower) takes the hill · Next: \(next)", style: .hill)
        case .claimed:
            let nextText = turnChanged(feedback) ? " · Next: \(next)" : ""
            return GameMessage(id: id, text: (claimText?(feedback.playerIndex) ?? thrower) + nextText, style: .claim)
        case .legWon, .setWon, .placed, .matchWon, .attemptFailed:
            // The leg-won message, the persistent message of the training screen and the result screen show these.
            return nil
        }
    }

    /// Tells VoiceOver users about the important events.
    private func announce(_ feedback: GameFeedback) {
        let next = session.players[session.state.currentPlayerIndex].name
        let thrower = session.players[feedback.playerIndex].name
        let bustDetail: String? = bustText?(feedback.playerIndex)
        let text: String? = switch feedback.kind {
        case .playerFinished: "\(thrower) finished. The round continues. \(next) to throw."
        case .bust: "Bust. " + (bustDetail.map { "\($0). " } ?? "") + "\(next) to throw."
        case .lifeLost: "\(thrower) loses a life. \(next) to throw."
        case .knockedOut: "\(thrower) is out. \(next) to throw."
        case .attemptFailed: "Not finished. Next number."
        case .pointScored: "\(thrower) takes the hill and wins a point. \(next) to throw."
        case .claimed: (claimText?(feedback.playerIndex) ?? thrower) + "." + (turnChanged(feedback) ? " \(next) to throw." : "")
        case .legWon: isTraining ? "Finished. Next number." : "Leg won. \(next) starts the next leg."
        case .setWon: "Set won. \(next) starts the next set."
        case .matchWon: gameOverText?() ?? (isTraining ? "Training complete." : session.state.winnerIndices.count > 1
            ? "Draw. \(session.winnerNames) share the win."
            : "\(session.winnerNames) wins.")
        case .placed: session.lastPlacementText
        case .undo: feedback.undoneBank ? "Undid bank, \(thrower)." : feedback.undone.isEmpty ? nil
            : "Undid \(feedback.undone.map(\.spokenName).formatted(.list(type: .and))), \(thrower)."
        case .dart: turnChanged(feedback) ? "\(next) to throw." : nil
        }
        if let text { AccessibilityNotification.Announcement(text).post() }
    }

    private var header: some View {
        HStack {
            Button {
                if !session.state.isFinished || session.state.isOver || session.showsResult {
                    if session.state.isFinished { onClose() } else { showExitDialog = true }
                } else {
                    showLeavePlayOn = true
                }
            } label: {
                Image(systemName: "xmark")
                    .font(.headline)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Leave game")
            Spacer()
            VStack(spacing: 0) {
                // At large text a long title (for example "501 · Double Out · First to 3 Sets") takes 2 lines.
                Text(title).font(.subheadline.weight(.semibold))
                    .lineLimit(2).minimumScaleFactor(0.8).multilineTextAlignment(.center)
                Text(progress).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            Spacer()
            // More actions. A menu needs 2 taps, so that a slip does not undo a visit.
            Menu {
                Button("Undo Last Visit", systemImage: "arrow.uturn.backward.circle", action: session.undoVisit)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.headline)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .disabled(!session.canUndo || session.showsResult)
            .accessibilityLabel("More")
        }
        .padding(.horizontal, 8)
    }
}

/// A short message on the game screen.
struct GameMessage: Equatable {
    enum Style { case info, bust, lifeLost, hill, claim, undo }
    var id: Int
    var text: String
    var style: Style
}

/// The capsule of a game message. Text, colour and icon together, never colour alone.
struct GameMessageView: View {
    let message: GameMessage

    var body: some View {
        Label(message.text, systemImage: icon)
            .font(.headline)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            // Black on yellow for the hill: white text has too little contrast on yellow.
            .foregroundStyle(message.style == .hill ? Color.black
                             : message.style == .bust || message.style == .lifeLost || message.style == .claim
                             ? Color.white : Color.primary)
            .background(background, in: Capsule())
            .shadow(color: .black.opacity(0.15), radius: 6, y: 2)
            // VoiceOver gets an announcement for the short messages. The leg-won message stays, so it is readable.
            .accessibilityHidden(message.id != -1)
    }

    private var icon: String {
        switch message.style {
        case .info: message.id == -1 ? "flag.checkered" : "arrow.right.circle.fill"
        case .bust: "xmark.octagon.fill"
        case .lifeLost: "heart.slash.fill"
        case .hill: "crown.fill"
        case .claim: "flag.fill"
        case .undo: "arrow.uturn.backward"
        }
    }

    private var background: AnyShapeStyle {
        switch message.style {
        case .info: AnyShapeStyle(.regularMaterial)
        case .bust, .lifeLost: AnyShapeStyle(Color.red)
        case .hill: AnyShapeStyle(Color.yellow)
        // `AccentColor` is dark enough for white text (CLAUDE.md "Colours").
        case .claim: AnyShapeStyle(Color.accentColor)
        case .undo: AnyShapeStyle(.regularMaterial)
        }
    }
}

/// The common frame of a result screen: winners, a table, and the Done and Undo buttons.
struct ResultScaffold<Table: View>: View {
    /// The players of each place, in sequence. The first entry holds the winners.
    let placements: [[PlayerSnapshot]]
    let subtitle: String
    /// For example "Shanghai!" for a special win.
    var badge: String?
    /// The headline in place of "Anna wins" (The Heist: the result of the team).
    var headline: String?
    /// The symbol above the headline.
    var systemImage = "trophy.fill"
    /// The colour of the symbol.
    var symbolColour = Color.yellow
    /// The place that the remaining players can play for next, or `nil` when the game is over.
    var nextPlace: Int?
    var onContinue: () -> Void = {}
    let onUndo: () -> Void
    let onDone: () -> Void
    @ViewBuilder let table: () -> Table

    @Environment(\.rematchCurrentGame) private var rematch

    private var winners: [PlayerSnapshot] { placements.first ?? [] }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    Image(systemName: systemImage)
                        .font(.system(size: 44))
                        .foregroundStyle(symbolColour.gradient)
                    HStack(spacing: -8) {
                        ForEach(winners) { PlayerAvatarView(player: $0, size: 56) }
                    }
                    Text(headline ?? winnerHeadline)
                        .font(.largeTitle.bold())
                        .multilineTextAlignment(.center)
                    if let badge {
                        Text(badge).font(.title3.weight(.heavy)).foregroundStyle(Color.accentColor)
                    }
                    Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)

                if placements.count > 1 {
                    PlacesList(placements: placements)
                }

                table()
                    .padding()
                    .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .padding()
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                if let nextPlace {
                    Button(action: onContinue) {
                        Text("Continue for \(ordinal(nextPlace)) Place").font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    HStack(spacing: 12) {
                        if let rematch {
                            Button { rematch(()) } label: {
                                Label("Rematch", systemImage: "arrow.clockwise").frame(maxWidth: .infinity, minHeight: 44)
                            }
                            .buttonStyle(.bordered)
                        }
                        Button(action: onDone) {
                            Text("End Game").frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                    }
                } else if let rematch {
                    HStack(spacing: 12) {
                        Button(action: onDone) {
                            Text("Done").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.bordered)
                        Button { rematch(()) } label: {
                            Label("Rematch", systemImage: "arrow.clockwise").font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 44)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } else {
                    Button(action: onDone) {
                        Text("Done").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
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

    private var winnerHeadline: String {
        let names = winners.map(\.name).formatted(.list(type: .and))
        return winners.count > 1 ? "Draw: \(names)" : "\(names) wins"
    }
}

/// "1st", "2nd", "3rd", ... in English.
func ordinal(_ number: Int) -> String {
    let formatter = NumberFormatter()
    formatter.numberStyle = .ordinal
    formatter.locale = Locale(identifier: "en_US")
    return formatter.string(from: NSNumber(value: number)) ?? "\(number)"
}

/// The places of a game: "1st Anna", "2nd Erik and Sara", ...
struct PlacesList: View {
    let placements: [[PlayerSnapshot]]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 10) {
                    Text(ordinal(row.place)).font(.headline.monospacedDigit()).frame(width: 44, alignment: .leading)
                    HStack(spacing: -6) {
                        ForEach(row.players) { PlayerAvatarView(player: $0, size: 26) }
                    }
                    Text(row.players.map(\.name).formatted(.list(type: .and))).lineLimit(1)
                    Spacer()
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding()
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var rows: [(place: Int, players: [PlayerSnapshot])] {
        var place = 1
        return placements.map { group in
            defer { place += group.count }
            return (place, group)
        }
    }
}

/// A small badge with the place of a player who has finished, for example "1st".
struct PlaceBadge: View {
    let place: Int

    var body: some View {
        Text(ordinal(place))
            .font(.caption.weight(.bold))
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(Color.yellow.opacity(0.3), in: Capsule())
            .accessibilityLabel("\(ordinal(place)) place")
    }
}

/// The current visit of the active player: name, three dart slots, the DOUBLE or TRIPLE label and a result text.
/// The modes without a per-player visit display (Cricket, Shanghai, Klockan) show it above the pad.
struct VisitStrip: View {
    let player: PlayerSnapshot
    let visit: Visit
    /// For example "+12" or "4 marks".
    let resultText: String
    /// For each dart, true when it hit the target (Klockan).
    var hits: [Bool] = []

    @Environment(\.padModifier) private var modifier

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                PlayerAvatarView(player: player, size: 32)
                Text(player.name).font(.title2.weight(.bold)).lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
            }
            VisitSlots(visit: visit, modifier: modifier, total: resultText, hits: hits)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Color.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name) throws. "
            + (visit.count == 0 ? "No darts yet." : spokenDarts(visit, hits: hits) + ". " + resultText)
            + (modifier.title.map { ", \($0) on" } ?? ""))
    }
}

/// The darts of a visit for VoiceOver, with "hit" or "miss" when `hits` is known: "5, miss, 6, hit".
/// A miss or a bounce-out gets no extra word.
func spokenDarts(_ visit: Visit, hits: [Bool] = []) -> String {
    visit.segments.enumerated().map { index, segment in
        guard hits.indices.contains(index), segment.score > 0 else { return segment.spokenName }
        return segment.spokenName + (hits[index] ? ", hit" : ", miss")
    }
    .joined(separator: ", ")
}

/// Keeps the screen on while the view shows and the app is active.
private struct KeepScreenAwake: ViewModifier {
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        content
            .onAppear { UIApplication.shared.isIdleTimerDisabled = true }
            .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
            .onChange(of: scenePhase) { _, phase in
                UIApplication.shared.isIdleTimerDisabled = phase == .active
            }
    }
}

extension View {
    func keepScreenAwake() -> some View { modifier(KeepScreenAwake()) }
}

/// Shows a loaded game of any mode.
struct ActiveGameView: View {
    let game: ActiveGame
    let onClose: () -> Void

    var body: some View {
        switch game {
        case .x01(let session): X01GameView(session: session, onClose: onClose)
        case .cricket(let session): CricketGameView(session: session, onClose: onClose)
        case .shanghai(let session): ShanghaiGameView(session: session, onClose: onClose)
        case .klockan(let session): KlockanGameView(session: session, onClose: onClose)
        case .treben(let session): TrebenGameView(session: session, onClose: onClose)
        case .colours(let session): ColoursGameView(session: session, onClose: onClose)
        case .showdown(let session): ShowdownGameView(session: session, onClose: onClose)
        case .checkoutClash(let session): CheckoutClashGameView(session: session, onClose: onClose)
        case .cartographer(let session): CartographerGameView(session: session, onClose: onClose)
        case .heist(let session): HeistGameView(session: session, onClose: onClose)
        case .doubleOrNothing(let session): DoubleOrNothingGameView(session: session, onClose: onClose)
        case .drill(let session): DrillGameView(session: session, onClose: onClose)
        case .checkoutTrainer(let session): CheckoutTrainerGameView(session: session, onClose: onClose)
        case .scoringDrill(let session): ScoringDrillGameView(session: session, onClose: onClose)
        }
    }
}
