import Foundation
import Testing
@testable import DartsCore

private let s = Segment.single
private let d = Segment.double
private let t = Segment.triple

/// Double or Nothing: bank the pot, or risk it on a double.
@Suite struct DoubleOrNothingTests {
    @Test func bankAfterTheFirstDart() {
        var state = DoubleOrNothingState(config: DoubleOrNothingConfig(rounds: 2), playerCount: 2)
        #expect(!state.canBank)
        state.play(t(20))
        #expect(state.pot == 60 && state.canBank && state.potIfDoubled == 120)
        #expect(state.bank() == .claimed)
        #expect(state.players[0].total == 60 && state.players[0].roundScores == [60, 0])
        #expect(state.lastBanked == 60 && state.currentPlayerIndex == 1 && !state.canBank)
        #expect(state.players[0].lastVisit?.points == 60 && state.players[0].lastVisit?.count == 1)
    }

    @Test func aDoubleDoublesThePotAndDartThreeBanks() {
        var state = DoubleOrNothingState(config: DoubleOrNothingConfig(rounds: 1), playerCount: 2)
        state.play(s(20))
        #expect(state.play(d(5))?.event == .scored)
        #expect(state.pot == 40 && state.canBank)
        let last = state.play(.bull)
        #expect(last?.event == .claimed && last?.points == 80)
        #expect(state.players[0].total == 80 && state.players[0].banks == 1 && state.players[0].bestBank == 80)
        #expect(state.players[0].riskDarts == 2 && state.players[0].riskHits == 2)
        #expect(state.currentPlayerIndex == 1 && !state.canBank)
    }

    @Test func anyOtherDartLosesThePot() {
        var state = DoubleOrNothingState(config: DoubleOrNothingConfig(rounds: 2), playerCount: 1)
        state.play(t(20))
        state.play(d(20))
        let lost = state.play(t(20))
        #expect(lost?.event == .bust)
        #expect(state.players[0].total == 0 && state.players[0].lastVisit?.isBust == true)
        #expect(state.players[0].riskDarts == 2 && state.players[0].riskHits == 1)
        // An outer bull is no double.
        state.play(s(1))
        state.play(.outerBull)
        #expect(state.isOver && state.players[0].total == 0 && state.players[0].banks == 0)
    }

    @Test func aFirstDartWithoutPointsEndsTheVisit() {
        var state = DoubleOrNothingState(config: DoubleOrNothingConfig(rounds: 2), playerCount: 2)
        state.play(.miss)
        #expect(state.currentPlayerIndex == 1 && state.players[0].darts == 1 && !state.canBank)
        #expect(state.bank() == nil)
    }

    @Test func theLastBankEndsTheGame() {
        var state = DoubleOrNothingState(config: DoubleOrNothingConfig(rounds: 1), playerCount: 2)
        state.play(s(20))
        state.bank()
        state.play(s(19))
        #expect(!state.isFinished)
        #expect(state.bank() == .gameWon)
        #expect(state.isOver && state.placements == [[0], [1]] && state.lastDartDecidedPlace)
        #expect(state.play(s(1)) == nil && state.bank() == nil)
    }

    @Test func equalTotalsShareAPlace() {
        var state = DoubleOrNothingState(config: DoubleOrNothingConfig(rounds: 1), playerCount: 3)
        for _ in 0..<3 {
            state.play(s(10))
            state.bank()
        }
        #expect(state.placements == [[0, 1, 2]])
    }

    @Test func replayWithBanksEqualsIncrementalPlay() {
        var rng = SeededGenerator(seed: 21)
        let darts = randomDarts(count: 400, using: &rng)
        for players in 1...3 {
            let config = DoubleOrNothingConfig(rounds: 20)
            var state = DoubleOrNothingState(config: config, playerCount: players)
            var applied: [Segment] = []
            var banks = Set<Int>()
            for dart in darts where !state.isFinished {
                state.play(dart)
                applied.append(dart)
                if state.canBank, Bool.random(using: &rng) {
                    state.bank()
                    banks.insert(applied.count - 1)
                }
                #expect(DoubleOrNothingState.replay(config: config, playerCount: players, darts: applied, banks: banks) == state)
            }
            #expect(state.isOver)
            #expect(!banks.isEmpty)
        }
    }

    @Test func configValidation() throws {
        #expect(DoubleOrNothingConfig().isValid && DoubleOrNothingConfig().rounds == 5)
        #expect(!DoubleOrNothingConfig(rounds: 0).isValid && !DoubleOrNothingConfig(rounds: 21).isValid)
        let bad = Data(#"{"rounds": 25}"#.utf8)
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(DoubleOrNothingConfig.self, from: bad) }
    }

    @Test func statistics() throws {
        let anna = UUID(), erik = UUID()
        let config = DoubleOrNothingConfig(rounds: 2)
        // Round 1: Anna 20, bank (20). Erik T20 D20 1: lost. Round 2: Anna 5 D1 D1: 20. Erik T20, bank (60).
        let darts: [Segment] = [s(20), t(20), d(20), s(1), s(5), d(1), d(1), t(20)]
        let banks: Set<Int> = [0, 7]
        let input = StatsGameInput(id: UUID(), modeID: DoubleOrNothingState.modeID, configData: try JSONEncoder().encode(config),
                                   playerIDs: [anna, erik], date: Date(timeIntervalSinceReferenceDate: 800_000_000),
                                   darts: darts, banks: banks)
        let analysis = try #require(GameAnalysis.analyze(input))
        let filter = StatsFilter(gameType: .doubleOrNothing, playerIDs: [anna, erik])
        let stats = StatsEngine.playerStats([analysis], filter: filter)
        #expect(stats[0].doubleOrNothing.totalScore == 40 && stats[0].doubleOrNothingPointsPerRound == 20)
        #expect(stats[0].doubleOrNothingBankPercentage == 100 && stats[0].doubleOrNothingDoublePercentage == 100)
        #expect(stats[1].doubleOrNothingBankPercentage == 50 && stats[1].doubleOrNothingDoublePercentage == 50)
        #expect(stats[1].doubleOrNothingBestBank == 60 && stats[1].wins == 1 && stats[0].wins == 0)
        // Without the banks, the replay is another game: Anna does not bank in round 1.
        let noBanks = StatsGameInput(id: UUID(), modeID: DoubleOrNothingState.modeID, configData: input.configData,
                                     playerIDs: [anna, erik], date: input.date, darts: darts)
        #expect(GameAnalysis.analyze(noBanks)?.players[0].doubleOrNothing?.totalScore != 40)
    }

    @Test func backupKeepsAndChecksTheBanks() throws {
        let anna = BackupPlayer(id: UUID(), name: "Anna", colorName: "green", emoji: nil, createdAt: .now, isArchived: false)
        let config = DoubleOrNothingConfig(rounds: 1)
        var game = try makeBackupGame(DoubleOrNothingState.self, config: config, playerIDs: [anna.id],
                                      darts: [s(20), d(3)])
        #expect(game.status == "inProgress")
        game.darts[1].banked = true
        game.status = "completed"
        game.completedAt = .now
        game.winnerIDs = [anna.id]
        let file = BackupFile(exportedAt: Date(timeIntervalSinceReferenceDate: 812_345_678), appVersion: "1.0 (1)",
                              players: [anna], games: [game])
        try BackupValidator.validate(file)
        let decoded = try BackupFile.decode(try file.encoded())
        #expect(decoded == file && decoded.games[0].darts[1].banked == true && decoded.games[0].darts[0].banked == nil)
        #expect(!String(decoding: try file.encoded(), as: UTF8.self).contains("\"banked\" : false"))

        // A bank where the rules do not permit one: after a lost pot.
        var bad = file
        bad.games[0].darts[1].segment = "S3"
        bad.games[0].darts[1].banked = true
        #expect(throws: BackupError.self) { try BackupValidator.validate(bad) }
        // A bank in another mode.
        var x01 = try makeBackupGame(config: X01Config(startScore: 501), playerIDs: [anna.id], darts: [s(20)])
        x01.darts[0].banked = true
        #expect(throws: BackupError.self) {
            try BackupValidator.validate(BackupFile(exportedAt: .now, appVersion: "1.0", players: [anna], games: [x01]))
        }

        let tables = CSVExport.tables(from: file, timeZone: TimeZone(identifier: "UTC")!)
        let darts = tables[3].text.components(separatedBy: "\r\n").filter { !$0.isEmpty }
        #expect(darts[1].hasSuffix(",") && darts[2].hasSuffix(",1"))
    }
}
