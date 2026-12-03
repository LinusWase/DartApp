import SwiftData
import SwiftUI

/// The Players tab: add, edit, archive and delete players.
struct PlayersView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Player.createdAt) private var players: [Player]
    /// The IDs of all players who have at least one game. These players cannot be deleted.
    /// Loaded when the tab appears, so that saves during a game do not fetch all games again.
    @State private var playerIDsWithGames: Set<UUID> = []

    @State private var editorTarget: EditorTarget?
    @State private var playerToDelete: Player?
    @State private var errorMessage: String?

    private enum EditorTarget: Identifiable {
        case new
        case edit(Player)

        var id: String {
            switch self {
            case .new: "new"
            case .edit(let player): player.id.uuidString
            }
        }
    }

    private func loadPlayerIDsWithGames() -> Set<UUID> {
        var descriptor = FetchDescriptor<Game>()
        descriptor.propertiesToFetch = [\Game.playerIDs]
        let games = (try? context.fetch(descriptor)) ?? []
        // Old-app stats count like games: such a player can only be archived.
        let legacy = (try? context.fetch(FetchDescriptor<LegacyPlayerStats>())) ?? []
        // A tournament player can have no game yet (a bye), but the bracket and the backup need the player.
        let tournaments = (try? context.fetch(FetchDescriptor<Tournament>())) ?? []
        return Set(games.flatMap { $0.playerIDs }).union(legacy.map(\.playerID))
            .union(tournaments.flatMap { $0.playerIDs })
    }

    var body: some View {
        NavigationStack {
            List {
                let active = players.filter { !$0.isArchived }
                let archived = players.filter(\.isArchived)
                let usedIDs = playerIDsWithGames
                if !active.isEmpty {
                    Section {
                        ForEach(active) { row(for: $0, hasGames: usedIDs.contains($0.id)) }
                    }
                }
                if !archived.isEmpty {
                    Section {
                        ForEach(archived) { row(for: $0, hasGames: usedIDs.contains($0.id)) }
                    } header: {
                        Text("Archived")
                    } footer: {
                        Text("Archived players do not show when you start a game. Their statistics stay.")
                    }
                }
            }
            .overlay {
                if players.isEmpty {
                    ContentUnavailableView {
                        Label("No Players", systemImage: "person.2")
                    } description: {
                        Text("Add the players of your group.")
                    } actions: {
                        Button("Add Player") { editorTarget = .new }.buttonStyle(.borderedProminent)
                    }
                }
            }
            .navigationTitle("Players")
            .onAppear { playerIDsWithGames = loadPlayerIDsWithGames() }
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add Player", systemImage: "plus") { editorTarget = .new }
                }
            }
            .sheet(item: $editorTarget) { target in
                switch target {
                case .new: PlayerEditorView(player: nil)
                case .edit(let player): PlayerEditorView(player: player)
                }
            }
            .confirmationDialog("Delete \(playerToDelete?.name ?? "")?", isPresented: Binding(presenting: $playerToDelete),
                                titleVisibility: .visible, presenting: playerToDelete) { player in
                Button("Delete Player", role: .destructive) { delete(player) }
                Button("Cancel", role: .cancel) { playerToDelete = nil }
            } message: { player in
                Text("\(player.name) has no games. You cannot undo this.")
            }
            .alert("Error", isPresented: Binding(presenting: $errorMessage)) {
                Button("OK") {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func row(for player: Player, hasGames: Bool) -> some View {
        NavigationLink {
            PlayerStatsView(player: player)
        } label: {
            HStack(spacing: 12) {
                PlayerAvatarView(player: PlayerSnapshot(player))
                Text(player.name)
            }
        }
        .accessibilityHint("Shows the statistics of the player")
        .swipeActions(edge: .leading) {
            Button("Edit", systemImage: "pencil") { editorTarget = .edit(player) }
                .tint(.blue)
        }
        .swipeActions(edge: .trailing) {
            if !hasGames {
                Button("Delete", systemImage: "trash", role: .destructive) { playerToDelete = player }
            }
            Button(player.isArchived ? "Unarchive" : "Archive",
                   systemImage: player.isArchived ? "tray.and.arrow.up" : "archivebox") {
                player.isArchived.toggle()
                save()
            }
            .tint(.indigo)
        }
    }

    private func delete(_ player: Player) {
        playerToDelete = nil
        playerIDsWithGames = loadPlayerIDsWithGames()
        guard !playerIDsWithGames.contains(player.id) else {
            errorMessage = "\(player.name) has games or old-app stats. Archive the player instead."
            return
        }
        context.delete(player)
        save()
    }

    private func save() {
        do {
            try context.save()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview {
    PlayersView()
        .modelContainer(PreviewData.container)
        .environment(StatsStore())
}
