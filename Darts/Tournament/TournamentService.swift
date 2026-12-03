import DartsCore
import Foundation
import SwiftData

/// The bracket of a tournament from its games, the start of a match and the champion.
/// The bracket is never stored: it comes from the seeding and the completed match games (`Bracket.from`).
nonisolated enum TournamentService {
    /// The match of a game, or `nil` for a game that is not in a tournament.
    static func matchKey(of game: Game) -> MatchKey? {
        guard game.tournamentID != nil, let round = game.tournamentRound, let index = game.tournamentMatch else {
            return nil
        }
        return MatchKey(round: round, index: index)
    }

    /// The games of a tournament.
    static func games(of tournament: Tournament, context: ModelContext) -> [Game] {
        let id: UUID? = tournament.id
        return (try? context.fetch(FetchDescriptor<Game>(predicate: #Predicate { $0.tournamentID == id }))) ?? []
    }

    /// The bracket from the completed games of the tournament.
    static func bracket(of tournament: Tournament, games: [Game]) -> Bracket {
        let seeds = tournament.playerIDs
        let results: [(match: MatchKey, winner: Int)] = games.compactMap { game in
            guard game.status == .completed, let key = matchKey(of: game),
                  let winner = game.winnerIDs.first.flatMap(seeds.firstIndex(of:)) else { return nil }
            return (key, winner)
        }
        return Bracket.from(playerCount: seeds.count, results: results)
    }

    /// Sets the champion and the completion time from the games. Call it after a match game changes status.
    /// Does not save.
    static func refresh(_ tournament: Tournament, context: ModelContext) {
        let bracket = bracket(of: tournament, games: games(of: tournament, context: context))
        let champion = bracket.champion.map { tournament.playerIDs[$0] }
        guard tournament.winnerID != champion || (champion == nil) != (tournament.completedAt == nil) else { return }
        tournament.winnerID = champion
        tournament.completedAt = champion == nil ? nil : .now
    }

    /// Makes the links of the games agree with the bracket, after a merge import: a game whose match does not exist,
    /// already has a game, is not playable yet, or has other players or rules, becomes a normal game.
    /// Then it updates the champion. Does not save.
    static func repair(_ tournament: Tournament, context: ModelContext) {
        guard let config = try? tournament.decodedConfig() else { return }
        let seeds = tournament.playerIDs
        let games = games(of: tournament, context: context).sorted { a, b in
            let ka = matchKey(of: a), kb = matchKey(of: b)
            let ra = a.status == .completed ? 0 : 1, rb = b.status == .completed ? 0 : 1
            if ra != rb { return ra < rb }
            return (ka ?? MatchKey(round: .max, index: .max)) < (kb ?? MatchKey(round: .max, index: .max))
        }
        var bracket = Bracket(playerCount: seeds.count)
        var used = Set<MatchKey>()
        for game in games {
            let indexes = game.playerIDs.compactMap { seeds.firstIndex(of: $0) }
            guard let key = matchKey(of: game), bracket.matches.contains(key), !used.contains(key),
                  bracket.isPlayable(key), indexes.count == 2,
                  Set(indexes) == Set(bracket.sides(of: key).compactMap { $0 }),
                  (try? game.x01Config()) == config.matchConfig(round: key.round) else {
                game.tournamentID = nil
                game.tournamentRound = nil
                game.tournamentMatch = nil
                continue
            }
            used.insert(key)
            if game.status == .completed, let winner = game.winnerIDs.first.flatMap(seeds.firstIndex(of:)) {
                var winners = bracket.winners
                winners[key] = winner
                bracket = Bracket(playerCount: seeds.count, winners: winners)
            }
        }
        refresh(tournament, context: context)
    }

    /// Updates the tournament of `game`, if it has one. Does not save.
    static func refreshTournament(of game: Game, context: ModelContext) {
        guard let id = game.tournamentID,
              let tournament = try? context.fetch(FetchDescriptor<Tournament>(predicate: #Predicate { $0.id == id })).first
        else { return }
        refresh(tournament, context: context)
    }

    /// Makes and saves a new tournament with the players in seed order.
    static func create(name: String, config: TournamentConfig, seeds: [UUID], context: ModelContext) throws -> Tournament {
        let tournament = Tournament(name: name, configData: try JSONEncoder().encode(config), playerIDs: seeds)
        context.insert(tournament)
        do {
            try context.save()
        } catch {
            context.delete(tournament)
            throw error
        }
        return tournament
    }

    /// Makes and saves the game of a playable match. The higher seed throws first.
    /// Returns the game in progress of the match, if there is one.
    static func startMatch(_ key: MatchKey, of tournament: Tournament, context: ModelContext) throws -> Game {
        let games = games(of: tournament, context: context)
        let running = games.first { $0.status == .inProgress && matchKey(of: $0) == key }
        let ids = running?.playerIDs ?? bracket(of: tournament, games: games).sides(of: key).compactMap { $0 }
            .map { tournament.playerIDs[$0] }
        if let archived = try context.fetch(FetchDescriptor<Player>(predicate: #Predicate { $0.isArchived }))
            .first(where: { ids.contains($0.id) }) {
            throw TournamentError.playerArchived(archived.name)
        }
        if let running { return running }
        let bracket = bracket(of: tournament, games: games)
        let sides = bracket.sides(of: key).compactMap { $0 }.sorted()
        guard bracket.isPlayable(key), sides.count == 2 else { throw TournamentError.matchNotPlayable }
        let config: TournamentConfig = try tournament.decodedConfig()
        let game = try Game(x01: config.matchConfig(round: key.round), playerIDs: sides.map { tournament.playerIDs[$0] })
        game.tournamentID = tournament.id
        game.tournamentRound = key.round
        game.tournamentMatch = key.index
        context.insert(game)
        do {
            try context.save()
        } catch {
            context.delete(game)
            throw error
        }
        return game
    }

    /// Deletes the tournament and its games in progress. The completed games stay as normal games.
    static func delete(_ tournament: Tournament, context: ModelContext) throws {
        for game in games(of: tournament, context: context) {
            if game.status == .inProgress {
                context.delete(game)
            } else {
                game.tournamentID = nil
                game.tournamentRound = nil
                game.tournamentMatch = nil
            }
        }
        context.delete(tournament)
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }
}

nonisolated enum TournamentError: LocalizedError {
    case matchNotPlayable
    /// An archived player does not play (owner decision after Phase 5).
    case playerArchived(String)

    var errorDescription: String? {
        switch self {
        case .matchNotPlayable: "The players of this game are not known yet."
        case .playerArchived(let name): "\(name) is archived. Unarchive the player in Players to play this game."
        }
    }
}

nonisolated extension Tournament {
    func decodedConfig() throws -> TournamentConfig {
        do {
            return try JSONDecoder().decode(TournamentConfig.self, from: configData)
        } catch {
            throw GameDataError.badConfig
        }
    }
}

nonisolated extension Game {
    /// The tournament match of the game for the backup, or `nil`.
    var tournamentLink: BackupTournamentMatch? {
        guard let id = tournamentID, let round = tournamentRound, let match = tournamentMatch else { return nil }
        return BackupTournamentMatch(tournamentID: id, round: round, match: match)
    }

    /// True for a game that the History can delete: a game in a tournament can be deleted only while it is in
    /// progress, because the later matches of the bracket depend on its winner.
    var canDeleteFromHistory: Bool { tournamentID == nil || status == .inProgress }
}
