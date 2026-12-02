import DartsCore
import SwiftData
import SwiftUI

private let inProgressRaw = GameStatus.inProgress.rawValue

/// The Play tab: resume cards for games in progress, then the game modes.
struct PlayView: View {
    @Environment(\.modelContext) private var context
    @Query(filter: #Predicate<Game> { $0.statusRaw == inProgressRaw }, sort: \Game.updatedAt, order: .reverse)
    private var inProgress: [Game]
    @Query private var players: [Player]

    @State private var path: [GameMode] = []
    @State private var activeGame: ActiveGame?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack(path: $path) {
            List {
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
                }
            }
        }
        .fullScreenCover(item: $activeGame) { game in
            ActiveGameView(game: game) { activeGame = nil }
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

    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
        } icon: {
            Image(systemName: systemImage)
        }
        .padding(.vertical, 4)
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
}
