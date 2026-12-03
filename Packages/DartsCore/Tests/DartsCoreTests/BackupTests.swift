import Foundation
import Testing
@testable import DartsCore

/// Makes a valid backup game from a dart log, with the positions from the engine.
func makeBackupGame(config: X01Config, playerIDs: [UUID], darts segments: [Segment]) throws -> BackupGame {
    var state = X01State(config: config, playerCount: playerIDs.count)
    var darts: [BackupDart] = []
    for (index, segment) in segments.enumerated() {
        let p = state.apply(segment)!.position
        darts.append(BackupDart(id: UUID(), playerID: playerIDs[p.playerIndex], sequence: index, setIndex: p.setIndex,
                                legIndex: p.legIndex, visitIndex: p.visitIndex, dartInVisit: p.dartInVisit,
                                segment: segment.code, timestamp: Date(timeIntervalSinceReferenceDate: 800_000_000.123 + Double(index))))
    }
    let configJSON = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(config))
    let finished = state.winnerIndex.map { [playerIDs[$0]] } ?? []
    return BackupGame(id: UUID(), mode: "x01", config: configJSON, playerIDs: playerIDs,
                      status: state.isFinished ? "completed" : "inProgress",
                      createdAt: Date(timeIntervalSinceReferenceDate: 799_999_999.5), updatedAt: .now,
                      completedAt: state.isFinished ? .now : nil, winnerIDs: finished, isImported: false, darts: darts)
}

@Suite struct BackupTests {
    let players = [
        BackupPlayer(id: UUID(), name: "Anna", colorName: "green", emoji: nil, createdAt: .now, isArchived: false),
        BackupPlayer(id: UUID(), name: "Erik", colorName: "orange", emoji: "🦊", createdAt: .now, isArchived: true),
    ]

    func file(_ games: [BackupGame]) -> BackupFile {
        BackupFile(exportedAt: Date(timeIntervalSinceReferenceDate: 812_345_678.987654), appVersion: "1.0 (1)",
                   players: players, games: games)
    }

    func validGame() throws -> BackupGame {
        try makeBackupGame(config: X01Config(startScore: 101), playerIDs: players.map(\.id),
                           darts: [.triple(20), .single(1), .double(20)])
    }

    @Test func validFilePasses() throws {
        let inProgress = try makeBackupGame(config: X01Config(startScore: 501, inRule: .double), playerIDs: players.map(\.id),
                                            darts: [.single(20), .double(10), .triple(20), .miss])
        try BackupValidator.validate(file([try validGame(), inProgress]))
    }

    @Test func roundTripThroughJSONIsExact() throws {
        let original = file([try validGame()])
        let decoded = try BackupFile.decode(try original.encoded())
        #expect(decoded == original)
        let again = try decoded.encoded()
        let first = try original.encoded()
        #expect(again == first)
    }

    @Test func rejectsNewerVersion() {
        var backup = file([])
        backup.formatVersion = 2
        #expect(throws: BackupError.unsupportedVersion(2)) { try BackupValidator.validate(backup) }
    }

    @Test func rejectsDuplicateIDs() throws {
        let game = try validGame()
        #expect(throws: BackupError.duplicateID(game.id.uuidString)) { try BackupValidator.validate(file([game, game])) }
        var withDuplicateDart = game
        withDuplicateDart.darts[1].id = withDuplicateDart.darts[0].id
        #expect(throws: BackupError.self) { try BackupValidator.validate(file([withDuplicateDart])) }
    }

    /// Each change makes a game that is not valid.
    @Test(arguments: 0..<14)
    func rejectsBadGame(change: Int) throws {
        var game = try validGame()
        switch change {
        case 0: game.playerIDs.append(UUID())                          // unknown player
        case 1: game.status = "paused"                                 // unknown status
        case 2: game.darts[1].segment = "T21"                          // unknown segment
        case 3: game.darts[2].sequence = 5                             // gap in sequence
        case 4: game.darts[1].dartInVisit = 0                          // wrong position
        case 5: game.darts[0].playerID = players[1].id                 // wrong player
        case 6: game.winnerIDs = [players[1].id]                       // wrong winner
        case 7: game.status = "inProgress"; game.winnerIDs = []        // the darts end the match
        case 8: game.mode = "golf"                                     // unknown mode
        case 9: game.config = .object(["startScore": .number(1)])      // bad config
        case 10: game.darts[1].segment = "S01"                         // code that is not canonical
        case 11: game.darts[0].segment = "T+20"                        // code that is not canonical
        case 12: game.completedAt = nil                                // completed without a time
        case 13: game.darts.removeLast(); game.status = "inProgress"; game.winnerIDs = [] // in progress with a time
        default: break
        }
        #expect(throws: BackupError.self) { try BackupValidator.validate(file([game])) }
    }

    @Test func rejectsDartAfterEndOfMatch() throws {
        var game = try validGame()
        var extra = game.darts[2]
        extra.id = UUID()
        extra.sequence = 3
        game.darts.append(extra)
        #expect(throws: BackupError.self) { try BackupValidator.validate(file([game])) }
    }

    @Test func legacyStatsInTheBackup() throws {
        let record = BackupLegacyStats(id: UUID(), playerID: players[0].id, legacyName: "Anna", source: "Old app",
                                       capturedAt: "2026-12-02", importedAt: Date(timeIntervalSinceReferenceDate: 1),
                                       stats: LegacyStatsTests.sample)
        var backup = file([])
        backup.legacyStats = [record]
        try BackupValidator.validate(backup)
        #expect(try BackupFile.decode(backup.encoded()) == backup)

        var unknownPlayer = backup
        unknownPlayer.legacyStats![0].playerID = UUID()
        #expect(throws: BackupError.self) { try BackupValidator.validate(unknownPlayer) }
        var twice = backup
        var second = record
        second.id = UUID()
        twice.legacyStats!.append(second)
        #expect(throws: BackupError.self) { try BackupValidator.validate(twice) }
        var bad = backup
        bad.legacyStats![0].stats.matches.won = 99
        #expect(throws: BackupError.self) { try BackupValidator.validate(bad) }

        // A file from before the feature has no legacyStats key.
        let old = file([])
        let json = String(decoding: try old.encoded(), as: UTF8.self)
        #expect(!json.contains("legacyStats"))
        #expect(try BackupFile.decode(Data(json.utf8)).legacyStats == nil)
    }

    @Test func rejectsEmptyName() {
        var backup = file([])
        backup.players[0].name = "  "
        #expect(throws: BackupError.emptyPlayerName(players[0].id)) { try BackupValidator.validate(backup) }
    }

    @Test func checkoutSettingsOfAPlayer() throws {
        var backup = file([])
        backup.players[0].checkoutStyle = "chosen"
        backup.players[0].scoringNumber = 19
        backup.players[0].favouriteDouble = 25
        try BackupValidator.validate(backup)
        #expect(try BackupFile.decode(try backup.encoded()) == backup)
        var bad = backup
        bad.players[0].checkoutStyle = "magic"
        #expect(throws: BackupError.self) { try BackupValidator.validate(bad) }
        bad = backup
        bad.players[0].scoringNumber = 21
        #expect(throws: BackupError.self) { try BackupValidator.validate(bad) }
        bad = backup
        bad.players[0].favouriteDouble = 24
        #expect(throws: BackupError.self) { try BackupValidator.validate(bad) }
    }

    @Test func usualScoringTargetAndSuggestedTargets() throws {
        var game = try validGame()
        game.darts[0].suggestedTarget = "T20"
        game.darts[1].suggestedTarget = "D25"
        var backup = file([game])
        backup.players[0].usualScoringTarget = "T19"
        try BackupValidator.validate(backup)
        let decoded = try BackupFile.decode(try backup.encoded())
        #expect(decoded == backup)
        #expect(decoded.players[0].usualScoringTarget == "T19" && decoded.games[0].darts[1].suggestedTarget == "D25")

        for code in ["M", "BO", "T21", "X", "t20"] {
            var bad = backup
            bad.players[0].usualScoringTarget = code
            #expect(throws: BackupError.self) { try BackupValidator.validate(bad) }
            bad = backup
            bad.games[0].darts[0].suggestedTarget = code
            #expect(throws: BackupError.self) { try BackupValidator.validate(bad) }
        }
    }

    @Test func filesWithoutTheNewKeysDecode() throws {
        let json = try String(decoding: file([try validGame()]).encoded(), as: UTF8.self)
        #expect(!json.contains("usualScoringTarget") && !json.contains("suggestedTarget"), "Absent keys are not written")
    }
}

@Suite struct X01VisitLogTests {
    @Test func visitsWithBustAndCheckout() {
        let config = X01Config(startScore: 101, format: MatchFormat(legs: .firstTo(2)))
        let darts: [Segment] = [.triple(20), .single(1), .single(20),   // P0: 81 -> 20 left
                                .single(5), .miss, .bounceOut,         // P1: 5 -> 96 left
                                .triple(20),                           // P0: bust
                                .triple(20), .single(16), .double(10)] // P1: 96 checkout
        let log = X01Engine.visitLog(config: config, playerCount: 2, darts: darts)
        #expect(log.count == 4)
        #expect(log[0].visit.segments == [.triple(20), .single(1), .single(20)])
        #expect(log[0].visit.points == 81 && log[0].remainingAfter == 20)
        #expect(log[1].playerIndex == 1 && log[1].remainingAfter == 96)
        #expect(log[2].visit.isBust && log[2].visit.points == 0 && log[2].remainingAfter == 20 && log[2].visit.count == 1)
        #expect(log[2].visitIndex == 1)
        #expect(log[3].isCheckout && log[3].visit.points == 96 && log[3].remainingAfter == 0)
        #expect(log.allSatisfy { $0.isComplete })
    }

    @Test func openVisitAtTheEnd() {
        let log = X01Engine.visitLog(config: X01Config(), playerCount: 2, darts: [.triple(20), .single(20), .single(20), .single(1)])
        #expect(log.count == 2)
        #expect(!log[1].isComplete && log[1].visit.count == 1)
    }

    @Test func secondLegStartsWithItsIndex() {
        let config = X01Config(startScore: 40, format: MatchFormat(legs: .firstTo(2)))
        let log = X01Engine.visitLog(config: config, playerCount: 2, darts: [.double(20), .single(1)])
        #expect(log.map(\.legIndex) == [0, 1])
        #expect(log[1].playerIndex == 1)
    }
}

/// Makes a valid backup game of any mode from a dart log, with the positions from the engine.
func makeBackupGame<G: DartGame>(_ type: G.Type, config: G.Config, playerIDs: [UUID], darts segments: [Segment],
                                 suggestions: [String?] = []) throws -> BackupGame {
    var state = G(config: config, playerCount: playerIDs.count)
    var darts: [BackupDart] = []
    for (index, segment) in segments.enumerated() {
        let outcome = state.play(segment)
        let p = try #require(outcome).position
        var dart = BackupDart(id: UUID(), playerID: playerIDs[p.playerIndex], sequence: index, setIndex: p.setIndex,
                              legIndex: p.legIndex, visitIndex: p.visitIndex, dartInVisit: p.dartInVisit,
                              segment: segment.code, timestamp: Date(timeIntervalSinceReferenceDate: 800_000_000 + Double(index)))
        dart.suggestedTarget = index < suggestions.count ? suggestions[index] : nil
        darts.append(dart)
    }
    let configJSON = try JSONDecoder().decode(JSONValue.self, from: JSONEncoder().encode(config))
    return BackupGame(id: UUID(), mode: G.modeID, config: configJSON, playerIDs: playerIDs,
                      status: state.isFinished ? "completed" : "inProgress",
                      createdAt: Date(timeIntervalSinceReferenceDate: 799_999_999), updatedAt: .now,
                      completedAt: state.isFinished ? .now : nil,
                      winnerIDs: state.winnerIndices.map { playerIDs[$0] }, isImported: false, darts: darts)
}

@Suite struct TrainingBackupTests {
    let player = BackupPlayer(id: UUID(), name: "Sara", colorName: "blue", emoji: nil, createdAt: .now, isArchived: false)

    func roundTrip(_ game: BackupGame) throws {
        let backup = BackupFile(exportedAt: Date(timeIntervalSinceReferenceDate: 812_345_678), appVersion: "1.0 (1)",
                                players: [player], games: [game])
        try BackupValidator.validate(backup)
        let decoded = try BackupFile.decode(try backup.encoded())
        #expect(decoded == backup)
        try BackupValidator.validate(decoded)
    }

    @Test func drillGames() throws {
        let daily = DailyChallenge.config(forDay: 20261203)
        let darts = (0..<daily.totalDarts).map { _ in Segment.double(20) }
        let completed = try makeBackupGame(DrillState.self, config: daily, playerIDs: [player.id], darts: darts)
        #expect(completed.status == "completed" && completed.winnerIDs == [player.id])
        try roundTrip(completed)
        try roundTrip(try makeBackupGame(DrillState.self, config: ThreeDartChallenge.config(.hard, seed: 7),
                                         playerIDs: [player.id], darts: [.triple(20), .miss]))
    }

    @Test func checkoutTrainerGameThatEndsOnTheLimitInAVisit() throws {
        // Limit 6: 40 busts after 1 dart (T20 from 40), then 3 misses and 2 misses use the limit
        // in the middle of a visit. Then T15 S20 D8 finishes 81.
        let config = CheckoutTrainerConfig(numbers: [40, 81], dartLimit: 6)
        let darts: [Segment] = [.triple(20), .miss, .miss, .miss, .miss, .miss, .triple(15), .single(20), .double(8)]
        let game = try makeBackupGame(CheckoutTrainerState.self, config: config, playerIDs: [player.id], darts: darts,
                                      suggestions: [nil, "D20", "D20", "D20", "D20", "D20", "T15", "S20", "D8"])
        #expect(game.status == "completed")
        #expect(game.darts[5].dartInVisit == 1, "The limit ends the attempt after the 2nd dart of a visit")
        #expect(game.darts[6].legIndex == 1 && game.darts[6].dartInVisit == 0, "The next number starts a new visit")
        try roundTrip(game)

        var wrong = game
        wrong.darts[6].legIndex = 0
        let backup = BackupFile(exportedAt: .now, appVersion: "1.0 (1)", players: [player], games: [wrong])
        #expect(throws: BackupError.self) { try BackupValidator.validate(backup) }
    }

    @Test func scoringDrillGame() throws {
        let config = ScoringDrillConfig(visits: 3, targetAverage: 60)
        let darts = Array(repeating: Segment.single(20), count: 9)
        let game = try makeBackupGame(ScoringDrillState.self, config: config, playerIDs: [player.id], darts: darts)
        #expect(game.status == "completed")
        try roundTrip(game)
    }
}
