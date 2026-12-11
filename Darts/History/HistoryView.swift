import DartsCore
import SwiftData
import SwiftUI

/// The History tab: all games, newest first, grouped by day.
struct HistoryView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Game.createdAt, order: .reverse) private var games: [Game]
    @Query private var players: [Player]

    @State private var activeGame: ActiveGame?
    @State private var errorMessage: String?
    @State private var path: [HistoryRoute] = []
    @Environment(\.selectTab) private var selectTab

    var body: some View {
        NavigationStack(path: $path) {
            List {
                let byID = Dictionary(players.map { ($0.id, PlayerSnapshot($0)) }, uniquingKeysWith: { first, _ in first })
                ForEach(groupedByDay, id: \.day) { group in
                    Section {
                        if group.hasSession {
                            NavigationLink(value: HistoryRoute.session(group.day)) {
                                HStack(spacing: 12) {
                                    Image(systemName: "lightbulb").foregroundStyle(.tint).frame(width: 28)
                                        .accessibilityHidden(true)
                                    Text("Session Summary")
                                }
                            }
                            .accessibilityIdentifier("sessionSummary")
                        }
                        ForEach(group.games) { game in
                            let snapshots = game.playerIDs.map { byID[$0] ?? .unknown(id: $0) }
                            HistoryListRow(game: game, players: snapshots) { delete(game) }
                        }
                    } header: {
                        Text(group.day, format: .dateTime.weekday(.wide).day().month(.wide).year())
                    }
                }
            }
            .overlay {
                if games.isEmpty {
                    ContentUnavailableView {
                        Label("No Games", systemImage: "clock")
                    } description: {
                        Text("Played games show here.")
                    } actions: {
                        if let selectTab {
                            Button("Start a Game") { selectTab(.play) }.buttonStyle(.borderedProminent)
                        }
                    }
                }
            }
            .navigationTitle("History")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink(value: HistoryRoute.tournaments) {
                        Label("Tournaments", systemImage: "trophy")
                    }
                }
            }
            .navigationDestination(for: HistoryRoute.self) { route in
                switch route {
                case .game(let id):
                    if let game = games.first(where: { $0.id == id }) {
                        GameDetailView(game: game, onResume: { resume(game) }, onDelete: { delete(game) })
                    }
                case .session(let day):
                    SessionSummaryView(day: day)
                case .tournaments:
                    TournamentListView()
                case .tournament(let id):
                    if let tournament = try? context.fetch(FetchDescriptor<Tournament>(predicate: #Predicate { $0.id == id })).first {
                        TournamentView(tournament: tournament, onOpenGame: resume)
                    } else {
                        ContentUnavailableView("Tournament Deleted", systemImage: "trophy",
                                               description: Text("This tournament is no longer on the iPhone."))
                    }
                }
            }
            .alert("Error", isPresented: Binding(presenting: $errorMessage)) {
                Button("OK") {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
        .fullScreenCover(item: $activeGame, onDismiss: removeDeletedFromPath) { game in
            ActiveGameView(game: game) { activeGame = nil }
                .environment(\.startRematch, EnvironmentAction { old in
                    do {
                        activeGame = try ActiveGame.rematch(of: old, context: context)
                    } catch {
                        errorMessage = error.localizedDescription
                    }
                })
        }
        .onChange(of: games.map(\.id)) { removeDeletedFromPath() }
    }

    /// The games by the day they started. `hasSession` is true when a game of the group was completed on that
    /// day: the statistics put a game in the session of its completion day.
    private var groupedByDay: [(day: Date, games: [Game], hasSession: Bool)] {
        let calendar = Calendar.current
        var groups: [(day: Date, games: [Game], hasSession: Bool)] = []
        for game in games {
            let day = calendar.startOfDay(for: game.createdAt)
            let completedThatDay = game.status == .completed
                && calendar.startOfDay(for: game.completedAt ?? game.updatedAt) == day
            if groups.last?.day == day {
                groups[groups.count - 1].games.append(game)
                if completedThatDay { groups[groups.count - 1].hasSession = true }
            } else {
                groups.append((day, [game], completedThatDay))
            }
        }
        return groups
    }

    /// Closes detail views of games that no longer exist (discarded or replaced by an import). A session summary
    /// stays: it shows the games of its day that still exist.
    private func removeDeletedFromPath() {
        let ids = Set(games.map(\.id))
        let tournamentIDs = Set(((try? context.fetch(FetchDescriptor<Tournament>())) ?? []).map(\.id))
        path.removeAll { route in
            switch route {
            case .game(let id): !ids.contains(id)
            case .tournament(let id): !tournamentIDs.contains(id)
            case .session, .tournaments: false
            }
        }
    }

    private func resume(_ game: Game) {
        do {
            activeGame = try ActiveGame(game: game, context: context)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ game: Game) {
        path.removeAll { $0 == .game(game.id) }
        context.delete(game)
        do {
            try context.save()
        } catch {
            context.rollback()
            errorMessage = "The game was not deleted: \(error.localizedDescription)"
        }
    }
}

/// A screen in the History stack.
enum HistoryRoute: Hashable {
    case game(UUID)
    /// The session summary of a day (start of the day).
    case session(Date)
    case tournaments
    case tournament(UUID)
}

/// A row of the history list with its own delete confirmation, so that the dialog shows at the row.
private struct HistoryListRow: View {
    let game: Game
    let players: [PlayerSnapshot]
    let onDelete: () -> Void
    @State private var confirmDelete = false

    var body: some View {
        NavigationLink(value: HistoryRoute.game(game.id)) {
            HistoryRow(game: game, players: players)
        }
        .swipeActions(edge: .trailing) {
            // No destructive role: the row stays until the user confirms.
            if game.canDeleteFromHistory {
                Button("Delete", systemImage: "trash") { confirmDelete = true }
                    .tint(.red)
            }
        }
        .deleteGameConfirmation(game.deleteTitle(playerNames: players.map(\.name)), isPresented: $confirmDelete,
                                onDelete: onDelete)
    }
}

extension View {
    /// The confirmation before a game is deleted. It shows at the view that it is attached to.
    func deleteGameConfirmation(_ title: String, isPresented: Binding<Bool>, onDelete: @escaping () -> Void) -> some View {
        confirmationDialog(title, isPresented: isPresented, titleVisibility: .visible) {
            Button("Delete Game", role: .destructive, action: onDelete)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The game and all its darts will be deleted. The statistics change. You cannot undo this.")
        }
    }
}

/// One game in the history list.
struct HistoryRow: View {
    let game: Game
    let players: [PlayerSnapshot]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.headline).lineLimit(1)
                Spacer()
                Text(game.createdAt, format: .dateTime.hour().minute())
                    .font(.subheadline).foregroundStyle(.secondary)
            }
            HStack(spacing: 6) {
                if game.status == .inProgress {
                    Text("In progress")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(.orange.opacity(0.18), in: Capsule())
                        .foregroundStyle(.orange)
                } else if game.mode?.isTraining == true {
                    Text("Training")
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                        .foregroundStyle(Color.accentColor)
                } else if game.mode == .heist {
                    // A team game: all players win or lose together.
                    Label(winners.isEmpty ? "Alarm" : "Vault cracked", systemImage: winners.isEmpty ? "bell.fill" : "trophy.fill")
                        .font(.subheadline.weight(.semibold))
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(.primary)
                } else if !winners.isEmpty {
                    Label(winners.count > 1 ? "Draw: " + winners.formatted(.list(type: .and)) : winners[0],
                          systemImage: "trophy.fill")
                        .font(.subheadline.weight(.semibold))
                        .labelStyle(.titleAndIcon)
                        .foregroundStyle(.primary)
                }
                Text(players.map(\.name).formatted(.list(type: .and)))
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }

    private var title: String { game.summaryTitle }

    /// The winner names in stored order (for Klockan: by darts used).
    private var winners: [String] {
        game.winnerIDs.compactMap { id in players.first { $0.id == id }?.name }
    }
}

#Preview {
    HistoryView()
        .modelContainer(PreviewData.container)
        .environment(StatsStore())
}
