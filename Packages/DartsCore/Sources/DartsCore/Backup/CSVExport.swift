import Foundation

/// The CSV export (G8): 4 tables (games, legs, visits, darts) with a header row, made from the data of a backup.
///
/// - The fields follow RFC 4180: comma separated, CRLF line ends, quotes around a field with a comma,
///   a quote or a line break.
/// - Dates are ISO 8601 with the offset of `timeZone`.
/// - A row of a player uses the player name. The IDs connect the tables.
/// - X01 visits have the points under the X01 rules (0 for a bust) and the bust flag. The other modes have
///   no rule points in the visit table: the face total is there for all modes.
/// - The legs table has X01 legs only: one row for each player and leg with darts of the player. `won` is 1 for
///   the leg winner (a finish for a later place in play on is 0).
/// - A name that starts with `=`, `+`, `-` or `@` gets a `'` first, so that a spreadsheet does not read a formula.
public enum CSVExport {
    public struct Table: Hashable, Sendable {
        /// The file name, for example `darts.csv`.
        public var fileName: String
        public var text: String
    }

    public static func tables(from file: BackupFile, timeZone: TimeZone = .current) -> [Table] {
        var writer = Writer(file: file, timeZone: timeZone)
        writer.run()
        return [
            Table(fileName: "games.csv", text: writer.games.text),
            Table(fileName: "legs.csv", text: writer.legs.text),
            Table(fileName: "visits.csv", text: writer.visits.text),
            Table(fileName: "darts.csv", text: writer.darts.text),
        ]
    }

    /// One field: quoted if it contains a comma, a quote or a line break. A quote becomes two quotes.
    static func field(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    struct Rows {
        private(set) var text: String

        init(header: [String]) { text = header.joined(separator: ",") + "\r\n" }

        mutating func add(_ fields: [String]) {
            text += fields.map(CSVExport.field).joined(separator: ",") + "\r\n"
        }
    }

    private struct Writer {
        let file: BackupFile
        let dateFormatter: ISO8601DateFormatter
        let names: [UUID: String]

        var games = Rows(header: ["game_id", "mode", "status", "started", "completed", "players", "winners", "darts",
                                  "tournament_id"])
        var legs = Rows(header: ["game_id", "game_date", "start_score", "set", "leg", "player", "darts", "points",
                                 "average", "won"])
        var visits = Rows(header: ["game_id", "game_date", "mode", "player", "set", "leg", "visit", "darts",
                                   "dart_count", "face_total", "x01_points", "bust"])
        var darts = Rows(header: ["game_id", "game_date", "mode", "player", "set", "leg", "visit", "dart", "segment",
                                  "score", "suggested_target", "time", "banked"])

        init(file: BackupFile, timeZone: TimeZone) {
            self.file = file
            let formatter = ISO8601DateFormatter()
            formatter.timeZone = timeZone
            dateFormatter = formatter
            names = Dictionary(file.players.map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        }

        func date(_ date: Date?) -> String { date.map(dateFormatter.string(from:)) ?? "" }
        /// The player name. A name that a spreadsheet would read as a formula (`=`, `+`, `-`, `@`) gets a `'` first.
        func name(_ id: UUID) -> String {
            let name = names[id] ?? ""
            guard let first = name.first, "=+-@".contains(first) else { return name }
            return "'" + name
        }

        mutating func run() {
            for game in file.games.sorted(by: { $0.createdAt < $1.createdAt }) { add(game) }
        }

        mutating func add(_ game: BackupGame) {
            let id = game.id.uuidString
            let gameDate = date(game.completedAt ?? game.createdAt)
            games.add([id, game.mode, game.status, date(game.createdAt), date(game.completedAt),
                       game.playerIDs.map(name).joined(separator: " / "),
                       game.winnerIDs.map(name).joined(separator: " / "), "\(game.darts.count)",
                       game.tournament?.tournamentID.uuidString ?? ""])

            let sorted = game.darts.sorted { $0.sequence < $1.sequence }
            for dart in sorted {
                let segment = Segment(code: dart.segment)
                darts.add([id, gameDate, game.mode, name(dart.playerID), "\(dart.setIndex + 1)", "\(dart.legIndex + 1)",
                           "\(dart.visitIndex + 1)", "\(dart.dartInVisit + 1)", dart.segment,
                           segment.map { "\($0.score)" } ?? "", dart.suggestedTarget ?? "", date(dart.timestamp),
                           dart.banked == true ? "1" : ""])
            }

            // The visits: the darts of one player with the same set, leg and visit, in throw order.
            var groups: [[BackupDart]] = []
            for dart in sorted {
                if let last = groups.last?.last, last.playerID == dart.playerID, last.setIndex == dart.setIndex,
                   last.legIndex == dart.legIndex, last.visitIndex == dart.visitIndex {
                    groups[groups.count - 1].append(dart)
                } else {
                    groups.append([dart])
                }
            }
            // The X01 visits of each player, in the same order as the groups of that player.
            var x01Visits: [UUID: [X01VisitSummary]] = [:]
            var startScores: [UUID: Int] = [:]
            if game.mode == X01State.modeID, let analysis = analyze(game, darts: sorted),
               let config = try? JSONDecoder().decode(X01Config.self, from: (try? JSONEncoder().encode(game.config)) ?? Data()) {
                for player in analysis.players { x01Visits[player.playerID] = player.x01Visits }
                for (index, playerID) in game.playerIDs.enumerated() {
                    if let scores = config.startScores, scores.indices.contains(index) {
                        startScores[playerID] = scores[index]
                    } else {
                        startScores[playerID] = config.startScore
                    }
                }
            }
            var visitIndex: [UUID: Int] = [:]
            var legRows: [LegKey: (darts: Int, points: Int, won: Bool)] = [:]
            var legOrder: [LegKey] = []
            for group in groups {
                let first = group[0]
                let segments = group.compactMap { Segment(code: $0.segment) }
                var points = "", bust = ""
                let index = visitIndex[first.playerID, default: 0]
                visitIndex[first.playerID] = index + 1
                if let summaries = x01Visits[first.playerID], index < summaries.count {
                    let summary = summaries[index]
                    points = "\(summary.points)"
                    bust = summary.isBust ? "1" : "0"
                    let key = LegKey(player: first.playerID, set: first.setIndex, leg: first.legIndex)
                    if legRows[key] == nil { legOrder.append(key) }
                    var leg = legRows[key] ?? (0, 0, false)
                    leg.darts += group.count
                    leg.points += summary.points
                    leg.won = leg.won || summary.winsLeg
                    legRows[key] = leg
                }
                visits.add([id, gameDate, game.mode, name(first.playerID), "\(first.setIndex + 1)", "\(first.legIndex + 1)",
                            "\(first.visitIndex + 1)", group.map(\.segment).joined(separator: " "), "\(group.count)",
                            "\(segments.reduce(0) { $0 + $1.score })", points, bust])
            }
            let ordered = legOrder.sorted { ($0.set, $0.leg) < ($1.set, $1.leg) }
            for key in ordered {
                guard let leg = legRows[key] else { continue }
                let average = leg.darts > 0 ? Double(leg.points) / Double(leg.darts) * 3 : 0
                legs.add([id, gameDate, startScores[key.player].map { "\($0)" } ?? "", "\(key.set + 1)", "\(key.leg + 1)",
                          name(key.player), "\(leg.darts)", "\(leg.points)", String(format: "%.2f", average),
                          leg.won ? "1" : "0"])
            }
        }

        struct LegKey: Hashable {
            var player: UUID
            var set: Int
            var leg: Int
        }

        func analyze(_ game: BackupGame, darts: [BackupDart]) -> GameAnalysis? {
            let segments = darts.compactMap { Segment(code: $0.segment) }
            guard segments.count == darts.count, let data = try? JSONEncoder().encode(game.config) else { return nil }
            return GameAnalysis.analyze(StatsGameInput(id: game.id, modeID: game.mode, configData: data,
                                                       playerIDs: game.playerIDs, date: game.completedAt ?? game.createdAt,
                                                       darts: segments,
                                                       banks: Set(darts.indices.filter { darts[$0].banked == true })))
        }
    }
}
