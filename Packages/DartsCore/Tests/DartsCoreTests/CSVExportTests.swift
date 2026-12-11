import Foundation
import Testing
@testable import DartsCore

/// The CSV export (G8). The tests check the text in memory; they read no files.
@Suite struct CSVExportTests {
    let anna = BackupPlayer(id: UUID(), name: "Anna", colorName: "green", emoji: nil, createdAt: .now, isArchived: false)
    let erik = BackupPlayer(id: UUID(), name: "Erik, \"the Fox\"", colorName: "orange", emoji: nil, createdAt: .now,
                            isArchived: false)

    func lines(_ table: CSVExport.Table) -> [String] {
        table.text.components(separatedBy: "\r\n").filter { !$0.isEmpty }
    }

    @Test func fieldsAreQuoted() {
        #expect(CSVExport.field("T20") == "T20")
        #expect(CSVExport.field("a,b") == "\"a,b\"")
        #expect(CSVExport.field("say \"hi\"") == "\"say \"\"hi\"\"\"")
        #expect(CSVExport.field("two\nlines") == "\"two\nlines\"")
    }

    @Test func x01Tables() throws {
        // 101, Double Out. Anna: T20 T20 is a bust after 2 darts. Erik: 20 20 20. Anna: T20 1 D20 wins.
        let game = try makeBackupGame(config: X01Config(startScore: 101), playerIDs: [anna.id, erik.id],
                                      darts: [.triple(20), .triple(20), .single(20), .single(20), .single(20),
                                              .triple(20), .single(1), .double(20)])
        let file = BackupFile(exportedAt: .now, appVersion: "1.0", players: [anna, erik], games: [game])
        let tables = CSVExport.tables(from: file, timeZone: TimeZone(identifier: "UTC")!)
        #expect(tables.map(\.fileName) == ["games.csv", "legs.csv", "visits.csv", "darts.csv"])
        #expect(tables.allSatisfy { $0.text.hasSuffix("\r\n") })

        let games = lines(tables[0])
        #expect(games.count == 2)
        #expect(games[1].contains(",x01,completed,") && games[1].contains(",\"Anna / Erik, \"\"the Fox\"\"\","))
        #expect(games[1].contains(",8,"), "8 darts")

        let visits = lines(tables[2])
        #expect(visits[0] == "game_id,game_date,mode,player,set,leg,visit,darts,dart_count,face_total,x01_points,bust")
        #expect(visits.count == 4)
        #expect(visits[1].hasSuffix(",Anna,1,1,1,T20 T20,2,120,0,1"), "The bust scores 0")
        #expect(visits[2].hasSuffix(",1,1,1,S20 S20 S20,3,60,60,0"))
        #expect(visits[3].hasSuffix(",Anna,1,1,2,T20 S1 D20,3,101,101,0"))

        let legs = lines(tables[1])
        #expect(legs.count == 3)
        #expect(legs[1].hasSuffix(",101,1,1,Anna,5,101,60.60,1"))
        #expect(legs[2].hasSuffix(",101,1,1,\"Erik, \"\"the Fox\"\"\",3,60,60.00,0"))

        let darts = lines(tables[3])
        #expect(darts.count == 9)
        #expect(darts[0] == "game_id,game_date,mode,player,set,leg,visit,dart,segment,score,suggested_target,time,banked")
        #expect(darts[8].contains(",Anna,1,1,2,3,D20,40,,"))
    }

    @Test func otherModesHaveNoRulePointsOrLegs() throws {
        let game = try makeBackupGame(ShanghaiState.self, config: ShanghaiConfig(rounds: 1), playerIDs: [anna.id],
                                      darts: [.single(1), .miss, .bounceOut])
        let file = BackupFile(exportedAt: .now, appVersion: "1.0", players: [anna], games: [game])
        let tables = CSVExport.tables(from: file)
        #expect(lines(tables[1]).count == 1, "Only the header")
        #expect(lines(tables[2])[1].hasSuffix(",shanghai,Anna,1,1,1,S1 M BO,3,1,,"))
        #expect(lines(tables[3]).count == 4)
    }

    @Test func playOnFinishIsNoWin() throws {
        // 3 players at 50: Anna wins with the bull, then Erik finishes for 2nd place with the bull.
        let sara = BackupPlayer(id: UUID(), name: "=Sara", colorName: "blue", emoji: nil, createdAt: .now, isArchived: false)
        let game = try makeBackupGame(config: X01Config(startScore: 50), playerIDs: [anna.id, erik.id, sara.id],
                                      darts: [.bull, .bull])
        let file = BackupFile(exportedAt: .now, appVersion: "1.0", players: [anna, erik, sara], games: [game])
        let legs = lines(CSVExport.tables(from: file)[1])
        #expect(legs.count == 3)
        #expect(legs[1].contains(",Anna,1,50,") && legs[1].hasSuffix(",1"))
        #expect(legs[2].contains("the Fox") && legs[2].hasSuffix(",0"), "A finish for 2nd place is no won leg")
        #expect(lines(CSVExport.tables(from: file)[0])[1].contains("'=Sara"), "No formula in a spreadsheet")

        // The bull finish achievement is for the leg winner only.
        let input = StatsGameInput(id: game.id, modeID: "x01", configData: try JSONEncoder().encode(game.config),
                                   playerIDs: game.playerIDs, date: .now, darts: [.bull, .bull])
        let analysis = try #require(GameAnalysis.analyze(input))
        let annaRecords = PersonalRecords.detect(playerID: anna.id, analyses: [analysis])
        let erikRecords = PersonalRecords.detect(playerID: erik.id, analyses: [analysis])
        #expect(annaRecords.events.contains { $0.kind == .firstBullCheckout })
        #expect(!erikRecords.events.contains { $0.kind == .firstBullCheckout })
    }

    @Test func emptyFileHasHeaders() {
        let tables = CSVExport.tables(from: BackupFile(exportedAt: .now, appVersion: "1.0", players: [], games: []))
        #expect(tables.allSatisfy { lines($0).count == 1 })
    }
}
