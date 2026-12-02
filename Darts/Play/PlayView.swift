import DartsCore
import SwiftData
import SwiftUI

private let inProgressRaw = GameStatus.inProgress.rawValue
private let completedRaw = GameStatus.completed.rawValue

/// The Play tab: resume cards for games in progress, then the game modes.
struct PlayView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Game> { $0.statusRaw == inProgressRaw }, sort: \Game.updatedAt, order: .reverse)
    private var inProgress: [Game]
    @Query private var players: [Player]
    /// The last completed game, for the Rematch card. Only one game is fetched.
    @Query(PlayView.lastCompletedDescriptor) private var lastCompleted: [Game]

    private static var lastCompletedDescriptor: FetchDescriptor<Game> {
        var descriptor = FetchDescriptor<Game>(predicate: #Predicate { $0.statusRaw == completedRaw },
                                               sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        descriptor.fetchLimit = 1
        return descriptor
    }

    @State private var path: [GameMode] = []
    @State private var activeGame: ActiveGame?
    @State private var errorMessage: String?
    @State private var showNewPlayer = false

    var body: some View {
        NavigationStack(path: $path) {
            List {
                if players.isEmpty {
                    Section {
                        VStack(alignment: .leading, spacing: 8) {
                            Label("Add the players first", systemImage: "person.2.badge.plus")
                                .font(.headline)
                            Text("Add the players of your group. Then choose a game below.")
                                .font(.subheadline).foregroundStyle(.secondary)
                            Button("Add Player") { showNewPlayer = true }
                                .buttonStyle(.borderedProminent)
                                .padding(.top, 4)
                        }
                        .padding(.vertical, 6)
                    }
                }
                if !inProgress.isEmpty {
                    Section("Resume") {
                        ForEach(inProgress) { game in
                            Button { open(game) } label: {
                                ResumeGameRow(game: game, players: snapshots(for: game))
                            }
                            .tint(.primary)
                            .accessibilityHint("Resumes the game")
                        }
                    }
                }
                if let game = lastCompleted.first, let rematchPlayers = rematchPlayers(for: game) {
                    Section("Rematch") {
                        Button { rematch(game) } label: {
                            RematchRow(game: game, players: rematchPlayers)
                        }
                        .tint(.primary)
                        .accessibilityHint("Starts the same game again. The next player starts.")
                    }
                }
                Section("New Game") {
                    ForEach(GameMode.allCases) { mode in
                        NavigationLink(value: mode) {
                            ModeRow(title: mode.title, detail: mode.detail, systemImage: mode.systemImage)
                        }
                    }
                }
            }
            .navigationTitle("Play")
            .navigationDestination(for: GameMode.self) { mode in
                switch mode {
                case .x01: X01SetupView { start(X01State.self, $0, $1, as: ActiveGame.x01) }
                case .cricket: CricketSetupView { start(CricketState.self, $0, $1, as: ActiveGame.cricket) }
                case .shanghai: ShanghaiSetupView { start(ShanghaiState.self, $0, $1, as: ActiveGame.shanghai) }
                case .klockan: KlockanSetupView { start(KlockanState.self, $0, $1, as: ActiveGame.klockan) }
                case .treben: TrebenSetupView { start(TrebenState.self, $0, $1, as: ActiveGame.treben) }
                }
            }
        }
        .sheet(isPresented: $showNewPlayer) { PlayerEditorView(player: nil) }
        .fullScreenCover(item: $activeGame) { game in
            ActiveGameView(game: game) { activeGame = nil }
                .environment(\.startRematch, EnvironmentAction(rematch))
        }
        .alert("Cannot Open Game", isPresented: Binding(presenting: $errorMessage)) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func snapshots(for game: Game) -> [PlayerSnapshot] {
        let byID = Dictionary(players.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        return game.playerIDs.map { id in byID[id].map(PlayerSnapshot.init) ?? .unknown(id: id) }
    }

    private func start<G: DartGame>(_: G.Type, _ config: G.Config, _ playerIDs: [UUID],
                                    as wrap: (GameSession<G>) -> ActiveGame) {
        do {
            let session = try GameSession<G>.start(config: config, playerIDs: playerIDs, context: context)
            path = []
            activeGame = wrap(session)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// The players of a rematch in the new throw order, or `nil` if a player is archived or deleted.
    private func rematchPlayers(for game: Game) -> [PlayerSnapshot]? {
        let byID = Dictionary(players.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let ids = game.playerIDs
        let rotated = Array(ids.dropFirst()) + Array(ids.prefix(1))
        let found = rotated.compactMap { byID[$0] }
        guard found.count == rotated.count, !found.contains(where: \.isArchived) else { return nil }
        return found.map(PlayerSnapshot.init)
    }

    private func rematch(_ game: Game) {
        do {
            path = []
            activeGame = try ActiveGame.rematch(of: game, context: context)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func open(_ game: Game) {
        do {
            activeGame = try ActiveGame(game: game, context: context)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct ModeRow: View {
    let title: String
    let detail: String
    let systemImage: String

    @ScaledMetric(relativeTo: .headline) private var iconWidth: CGFloat = 28

    var body: some View {
        // An HStack keeps the text beside the icon also at the large accessibility text sizes.
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: systemImage)
                .foregroundStyle(Color.accentColor)
                .frame(width: iconWidth)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

/// The Rematch card: the last completed game again, with the next player first.
private struct RematchRow: View {
    let game: Game
    /// The players in the new throw order.
    let players: [PlayerSnapshot]

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.clockwise.circle.fill").font(.title).foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(game.summaryTitle).font(.headline).foregroundStyle(.primary).lineLimit(1)
                Text(players.map(\.name).formatted(.list(type: .and)))
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                if let first = players.first, players.count > 1 {
                    Text("\(first.name) starts").font(.caption).foregroundStyle(.secondary)
                }
            }
            Spacer()
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Rematch, \(game.summaryTitle), " + players.map(\.name).formatted(.list(type: .and)))
    }
}

/// A card for a game in progress.
struct ResumeGameRow: View {
    let game: Game
    let players: [PlayerSnapshot]

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: -8) {
                ForEach(players.prefix(4)) { player in
                    PlayerAvatarView(player: player, size: 30)
                        .overlay(Circle().stroke(Color(.systemBackground), lineWidth: 2))
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(.primary)
                Text(players.map(\.name).formatted(.list(type: .and)))
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                Text(game.updatedAt, format: .relative(presentation: .named))
                    .font(.caption).foregroundStyle(.tertiary)
            }
            Spacer()
            Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(Color.accentColor)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var title: String { game.summaryTitle }
}

#Preview {
    PlayView()
        .modelContainer(PreviewData.container)
        .environment(StatsStore())
}
