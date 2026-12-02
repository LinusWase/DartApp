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
    let onClose: () -> Void
    @ViewBuilder let board: () -> Board
    /// The view above the input pad, for example the checkout banner.
    @ViewBuilder let accessory: () -> Accessory
    @ViewBuilder let result: () -> Result

    @AppStorage(SettingsKeys.hapticsEnabled) private var hapticsEnabled = true
    @SwiftUI.State private var showExitDialog = false
    @SwiftUI.State private var showDiscardConfirmation = false
    @SwiftUI.State private var showLeavePlayOn = false

    var body: some View {
        VStack(spacing: 0) {
            header
            if session.showsResult {
                result()
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else {
                board()
                VStack(spacing: 8) {
                    accessory()
                    InputPadView(canUndo: session.canUndo, highlightedNumbers: highlightedNumbers,
                                 onDart: session.throwDart, onUndo: session.undo)
                }
                .padding(.horizontal, 8)
                .padding(.top, 8)
                .padding(.bottom, 4)
                .background(.bar)
                .animation(.snappy(duration: 0.2), value: session.state.dartCount)
            }
        }
        .animation(.snappy(duration: 0.25), value: session.showsResult)
        .keepScreenAwake()
        .sensoryFeedback(trigger: session.feedback) { _, new in
            guard hapticsEnabled else { return nil }
            return switch new.kind {
            case .dart, .undo: .impact(weight: .light)
            case .bust: .error
            case .legWon, .setWon, .playerFinished, .placed: .success
            case .matchWon: .impact(weight: .heavy, intensity: 1)
            }
        }
        .onChange(of: session.feedback) { _, new in
            announce(new.kind)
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
        .alert("Discard this game?", isPresented: $showDiscardConfirmation) {
            Button("Discard", role: .destructive) {
                if session.discard() { onClose() }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The game and all its darts will be deleted. You cannot undo this.")
        }
        .alert("Save Error", isPresented: Binding(presenting: $session.errorMessage)) {
            Button("OK") {}
        } message: {
            Text(session.errorMessage ?? "")
        }
    }

    /// Tells VoiceOver users about the important events.
    private func announce(_ kind: GameFeedback.Kind) {
        let next = session.players[session.state.currentPlayerIndex].name
        let thrower = session.players[session.feedback.playerIndex].name
        let text: String? = switch kind {
        case .playerFinished: "\(thrower) finished. The round continues. \(next) to throw."
        case .bust: "Bust. \(next) to throw."
        case .legWon: "Leg won. \(next) starts the next leg."
        case .setWon: "Set won. \(next) starts the next set."
        case .matchWon: session.state.winnerIndices.count > 1
            ? "Draw. \(session.winnerNames) share the win."
            : "\(session.winnerNames) wins."
        case .placed: session.lastPlacementText
        case .dart, .undo: nil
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
                Text(title).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                Text(progress).font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 8)
    }
}

/// The common frame of a result screen: winners, a table, and the Done and Undo buttons.
struct ResultScaffold<Table: View>: View {
    /// The players of each place, in sequence. The first entry holds the winners.
    let placements: [[PlayerSnapshot]]
    let subtitle: String
    /// For example "Shanghai!" for a special win.
    var badge: String?
    /// The place that the remaining players can play for next, or `nil` when the game is over.
    var nextPlace: Int?
    var onContinue: () -> Void = {}
    let onUndo: () -> Void
    let onDone: () -> Void
    @ViewBuilder let table: () -> Table

    private var winners: [PlayerSnapshot] { placements.first ?? [] }

    var body: some View {
        ScrollView {
            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 44))
                        .foregroundStyle(.yellow.gradient)
                    HStack(spacing: -8) {
                        ForEach(winners) { PlayerAvatarView(player: $0, size: 56) }
                    }
                    Text(headline)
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
                        Text("Continue for \(ordinal(nextPlace)) place").font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    Button(action: onDone) {
                        Text("End Game").frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                } else {
                    Button(action: onDone) {
                        Text("Done").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                }
                Button(action: onUndo) {
                    Label("Undo Last Dart", systemImage: "arrow.uturn.backward")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(.red)
            }
            .padding()
            .background(.bar)
        }
    }

    private var headline: String {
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

/// The current visit of the active player: name, three dart slots and a result text.
/// The modes without a per-player visit display (Cricket, Shanghai, Klockan) show it above the pad.
struct VisitStrip: View {
    let player: PlayerSnapshot
    let visit: Visit
    /// For example "+12" or "4 marks".
    let resultText: String

    var body: some View {
        HStack(spacing: 10) {
            PlayerAvatarView(player: player, size: 28)
            Text(player.name).font(.headline).lineLimit(1)
            Spacer(minLength: 4)
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { slot in
                    Text(visit[slot]?.label ?? "–")
                        .font(.subheadline.weight(.semibold)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(width: 44, height: 28)
                        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }
            }
            Text(resultText)
                .font(.subheadline.weight(.bold)).monospacedDigit()
                .frame(minWidth: 56, alignment: .trailing)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name) throws. "
            + (visit.count == 0 ? "No darts yet." : visit.segments.map(\.spokenName).joined(separator: ", ")
                + ". " + resultText))
    }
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
        }
    }
}
