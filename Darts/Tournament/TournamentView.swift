import DartsCore
import SwiftData
import SwiftUI

/// One tournament: the champion or the next match, then the bracket round by round.
struct TournamentView: View {
    let tournament: Tournament
    /// Opens a match game on the screen that shows this view.
    let onOpenGame: (Game) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var games: [Game]
    @Query private var players: [Player]
    @State private var confirmDelete = false
    @State private var errorMessage: String?
    /// The legs won of each completed match game, by game ID, in the player order of the game.
    @State private var legsWon: [UUID: [Int]] = [:]

    init(tournament: Tournament, onOpenGame: @escaping (Game) -> Void) {
        self.tournament = tournament
        self.onOpenGame = onOpenGame
        let id: UUID? = tournament.id
        _games = Query(filter: #Predicate<Game> { $0.tournamentID == id })
    }

    var body: some View {
        let bracket = TournamentService.bracket(of: tournament, games: games)
        let config = try? tournament.decodedConfig()
        List {
            Section {
                if let champion = bracket.champion {
                    ChampionBanner(name: player(champion).name, tournament: tournament.name)
                } else if let next = bracket.playableMatches.first {
                    nextMatch(next, bracket: bracket, config: config)
                }
            } footer: {
                if let config { Text(config.summary) }
            }
            ForEach(0..<bracket.roundCount, id: \.self) { round in
                Section {
                    ForEach(0..<bracket.matchCount(round: round), id: \.self) { index in
                        let key = MatchKey(round: round, index: index)
                        MatchRow(sides: bracket.sides(of: key).map { $0.map(player) }, waiting: waitingTexts(key, bracket: bracket),
                                 winner: bracket.winner(of: key).map(player),
                                 isBye: bracket.isBye(key), score: score(of: key, bracket: bracket),
                                 isLive: game(of: key)?.status == .inProgress)
                    }
                } header: {
                    Text(bracket.title(round: round))
                } footer: {
                    if let legs = legsText(config, round: round) { Text(legs) }
                }
            }
        }
        .navigationTitle(tournament.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .destructiveAction) {
                Button("Delete Tournament", systemImage: "trash", role: .destructive) { confirmDelete = true }
                    .confirmationDialog("Delete the tournament \(tournament.name)?", isPresented: $confirmDelete,
                                        titleVisibility: .visible) {
                        Button("Delete Tournament", role: .destructive, action: delete)
                        Button("Cancel", role: .cancel) {}
                    } message: {
                        Text("The bracket and the games in progress will be deleted. The completed games stay in History. You cannot undo this.")
                    }
            }
        }
        // Only a new completed match loads the legs again, not each dart of a match in progress.
        .task(id: completedGameIDs) { await loadLegsWon() }
        .alert("Error", isPresented: Binding(presenting: $errorMessage)) {
            Button("OK") {}
        } message: {
            Text(errorMessage ?? "")
        }
    }

    @ViewBuilder
    private func nextMatch(_ key: MatchKey, bracket: Bracket, config: TournamentConfig?) -> some View {
        let names = bracket.sides(of: key).compactMap { $0 }.sorted().map { player($0).name }
        let running = game(of: key)?.status == .inProgress
        // An archived player does not play (the same rule as the rematch).
        let archived = bracket.sides(of: key).compactMap { $0 }.sorted().compactMap { side -> String? in
            let id = tournament.playerIDs[side]
            return players.first { $0.id == id && $0.isArchived }?.name
        }
        VStack(alignment: .leading, spacing: 10) {
            Text(running ? "Game in Progress" : "Next Game").font(.subheadline).foregroundStyle(.secondary)
            Text(names.joined(separator: " vs ")).font(.title3.weight(.semibold))
            Text([bracket.title(round: key.round), legsText(config, round: key.round)]
                    .compactMap { $0 }.joined(separator: " · "))
                .font(.subheadline).foregroundStyle(.secondary)
            Button {
                start(key)
            } label: {
                Text(running ? "Resume Game" : "Start Game").font(.headline).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .disabled(!archived.isEmpty)
            .accessibilityIdentifier("startMatch")
            if !archived.isEmpty {
                Text("\(archived.formatted(.list(type: .and))) \(archived.count == 1 ? "is" : "are") archived. "
                     + "Unarchive in Players to play this game.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }

    /// The text of each side without a player: "Winner of Erik vs Sara" in a later round.
    private func waitingTexts(_ key: MatchKey, bracket: Bracket) -> [String?] {
        guard key.round > 0 else { return [nil, nil] }
        return [0, 1].map { side in
            let earlier = MatchKey(round: key.round - 1, index: key.index * 2 + side)
            let names = bracket.sides(of: earlier).compactMap { $0 }.map { player($0).name }
            return names.count == 2 ? "Winner of " + names.joined(separator: " vs ") : nil
        }
    }

    /// For example "First to 2 legs", the legs target of a round.
    private func legsText(_ config: TournamentConfig?, round: Int) -> String? {
        guard let config, config.rounds.indices.contains(round) else { return nil }
        return config.rounds[round].summary(unit: "leg")
    }

    private func player(_ index: Int) -> PlayerSnapshot {
        let id = tournament.playerIDs[index]
        return players.first { $0.id == id }.map(PlayerSnapshot.init) ?? .unknown(id: id)
    }

    /// The game of a match: the completed game, else the game in progress.
    private func game(of key: MatchKey) -> Game? {
        let matching = games.filter { TournamentService.matchKey(of: $0) == key }
        return matching.first { $0.status == .completed } ?? matching.first
    }

    /// The legs won of each side of a completed match, in the order of the sides.
    private func score(of key: MatchKey, bracket: Bracket) -> [Int]? {
        guard let game = game(of: key), game.status == .completed, let legs = legsWon[game.id] else { return nil }
        return bracket.sides(of: key).map { side in
            guard let side, let index = game.playerIDs.firstIndex(of: tournament.playerIDs[side]),
                  legs.indices.contains(index) else { return 0 }
            return legs[index]
        }
    }

    private var completedGameIDs: [UUID] {
        games.filter { $0.status == .completed }.map(\.id).sorted { $0.uuidString < $1.uuidString }
    }

    /// Replays the completed match games in a background context, because a dart read is slow.
    private func loadLegsWon() async {
        let ids = completedGameIDs
        guard !ids.isEmpty else { return }
        let container = context.container
        legsWon = await Task.detached(priority: .userInitiated) {
            let background = ModelContext(container)
            var descriptor = FetchDescriptor<Game>(predicate: #Predicate { ids.contains($0.id) })
            descriptor.relationshipKeyPathsForPrefetching = [\Game.darts]
            var result: [UUID: [Int]] = [:]
            for game in (try? background.fetch(descriptor)) ?? [] {
                guard let config = try? JSONDecoder().decode(X01Config.self, from: game.configData),
                      let segments = try? game.segments(of: game.sortedDarts) else { continue }
                let state = X01State.replay(config: config, playerCount: game.playerIDs.count, darts: segments)
                result[game.id] = state.players.map(\.legsWon)
            }
            return result
        }.value
    }

    private func start(_ key: MatchKey) {
        do {
            onOpenGame(try TournamentService.startMatch(key, of: tournament, context: context))
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete() {
        do {
            try TournamentService.delete(tournament, context: context)
            dismiss()
        } catch {
            errorMessage = "The tournament was not deleted: \(error.localizedDescription)"
        }
    }
}

/// The winner of the tournament.
private struct ChampionBanner: View {
    let name: String
    let tournament: String

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "trophy.fill").font(.largeTitle).foregroundStyle(.yellow)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Champion").font(.subheadline).foregroundStyle(.secondary)
                Text(name).font(.title2.weight(.bold))
            }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

/// One match of the bracket: two sides, the legs won and the winner.
private struct MatchRow: View {
    let sides: [PlayerSnapshot?]
    /// The text of a side without a player in a later round, or `nil`.
    let waiting: [String?]
    let winner: PlayerSnapshot?
    let isBye: Bool
    let score: [Int]?
    let isLive: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(sides.enumerated()), id: \.offset) { index, side in
                HStack(spacing: 10) {
                    if let side {
                        PlayerAvatarView(player: side, size: 24)
                        Text(side.name)
                            .fontWeight(winner?.id == side.id ? .semibold : .regular)
                            .foregroundStyle(winner != nil && winner?.id != side.id ? .secondary : .primary)
                    } else {
                        Text(isBye ? "Bye" : waiting[index] ?? "To be decided").foregroundStyle(.secondary)
                    }
                    Spacer()
                    if let score { Text("\(score[index])").monospacedDigit().fontWeight(.semibold) }
                    if let side, winner?.id == side.id, !isBye {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                            .accessibilityLabel("Winner")
                    }
                }
            }
            if isLive {
                Text("In progress").font(.caption.weight(.semibold)).foregroundStyle(.orange)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// A row of a tournament in a list.
struct TournamentRow: View {
    let tournament: Tournament
    let players: [Player]

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: tournament.winnerID == nil ? "trophy" : "trophy.fill")
                .font(.title2).foregroundStyle(tournament.winnerID == nil ? Color.accentColor : .yellow)
                .frame(width: 36)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(tournament.name).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    private var detail: String {
        if let id = tournament.winnerID, let name = players.first(where: { $0.id == id })?.name {
            return "Champion: \(name)"
        }
        return "\(tournament.playerIDs.count) players · " + tournament.createdAt.formatted(.dateTime.day().month(.abbreviated))
    }
}


#Preview {
    NavigationStack {
        if let tournament = try? PreviewData.container.mainContext.fetch(FetchDescriptor<Tournament>()).first {
            TournamentView(tournament: tournament) { _ in }
        } else {
            Text("No tournament")
        }
    }
    .modelContainer(PreviewData.container)
}

/// All tournaments, newest first. The History tab opens it.
struct TournamentListView: View {
    @Query(sort: \Tournament.createdAt, order: .reverse) private var tournaments: [Tournament]
    @Query private var players: [Player]

    var body: some View {
        List(tournaments) { tournament in
            NavigationLink(value: HistoryRoute.tournament(tournament.id)) {
                TournamentRow(tournament: tournament, players: players)
            }
        }
        .overlay {
            if tournaments.isEmpty {
                ContentUnavailableView("No Tournaments", systemImage: "trophy",
                                       description: Text("Start a tournament in the Play tab."))
            }
        }
        .navigationTitle("Tournaments")
    }
}
