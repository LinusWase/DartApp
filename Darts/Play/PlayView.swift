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
    @Query(filter: #Predicate<Tournament> { $0.completedAt == nil }, sort: \Tournament.createdAt, order: .reverse)
    private var activeTournaments: [Tournament]

    private static var lastCompletedDescriptor: FetchDescriptor<Game> {
        var descriptor = FetchDescriptor<Game>(predicate: #Predicate { $0.statusRaw == completedRaw },
                                               sortBy: [SortDescriptor(\.updatedAt, order: .reverse)])
        descriptor.fetchLimit = 1
        return descriptor
    }

    @State private var path: [PlayRoute] = []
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
                    let isTraining = game.mode?.isTraining == true
                    Section(isTraining ? "Again" : "Rematch") {
                        Button { rematch(game) } label: {
                            RematchRow(game: game, players: rematchPlayers)
                        }
                        .tint(.primary)
                        .accessibilityHint(isTraining ? "Starts the same training again."
                                           : "Starts the same game again. The next player starts.")
                    }
                }
                Section("New Game") {
                    ForEach(GameMode.games) { mode in
                        NavigationLink(value: PlayRoute.mode(mode)) {
                            ModeRow(title: mode.title, detail: mode.detail, systemImage: mode.systemImage)
                        }
                    }
                    NavigationLink(value: PlayRoute.random) {
                        ModeRow(title: "Random", detail: "Choose the players and the difficulty. Start shows the game.",
                                systemImage: "dice")
                    }
                }
                Section("Tournament") {
                    ForEach(activeTournaments) { tournament in
                        NavigationLink(value: PlayRoute.tournament(tournament.id)) {
                            TournamentRow(tournament: tournament, players: players)
                        }
                    }
                    NavigationLink(value: PlayRoute.newTournament) {
                        ModeRow(title: "New Tournament", detail: "Knockout for 3 to 8 players, X01 games.",
                                systemImage: "trophy")
                    }
                }
                Section("Train") {
                    ForEach(TrainingRoute.allCases, id: \.self) { route in
                        NavigationLink(value: PlayRoute.training(route)) {
                            ModeRow(title: route.title, detail: route.detail, systemImage: route.systemImage)
                        }
                    }
                }
            }
            .navigationTitle("Play")
            .navigationDestination(for: PlayRoute.self) { route in
                switch route {
                case .mode(.x01): X01SetupView { start(X01State.self, $0, $1, as: ActiveGame.x01) }
                case .mode(.cricket): CricketSetupView { start(CricketState.self, $0, $1, as: ActiveGame.cricket) }
                case .mode(.shanghai): ShanghaiSetupView { start(ShanghaiState.self, $0, $1, as: ActiveGame.shanghai) }
                case .mode(.klockan): KlockanSetupView { start(KlockanState.self, $0, $1, as: ActiveGame.klockan) }
                case .mode(.treben): TrebenSetupView { start(TrebenState.self, $0, $1, as: ActiveGame.treben) }
                case .mode(.colours): ColoursSetupView { start(ColoursState.self, $0, $1, as: ActiveGame.colours) }
                case .mode(.showdown): ShowdownSetupView { start(ShowdownState.self, $0, $1, as: ActiveGame.showdown) }
                case .mode(.checkoutClash):
                    CheckoutClashSetupView { start(CheckoutClashState.self, $0, $1, as: ActiveGame.checkoutClash) }
                case .mode(.cartographer):
                    CartographerSetupView { start(CartographerState.self, $0, $1, as: ActiveGame.cartographer) }
                case .mode(.heist): HeistSetupView { start(HeistState.self, $0, $1, as: ActiveGame.heist) }
                case .mode(.doubleOrNothing):
                    DoubleOrNothingSetupView { start(DoubleOrNothingState.self, $0, $1, as: ActiveGame.doubleOrNothing) }
                case .random: RandomGameSetupView(onStart: start)
                case .mode(.drill), .training(.daily):
                    DailyChallengeSetupView { start(DrillState.self, $0, [$1], as: ActiveGame.drill) }
                case .training(.targetPractice):
                    TargetPracticeSetupView { start(DrillState.self, $0, [$1], as: ActiveGame.drill) }
                case .training(.threeDart):
                    ThreeDartSetupView { start(DrillState.self, $0, [$1], as: ActiveGame.drill) }
                case .mode(.checkoutTrainer), .training(.checkoutTrainer):
                    CheckoutTrainerSetupView { start(CheckoutTrainerState.self, $0, [$1], as: ActiveGame.checkoutTrainer) }
                case .mode(.scoringDrill), .training(.beatAverage):
                    BeatAverageSetupView { start(ScoringDrillState.self, $0, [$1], as: ActiveGame.scoringDrill) }
                case .training(.history): TrainingHistoryView()
                case .newTournament:
                    TournamentSetupView { name, config, seeds in createTournament(name: name, config: config, seeds: seeds) }
                case .tournament(let id):
                    if let tournament = activeTournaments.first(where: { $0.id == id }) ?? fetchTournament(id) {
                        TournamentView(tournament: tournament, onOpenGame: open)
                    } else {
                        ContentUnavailableView("Tournament Deleted", systemImage: "trophy",
                                               description: Text("This tournament is no longer on the iPhone."))
                    }
                }
            }
        }
        .sheet(isPresented: $showNewPlayer) { PlayerEditorView(player: nil) }
        // A tournament deleted in History, or by a Replace All import, closes its screen.
        .onChange(of: activeTournaments.map(\.id)) {
            path.removeAll { route in
                if case .tournament(let id) = route { fetchTournament(id) == nil } else { false }
            }
        }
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

    /// Starts a game that the Random mode drew.
    private func start(_ game: RandomGame, _ playerIDs: [UUID]) {
        switch game {
        case .x01(let config): start(X01State.self, config, playerIDs, as: ActiveGame.x01)
        case .cricket(let config): start(CricketState.self, config, playerIDs, as: ActiveGame.cricket)
        case .shanghai(let config): start(ShanghaiState.self, config, playerIDs, as: ActiveGame.shanghai)
        case .klockan(let config): start(KlockanState.self, config, playerIDs, as: ActiveGame.klockan)
        case .treben(let config): start(TrebenState.self, config, playerIDs, as: ActiveGame.treben)
        case .colours(let config): start(ColoursState.self, config, playerIDs, as: ActiveGame.colours)
        case .showdown(let config): start(ShowdownState.self, config, playerIDs, as: ActiveGame.showdown)
        case .checkoutClash(let config): start(CheckoutClashState.self, config, playerIDs, as: ActiveGame.checkoutClash)
        case .cartographer(let config): start(CartographerState.self, config, playerIDs, as: ActiveGame.cartographer)
        case .heist(let config): start(HeistState.self, config, playerIDs, as: ActiveGame.heist)
        case .doubleOrNothing(let config):
            start(DoubleOrNothingState.self, config, playerIDs, as: ActiveGame.doubleOrNothing)
        }
    }

    /// The players of a rematch in the new throw order, or `nil` if a player is archived or deleted.
    private func rematchPlayers(for game: Game) -> [PlayerSnapshot]? {
        let byID = Dictionary(players.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        guard game.tournamentID == nil else { return nil }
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

    private func createTournament(name: String, config: TournamentConfig, seeds: [UUID]) {
        do {
            let tournament = try TournamentService.create(name: name, config: config, seeds: seeds, context: context)
            path = [.tournament(tournament.id)]
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    /// A completed tournament is not in `activeTournaments`, but its screen stays open after the final.
    private func fetchTournament(_ id: UUID) -> Tournament? {
        try? context.fetch(FetchDescriptor<Tournament>(predicate: #Predicate { $0.id == id })).first
    }

    private func open(_ game: Game) {
        do {
            activeGame = try ActiveGame(game: game, context: context)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// A screen in the Play stack: the setup of a game mode, or a screen of the Train section.
enum PlayRoute: Hashable {
    case mode(GameMode)
    case training(TrainingRoute)
    case newTournament
    case tournament(UUID)
    /// The Random mode: a drawn game of one mode.
    case random
}

private struct ModeRow: View {
    let title: String
    let detail: String
    let systemImage: String

    @ScaledMetric(relativeTo: .title2) private var iconWidth: CGFloat = 36

    var body: some View {
        // An HStack keeps the text beside the icon also at the large accessibility text sizes.
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: systemImage)
                .font(.title2)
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

    /// The title of the game that starts: a daily challenge again is the challenge of today.
    private var title: String { ActiveGame.againConfig(of: game)?.summary ?? game.summaryTitle }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "arrow.clockwise.circle.fill").font(.title).foregroundStyle(Color.accentColor)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(.primary).lineLimit(2)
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
        .accessibilityLabel((game.mode?.isTraining == true ? "Again, " : "Rematch, ") + "\(title), "
                            + players.map(\.name).formatted(.list(type: .and)))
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
