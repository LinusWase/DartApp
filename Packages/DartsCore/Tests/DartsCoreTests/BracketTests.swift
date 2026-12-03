import Foundation
import Testing
@testable import DartsCore

@Suite struct BracketTests {
    @Test func sizesAndRounds() {
        #expect(Bracket.size(playerCount: 3) == 4 && Bracket.roundCount(playerCount: 3) == 2)
        #expect(Bracket.size(playerCount: 4) == 4)
        #expect(Bracket.size(playerCount: 5) == 8 && Bracket.roundCount(playerCount: 8) == 3)
        #expect(Bracket(playerCount: 8).matches.count == 7)
        #expect(Bracket(playerCount: 4).title(round: 0) == "Semi-Finals")
        #expect(Bracket(playerCount: 6).title(round: 0) == "Quarter-Finals")
    }

    @Test func threePlayersGiveTheTopSeedABye() {
        let bracket = Bracket(playerCount: 3)
        let first = MatchKey(round: 0, index: 0), second = MatchKey(round: 0, index: 1)
        #expect(bracket.sides(of: first) == [0, nil])
        #expect(bracket.isBye(first) && bracket.winner(of: first) == 0)
        #expect(bracket.sides(of: second) == [1, 2])
        #expect(bracket.playableMatches == [second])
        #expect(bracket.sides(of: bracket.final) == [0, nil])
    }

    @Test func progressionToTheChampion() {
        var bracket = Bracket.from(playerCount: 3, results: [(MatchKey(round: 0, index: 1), 2)])
        #expect(bracket.playableMatches == [bracket.final])
        #expect(bracket.sides(of: bracket.final) == [0, 2])
        bracket = Bracket.from(playerCount: 3, results: [(MatchKey(round: 0, index: 1), 2), (MatchKey(round: 1, index: 0), 2)])
        #expect(bracket.champion == 2)
        #expect(bracket.playableMatches.isEmpty)
    }

    @Test(arguments: 3...8)
    func everyPlayerCountEndsWithOneChampion(players: Int) {
        // The upper side always wins. Each player plays at most one match in each round.
        var results: [(match: MatchKey, winner: Int)] = []
        var bracket = Bracket(playerCount: players)
        var played = 0
        while let next = bracket.playableMatches.first {
            let sides = bracket.sides(of: next).compactMap { $0 }
            #expect(sides.count == 2 && sides[0] != sides[1])
            results.append((next, sides[0]))
            bracket = Bracket.from(playerCount: players, results: results)
            played += 1
        }
        #expect(played == players - 1, "A knockout with n players has n − 1 matches")
        #expect(bracket.champion == 0, "Seed 1 wins when the upper side always wins")
        let byes = bracket.matches.filter(bracket.isBye).count
        #expect(byes == bracket.size - players)
    }

    @Test func resultsThatDoNotFitAreLeftOut() {
        let bracket = Bracket.from(playerCount: 4, results: [(MatchKey(round: 1, index: 0), 0), (MatchKey(round: 0, index: 0), 2)])
        #expect(bracket.winners.isEmpty, "The final before the semi-finals, and a player of another match")
    }

    @Test func config() {
        let config = TournamentConfig(x01: X01Config(startScore: 501), rounds: [.bestOf(3), .bestOf(5)])
        #expect(config.isValid(playerCount: 4))
        #expect(!config.isValid(playerCount: 5), "8 places need 3 rounds")
        #expect(!config.isValid(playerCount: 2))
        #expect(config.matchConfig(round: 1).format.legs == .bestOf(5))
        #expect(config.matchConfig(round: 0).startScore == 501)
        let handicap = TournamentConfig(x01: X01Config(startScore: 501, startScores: [501, 301]), rounds: [.bestOf(3), .bestOf(5)])
        #expect(!handicap.isValid(playerCount: 4))
    }
}

@Suite struct TournamentBackupTests {
    let players = ["Anna", "Erik", "Sara"].map {
        BackupPlayer(id: UUID(), name: $0, colorName: "blue", emoji: nil, createdAt: .now, isArchived: false)
    }
    let config = TournamentConfig(x01: X01Config(startScore: 101), rounds: [.firstTo(1), .firstTo(1)])

    /// A 101 match that the first player of `ids` wins with T20 1 D20.
    func match(_ ids: [UUID], key: MatchKey, tournamentID: UUID, finished: Bool = true) throws -> BackupGame {
        let darts: [Segment] = finished ? [.triple(20), .single(1), .double(20)] : [.triple(20)]
        var game = try makeBackupGame(X01State.self, config: config.matchConfig(round: key.round), playerIDs: ids,
                                      darts: darts)
        game.tournament = BackupTournamentMatch(tournamentID: tournamentID, round: key.round, match: key.index)
        return game
    }

    func file(_ tournament: BackupTournament, _ games: [BackupGame]) -> BackupFile {
        BackupFile(exportedAt: .now, appVersion: "1.0 (1)", players: players, games: games, tournaments: [tournament])
    }

    /// Seeds: Anna 1, Erik 2, Sara 3. Anna has the bye; Erik v Sara is the semi-final, the winner meets Anna.
    @Test func completedTournamentRoundTrips() throws {
        let ids = players.map(\.id)
        var tournament = BackupTournament(id: UUID(), name: "Friday Cup", config: config, playerIDs: ids,
                                          createdAt: .now, completedAt: .now, winnerID: ids[2])
        let semi = try match([ids[2], ids[1]], key: MatchKey(round: 0, index: 1), tournamentID: tournament.id)
        let final = try match([ids[2], ids[0]], key: MatchKey(round: 1, index: 0), tournamentID: tournament.id)
        let backup = file(tournament, [final, semi])
        try BackupValidator.validate(backup)
        #expect(try BackupFile.decode(try backup.encoded()) == backup)

        // A wrong champion.
        tournament.winnerID = ids[0]
        #expect(throws: BackupError.self) { try BackupValidator.validate(file(tournament, [final, semi])) }
    }

    @Test func matchInProgressAndWrongPlayers() throws {
        let ids = players.map(\.id)
        let tournament = BackupTournament(id: UUID(), name: "Cup", config: config, playerIDs: ids,
                                          createdAt: .now, completedAt: nil, winnerID: nil)
        let semi = try match([ids[1], ids[2]], key: MatchKey(round: 0, index: 1), tournamentID: tournament.id,
                             finished: false)
        try BackupValidator.validate(file(tournament, [semi]))
        // The final cannot start before the semi-final has a winner.
        let early = try match([ids[0], ids[1]], key: MatchKey(round: 1, index: 0), tournamentID: tournament.id)
        #expect(throws: BackupError.self) { try BackupValidator.validate(file(tournament, [early])) }
        // Anna has a bye: she plays no first-round match.
        let bye = try match([ids[0], ids[1]], key: MatchKey(round: 0, index: 0), tournamentID: tournament.id)
        #expect(throws: BackupError.self) { try BackupValidator.validate(file(tournament, [bye])) }
        // Two games for one match.
        let twice = try match([ids[1], ids[2]], key: MatchKey(round: 0, index: 1), tournamentID: tournament.id)
        #expect(throws: BackupError.self) { try BackupValidator.validate(file(tournament, [semi, twice])) }
    }

    @Test func matchRulesMustBeTheRoundRules() throws {
        let ids = players.map(\.id)
        let tournament = BackupTournament(id: UUID(), name: "Cup", config: config, playerIDs: ids,
                                          createdAt: .now, completedAt: nil, winnerID: nil)
        var game = try makeBackupGame(X01State.self, config: X01Config(startScore: 101, outRule: .straight),
                                      playerIDs: [ids[1], ids[2]], darts: [.triple(20), .single(1), .double(20)])
        game.tournament = BackupTournamentMatch(tournamentID: tournament.id, round: 0, match: 1)
        #expect(throws: BackupError.self) { try BackupValidator.validate(file(tournament, [game])) }
        // A game that links to a tournament that is not in the file.
        game.tournament?.tournamentID = UUID()
        let orphan = BackupFile(exportedAt: .now, appVersion: "1.0 (1)", players: players, games: [game])
        #expect(throws: BackupError.self) { try BackupValidator.validate(orphan) }
    }
}

@Suite struct TournamentConfigTests {
    @Test func roundsForThePlayerCount() {
        let config = TournamentConfig.standard
        #expect(config.isValid)
        #expect(!config.isValid(playerCount: 4))
        let four = config.forPlayers(4)
        #expect(four.rounds == [.firstTo(2), .firstTo(3)] && four.isValid(playerCount: 3) && four.isValid(playerCount: 4))
        let eight = config.forPlayers(8)
        #expect(eight.rounds.count == 3 && eight.isValid(playerCount: 5) && !eight.isValid(playerCount: 9))
        #expect(!four.isValid(playerCount: 2))
        // A match uses the legs target of its round; the final is the last round.
        #expect(four.matchConfig(round: 1).format.legs == .firstTo(3))
        var handicap = four
        handicap.x01.startScores = [501, 401, 301]
        #expect(!handicap.isValid(playerCount: 3))
    }
}
