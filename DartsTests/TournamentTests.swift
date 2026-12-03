import DartsCore
import Foundation
import SwiftData
import Testing
@testable import Darts

/// Tests for the tournament flow: matches, automatic progression, the champion, delete and backup.
@MainActor
@Suite struct TournamentTests {
    let container: ModelContainer
    let context: ModelContext
    let players: [Player]
    let config = TournamentConfig(x01: X01Config(startScore: 101), rounds: [.firstTo(1), .firstTo(1)])

    init() throws {
        container = try ModelContainer.makeDarts(inMemory: true)
        context = container.mainContext
        players = ["Anna", "Erik", "Sara"].map { Player(name: $0, colorName: "blue") }
        players.forEach(context.insert)
        try context.save()
    }

    /// Plays a 101 leg that the first player of the game wins with T20 1 D20.
    func playMatch(_ game: Game) throws -> GameSession<X01State> {
        let session = try GameSession<X01State>(game: game, context: context)
        for dart: Segment in [.triple(20), .single(1), .double(20)] { session.throwDart(dart) }
        return session
    }

    @Test func byeSemiFinalAndFinal() throws {
        let tournament = try TournamentService.create(name: "Cup", config: config, seeds: players.map(\.id),
                                                      context: context)
        var bracket = TournamentService.bracket(of: tournament, games: [])
        // Anna (seed 1) has a bye. Erik v Sara is the only playable match; the final waits.
        #expect(bracket.playableMatches == [MatchKey(round: 0, index: 1)])
        #expect(throws: TournamentError.self) {
            try TournamentService.startMatch(MatchKey(round: 1, index: 0), of: tournament, context: context)
        }

        let semi = try TournamentService.startMatch(MatchKey(round: 0, index: 1), of: tournament, context: context)
        #expect(semi.playerIDs == [players[1].id, players[2].id], "The higher seed throws first")
        #expect(try semi.x01Config() == config.matchConfig(round: 0))
        // A second start of the same match resumes its game.
        #expect(try TournamentService.startMatch(MatchKey(round: 0, index: 1), of: tournament, context: context).id == semi.id)
        let semiSession = try playMatch(semi)
        #expect(!semiSession.canRematch, "A tournament match has no rematch")

        bracket = TournamentService.bracket(of: tournament, games: TournamentService.games(of: tournament, context: context))
        #expect(bracket.sides(of: bracket.final) == [0, 1])
        let final = try TournamentService.startMatch(bracket.final, of: tournament, context: context)
        #expect(final.playerIDs == [players[0].id, players[1].id])
        let finalSession = try playMatch(final)
        #expect(tournament.winnerID == players[0].id && tournament.completedAt != nil)

        // Undo of the winning dart reopens the final and clears the champion.
        finalSession.undo()
        #expect(tournament.winnerID == nil && tournament.completedAt == nil)
        finalSession.throwDart(.double(20))
        #expect(tournament.winnerID == players[0].id)
        #expect(!final.canDeleteFromHistory && !semi.canDeleteFromHistory)
    }

    @Test func archivedPlayerDoesNotPlay() throws {
        let tournament = try TournamentService.create(name: "Cup", config: config, seeds: players.map(\.id),
                                                      context: context)
        let semiKey = MatchKey(round: 0, index: 1)
        let semi = try TournamentService.startMatch(semiKey, of: tournament, context: context)
        players[2].isArchived = true
        // Neither a new game nor the game in progress starts with an archived player.
        #expect(throws: TournamentError.self) { try TournamentService.startMatch(semiKey, of: tournament, context: context) }
        players[2].isArchived = false
        #expect(try TournamentService.startMatch(semiKey, of: tournament, context: context).id == semi.id)
    }

    @Test func deleteKeepsTheCompletedGames() throws {
        let tournament = try TournamentService.create(name: "Cup", config: config, seeds: players.map(\.id),
                                                      context: context)
        let semi = try TournamentService.startMatch(MatchKey(round: 0, index: 1), of: tournament, context: context)
        _ = try playMatch(semi)
        let final = try TournamentService.startMatch(MatchKey(round: 1, index: 0), of: tournament, context: context)
        let finalID = final.id
        try TournamentService.delete(tournament, context: context)
        let games = try context.fetch(FetchDescriptor<Game>())
        #expect(games.map(\.id) == [semi.id] && !games.contains { $0.id == finalID })
        #expect(semi.tournamentID == nil && semi.canDeleteFromHistory)
        #expect(try context.fetch(FetchDescriptor<Tournament>()).isEmpty)
    }

    @Test func backupRoundTrip() throws {
        let tournament = try TournamentService.create(name: "Cup", config: config, seeds: players.map(\.id),
                                                      context: context)
        _ = try playMatch(try TournamentService.startMatch(MatchKey(round: 0, index: 1), of: tournament, context: context))
        _ = try playMatch(try TournamentService.startMatch(MatchKey(round: 1, index: 0), of: tournament, context: context))

        let backup = try BackupService.makeBackup(context: context)
        #expect(backup.tournaments?.count == 1 && backup.games.allSatisfy { $0.tournament?.tournamentID == tournament.id })
        let file = try BackupService.read(try backup.encoded())

        let other = try ModelContainer.makeDarts(inMemory: true)
        try BackupService.importBackup(file, mode: .replaceAll, context: other.mainContext)
        let restored = try #require(try other.mainContext.fetch(FetchDescriptor<Tournament>()).first)
        #expect(restored.id == tournament.id && restored.winnerID == players[0].id && restored.name == "Cup")
        let games = TournamentService.games(of: restored, context: other.mainContext)
        #expect(TournamentService.bracket(of: restored, games: games).champion == 0)
        // A merge of the same file adds nothing.
        let result = try BackupService.importBackup(file, mode: .merge, context: other.mainContext)
        #expect(result.gamesAdded == 0)
        #expect(try other.mainContext.fetch(FetchDescriptor<Tournament>()).count == 1)
    }

    /// Review case (a): the tournament is on the iPhone, and the file adds its final. The champion updates.
    @Test func mergeAddsTheFinalAndTheChampion() throws {
        let tournament = try TournamentService.create(name: "Cup", config: config, seeds: players.map(\.id),
                                                      context: context)
        _ = try playMatch(try TournamentService.startMatch(MatchKey(round: 0, index: 1), of: tournament, context: context))
        let before = try BackupService.read(try BackupService.makeBackup(context: context).encoded())
        _ = try playMatch(try TournamentService.startMatch(MatchKey(round: 1, index: 0), of: tournament, context: context))
        let after = try BackupService.read(try BackupService.makeBackup(context: context).encoded())

        let other = try ModelContainer.makeDarts(inMemory: true)
        try BackupService.importBackup(before, mode: .replaceAll, context: other.mainContext)
        let result = try BackupService.importBackup(after, mode: .merge, context: other.mainContext)
        #expect(result.gamesAdded == 1 && result.tournamentsSkipped == 1)
        let merged = try #require(try other.mainContext.fetch(FetchDescriptor<Tournament>()).first)
        #expect(merged.winnerID == players[0].id && merged.completedAt != nil)
        try BackupValidator.validate(try BackupService.makeBackup(context: other.mainContext))
    }

    /// Review case (b): export, Delete Tournament (the games become normal games), then merge the export.
    @Test func mergeAfterDeleteLinksTheGamesAgain() throws {
        let tournament = try TournamentService.create(name: "Cup", config: config, seeds: players.map(\.id),
                                                      context: context)
        _ = try playMatch(try TournamentService.startMatch(MatchKey(round: 0, index: 1), of: tournament, context: context))
        _ = try playMatch(try TournamentService.startMatch(MatchKey(round: 1, index: 0), of: tournament, context: context))
        let file = try BackupService.read(try BackupService.makeBackup(context: context).encoded())
        try TournamentService.delete(tournament, context: context)

        try BackupService.importBackup(file, mode: .merge, context: context)
        let restored = try #require(try context.fetch(FetchDescriptor<Tournament>()).first)
        #expect(TournamentService.games(of: restored, context: context).count == 2)
        #expect(restored.winnerID == players[0].id)
        try BackupValidator.validate(try BackupService.makeBackup(context: context))
    }

    /// Review case (c): export with a match in progress, discard it, play the match again, then merge the export.
    @Test func mergeKeepsOneGameForEachMatch() throws {
        let tournament = try TournamentService.create(name: "Cup", config: config, seeds: players.map(\.id),
                                                      context: context)
        let first = try TournamentService.startMatch(MatchKey(round: 0, index: 1), of: tournament, context: context)
        try GameSession<X01State>(game: first, context: context).throwDart(.triple(20))
        let file = try BackupService.read(try BackupService.makeBackup(context: context).encoded())
        #expect(try GameSession<X01State>(game: first, context: context).discard())
        _ = try playMatch(try TournamentService.startMatch(MatchKey(round: 0, index: 1), of: tournament, context: context))

        try BackupService.importBackup(file, mode: .merge, context: context)
        let games = TournamentService.games(of: tournament, context: context)
        #expect(games.count == 1 && games[0].status == .completed, "The old game of the match is a normal game")
        try BackupValidator.validate(try BackupService.makeBackup(context: context))
    }
}
