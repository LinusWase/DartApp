import Foundation
import Testing
@testable import DartsCore

/// Comebacks (C7) and the head-to-head extension (C8).
@Suite struct CompetitionTests {
    let anna = UUID(), erik = UUID()
    let miss3: [Segment] = [.miss, .miss, .miss]
    let finish101: [Segment] = [.triple(20), .triple(7), .double(10)]

    func analyze(_ config: X01Config, _ darts: [Segment]) -> GameAnalysis {
        let input = StatsGameInput(id: UUID(), modeID: X01State.modeID, configData: try! JSONEncoder().encode(config),
                                   playerIDs: [anna, erik], date: .now, darts: darts)
        return GameAnalysis.analyze(input)!
    }

    @Test func legComeback() {
        // Anna 301 → 121 (on a finish). Erik is 180 behind, then finishes 121 first.
        var darts: [Segment] = [.triple(20), .triple(20), .triple(20)] + miss3
        darts += miss3 + [.triple(20), .triple(20), .triple(20)]
        darts += miss3 + [.triple(20), .triple(11), .double(14)]
        let game = analyze(X01Config(startScore: 301), darts)
        #expect(game.player(erik)?.x01?.comebackLegs == 1)
        #expect(game.player(anna)?.x01?.comebackLegs == 0)
        #expect(game.player(erik)?.x01?.comebackGames == 0, "One leg: no game comeback")
    }

    @Test func noLegComebackWithoutTheLeaderOnAFinish() {
        // Anna 501 → 321 (no finish). Erik trails by 180 and wins the leg later.
        var darts: [Segment] = []
        darts += [.triple(20), .triple(20), .triple(20)] + miss3 // Anna 321, Erik 501
        darts += miss3 + [.triple(20), .triple(20), .triple(20)] // Anna 321, Erik 321
        darts += miss3 + [.triple(20), .triple(20), .triple(20)] // Erik 141
        darts += miss3 + [.triple(20), .triple(19), .double(12)] // Erik finishes 141
        let game = analyze(X01Config(startScore: 501), darts)
        #expect(game.player(erik)?.x01?.legsWon == 1)
        #expect(game.player(erik)?.x01?.comebackLegs == 0)
    }

    /// Anna leads 2–0, then Erik wins 3 legs in a row (first to 3, 101).
    var comebackDarts: [Segment] {
        var darts: [Segment] = finish101 // leg 1, Anna starts
        darts += miss3 + finish101 // leg 2, Erik starts, Anna wins
        darts += miss3 + finish101 // leg 3, Anna starts, Erik wins
        darts += finish101 // leg 4, Erik starts and wins
        darts += miss3 + finish101 // leg 5, Anna starts, Erik wins
        return darts
    }

    @Test func gameComeback() {
        let game = analyze(X01Config(startScore: 101, format: MatchFormat(legs: .firstTo(3))), comebackDarts)
        #expect(game.player(erik)?.place == 1)
        #expect(game.player(erik)?.x01?.comebackGames == 1)
        #expect(game.player(anna)?.x01?.comebackGames == 0)
        let stats = StatsEngine.playerStats([game], filter: StatsFilter(gameType: .x01Combined, playerIDs: [erik]))[0]
        #expect(stats.x01.comebackGames == 1)
    }

    @Test func headToHead() {
        let config = X01Config(startScore: 101, format: MatchFormat(legs: .firstTo(3)))
        let comeback = analyze(config, comebackDarts)
        var second = analyze(X01Config(startScore: 101), finish101) // Anna wins in 3 darts
        second.date = comeback.date.addingTimeInterval(60)
        let records = StatsEngine.headToHead([comeback, second], playerID: erik, filter: StatsFilter())
        let record = records.first { $0.opponentID == anna }!
        #expect(record.games == 2 && record.wins == 1 && record.losses == 1)
        #expect(record.legsWon == 3 && record.legsLost == 3 && record.legDifference == 0)
        #expect(record.recentForm == [.loss, .win], "The most recent result first")
        #expect(record.x01.visits180 == 0)
        // The difference compares the two averages of the same games.
        let erikAverage = Double(record.x01.points) / Double(record.x01.darts) * 3
        let annaAverage = Double(record.opponentX01.points) / Double(record.opponentX01.darts) * 3
        #expect(record.averageDifference == erikAverage - annaAverage)
        #expect(record.average == erikAverage && record.opponentAverage == annaAverage)
        #expect(record.checkoutPercentage == 100 * Double(record.x01.checkoutLegs) / Double(record.x01.finishDarts))
    }

    @Test func headToHeadX01OnlyFromTwoPlayerGames() {
        let sara = UUID()
        // 3 players, 101: Anna finishes first.
        let input = StatsGameInput(id: UUID(), modeID: X01State.modeID,
                                   configData: try! JSONEncoder().encode(X01Config(startScore: 101)),
                                   playerIDs: [anna, erik, sara], date: .now, darts: finish101)
        let game = GameAnalysis.analyze(input)!
        let record = StatsEngine.headToHead([game], playerID: anna, filter: StatsFilter()).first { $0.opponentID == erik }!
        #expect(record.games == 1 && record.wins == 1)
        #expect(record.x01.darts == 0 && record.legsWon == 0, "No X01 numbers from a game of 3 players")
        #expect(record.averageDifference == nil)
    }

    @Test func headToHeadSortsByDate() {
        var older = analyze(X01Config(startScore: 101), finish101) // Anna wins
        let newer = analyze(X01Config(startScore: 101), miss3 + finish101) // Erik wins
        older.date = newer.date.addingTimeInterval(-3600)
        let record = StatsEngine.headToHead([newer, older], playerID: erik, filter: StatsFilter()).first!
        #expect(record.recentForm == [.win, .loss])
    }

    @Test func headToHeadWithoutX01() {
        var record = HeadToHead(opponentID: anna)
        #expect(record.averageDifference == nil && record.checkoutPercentage == nil && record.recentForm.isEmpty)
        record.results = [.win, .loss, .draw, .win, .win, .loss]
        #expect(record.recentForm == [.loss, .win, .win, .draw, .loss])
    }
}

@Suite struct CompetitionBackupTests {
    let players = ["Anna", "Erik"].map {
        BackupPlayer(id: UUID(), name: $0, colorName: "blue", emoji: nil, createdAt: .now, isArchived: false)
    }

    func validate(_ game: BackupGame) throws {
        let backup = BackupFile(exportedAt: .now, appVersion: "1.0 (1)", players: players, games: [game])
        try BackupValidator.validate(backup)
        let decoded = try BackupFile.decode(try backup.encoded())
        #expect(decoded == backup)
    }

    @Test func handicapGame() throws {
        let config = X01Config(startScore: 501, startScores: [501, 301])
        let darts: [Segment] = [.triple(20), .triple(20), .triple(20), .triple(20), .triple(20), .triple(20),
                                .miss, .miss, .miss, .triple(20), .triple(15), .double(8)]
        let game = try makeBackupGame(X01State.self, config: config, playerIDs: players.map(\.id), darts: darts)
        #expect(game.status == "completed" && game.winnerIDs == [players[1].id])
        try validate(game)
        // Three start scores for two players: not valid.
        var bad = game
        bad.config = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(
            X01Config(startScore: 501, startScores: [501, 301, 401])))
        let backup = BackupFile(exportedAt: .now, appVersion: "1.0 (1)", players: players, games: [bad])
        #expect(throws: BackupError.self) { try BackupValidator.validate(backup) }
    }

    @Test func kingOfTheHillGame() throws {
        let config = TrebenConfig(variant: .kingOfTheHill, pointsToWin: 1)
        let darts: [Segment] = [.single(20), .miss, .miss, .single(20), .single(1), .miss]
        let game = try makeBackupGame(TrebenState.self, config: config, playerIDs: players.map(\.id), darts: darts)
        #expect(game.status == "completed" && game.winnerIDs == [players[1].id])
        try validate(game)
    }
}
