import DartsCore
import SwiftUI

/// The history data of the games other than X01 and training.
struct OtherGameDetail {
    struct Standing {
        var playerIndex: Int
        var place: Int?
        var line: String
    }

    struct VisitLine {
        var round: Int
        var playerIndex: Int
        var darts: String
        var result: String
    }

    var summary: String
    var standings: [Standing]
    var visits: [VisitLine]

    static func load(_ game: Game) -> Result<OtherGameDetail, any Error> {
        Result {
            let sorted = game.sortedDarts
            let segments = try game.segments(of: sorted)
            let count = game.playerIDs.count
            switch game.mode {
            case .cricket:
                let config: CricketConfig = try game.decodedConfig()
                let state = CricketState.replay(config: config, playerCount: count, darts: segments)
                let log = CricketState.visitLog(config: config, playerCount: count, darts: segments)
                return OtherGameDetail(
                    summary: config.summary,
                    standings: state.players.indices.map { i in
                        let p = state.players[i]
                        let mpr = p.marksPerRound ?? 0
                        return Standing(playerIndex: i, place: state.place(of: i),
                                        line: "\(p.points) points · \(p.closingMarks) of 21 marks · MPR "
                                            + mpr.formatted(.number.precision(.fractionLength(2))))
                    },
                    visits: log.map { record in
                        let marks = record.segments.reduce(0) { $0 + CricketTarget.marks(of: $1) }
                        return VisitLine(round: record.visitIndex, playerIndex: record.playerIndex,
                                         darts: record.segments.map(\.label).joined(separator: " · "),
                                         result: "\(marks) marks" + (record.points > 0 ? " · +\(record.points)" : ""))
                    })
            case .shanghai:
                let config: ShanghaiConfig = try game.decodedConfig()
                let state = ShanghaiState.replay(config: config, playerCount: count, darts: segments)
                let log = ShanghaiState.visitLog(config: config, playerCount: count, darts: segments)
                return OtherGameDetail(
                    summary: config.summary + (state.shanghaiPlayerIndex != nil ? " · Shanghai!" : ""),
                    standings: state.players.indices.map { i in
                        Standing(playerIndex: i, place: state.place(of: i),
                                 line: "Total \(state.players[i].total) · \(state.players[i].darts) darts")
                    },
                    visits: log.map { record in
                        VisitLine(round: record.visitIndex, playerIndex: record.playerIndex,
                                  darts: record.segments.map(\.label).joined(separator: " · "), result: "+\(record.points)")
                    })
            case .colours:
                let config: ColoursConfig = try game.decodedConfig()
                let state = ColoursState.replay(config: config, playerCount: count, darts: segments)
                let log = ColoursState.visitLog(config: config, playerCount: count, darts: segments)
                return OtherGameDetail(
                    summary: config.summary,
                    standings: state.players.indices.map { i in
                        Standing(playerIndex: i, place: state.place(of: i),
                                 line: "Total \(state.players[i].total) · \(state.players[i].darts) darts")
                    },
                    visits: log.map { record in
                        VisitLine(round: record.visitIndex, playerIndex: record.playerIndex,
                                  darts: state.colours[record.visitIndex].title + ": "
                                      + record.segments.map(\.label).joined(separator: " · "),
                                  result: "+\(record.points)")
                    })
            case .klockan:
                let config: KlockanConfig = try game.decodedConfig()
                let state = KlockanState.replay(config: config, playerCount: count, darts: segments)
                let log = KlockanState.visitLog(config: config, playerCount: count, darts: segments)
                return OtherGameDetail(
                    summary: config.summary,
                    standings: state.players.indices.map { i in
                        let p = state.players[i]
                        let line = p.finishedAfterDarts.map { "Finished in \($0) darts" }
                            ?? "Next target \(klockanTargetText(p.target)) · \(p.darts) darts"
                        return Standing(playerIndex: i, place: state.place(of: i), line: line)
                    },
                    visits: log.map { record in
                        VisitLine(round: record.visitIndex, playerIndex: record.playerIndex,
                                  darts: record.segments.map(\.label).joined(separator: " · "),
                                  result: record.points == 1 ? "1 hit" : "\(record.points) hits")
                    })
            case .showdown:
                let config: ShowdownConfig = try game.decodedConfig()
                let state = ShowdownState.replay(config: config, playerCount: count, darts: segments)
                let log = ShowdownState.visitLog(config: config, playerCount: count, darts: segments)
                return OtherGameDetail(
                    summary: config.summary,
                    standings: state.players.indices.map { i in
                        let p = state.players[i]
                        let line = p.finishedAfterDarts.map { "Finished in \($0) darts" }
                            ?? "Next target \(klockanTargetText(p.target)) · \(p.darts) darts"
                        return Standing(playerIndex: i, place: state.place(of: i), line: line)
                    },
                    visits: log.map { record in
                        VisitLine(round: record.visitIndex, playerIndex: record.playerIndex,
                                  darts: config.twist(round: record.visitIndex).title + ": "
                                      + record.segments.map(\.label).joined(separator: " · "),
                                  result: record.points == 1 ? "1 hit" : "\(record.points) hits")
                    })
            case .checkoutClash:
                let config: CheckoutClashConfig = try game.decodedConfig()
                let state = CheckoutClashState.replay(config: config, playerCount: count, darts: segments)
                // Replay one visit at a time, so that each line can show the score left.
                var replay = CheckoutClashState(config: config, playerCount: count)
                var visits: [VisitLine] = []
                for record in CheckoutClashState.visitLog(config: config, playerCount: count, darts: segments) {
                    for segment in record.segments { replay.play(segment) }
                    let left = replay.players[record.playerIndex].results[record.visitIndex]?.left
                    let busted = record.points == 0 && record.segments.contains { $0.score > 0 }
                    let result = left.map { $0 == 0 ? "Checkout" : (busted ? "Bust" : "\($0) left") } ?? ""
                    visits.append(VisitLine(round: record.visitIndex, playerIndex: record.playerIndex,
                                            darts: "\(state.targets[record.visitIndex]): "
                                                + record.segments.map(\.label).joined(separator: " · "),
                                            result: result))
                }
                return OtherGameDetail(
                    summary: config.summary,
                    standings: state.players.indices.map { i in
                        let p = state.players[i]
                        let checkouts = p.results.filter { $0?.isCheckout == true }.count
                        return Standing(playerIndex: i, place: state.place(of: i),
                                        line: (p.total == 1 ? "1 point" : "\(p.total) points")
                                            + " · " + (checkouts == 1 ? "1 checkout" : "\(checkouts) checkouts"))
                    },
                    visits: visits)
            case .cartographer:
                let config: CartographerConfig = try game.decodedConfig()
                let state = CartographerState.replay(config: config, playerCount: count, darts: segments)
                // Replay one visit at a time, so that each line can show the claimed wedges.
                var replay = CartographerState(config: config, playerCount: count)
                var visits: [VisitLine] = []
                for record in CartographerState.visitLog(config: config, playerCount: count, darts: segments) {
                    var claims: [Int] = []
                    for segment in record.segments {
                        replay.play(segment)
                        if let number = replay.lastClaimedNumber { claims.append(number) }
                    }
                    let marks = record.points == 1 ? "1 mark" : "\(record.points) marks"
                    visits.append(VisitLine(round: record.visitIndex, playerIndex: record.playerIndex,
                                            darts: record.segments.map(\.label).joined(separator: " · "),
                                            result: claims.isEmpty ? marks
                                                : "claims " + claims.map(String.init).joined(separator: ", ")))
                }
                return OtherGameDetail(
                    summary: config.summary(playerCount: count),
                    standings: state.marks.indices.map { i in
                        let wedges = state.wedges(of: i).count
                        return Standing(playerIndex: i, place: state.place(of: i),
                                        line: "Chain \(state.longestChain(of: i)) · "
                                            + (wedges == 1 ? "1 wedge" : "\(wedges) wedges"))
                    },
                    visits: visits)
            case .doubleOrNothing:
                let config: DoubleOrNothingConfig = try game.decodedConfig()
                // Replay with the banks, one dart at a time, so that each line can show how the visit ended.
                var state = DoubleOrNothingState(config: config, playerCount: count)
                var visits: [VisitLine] = []
                var darts: [Segment] = []
                for (dart, segment) in zip(sorted, segments) {
                    let player = state.currentPlayerIndex
                    let round = state.round
                    guard state.play(segment) != nil else { break }
                    if dart.bankedAfter { state.bank() }
                    darts.append(segment)
                    guard state.currentVisit.count == 0, let visit = state.players[player].lastVisit else { continue }
                    let result = visit.isBust ? "Lost" : visit.points > 0 ? "Bank \(visit.points)" : "0"
                    visits.append(VisitLine(round: round, playerIndex: player,
                                            darts: darts.map(\.label).joined(separator: " · "), result: result))
                    darts = []
                }
                if !darts.isEmpty {
                    visits.append(VisitLine(round: state.round, playerIndex: state.currentPlayerIndex,
                                            darts: darts.map(\.label).joined(separator: " · "), result: "Pot \(state.pot)"))
                }
                return OtherGameDetail(
                    summary: config.summary,
                    standings: state.players.indices.map { i in
                        Standing(playerIndex: i, place: state.place(of: i),
                                 line: "Total \(state.players[i].total) · \(state.players[i].banks) banks · "
                                     + "best \(state.players[i].bestBank)")
                    },
                    visits: visits)
            case .heist:
                let config: HeistConfig = try game.decodedConfig()
                let state = HeistState.replay(config: config, playerCount: count, darts: segments)
                // Replay one visit at a time, so that each line can show the lock.
                var replay = HeistState(config: config, playerCount: count)
                var visits: [VisitLine] = []
                for record in HeistState.visitLog(config: config, playerCount: count, darts: segments) {
                    let lock = replay.currentTarget.map(heistTargetText) ?? ""
                    var opened = 0
                    for segment in record.segments {
                        replay.play(segment)
                        if replay.lastOpenedLock != nil { opened += 1 }
                    }
                    let marks = record.points == 1 ? "1 mark" : "\(record.points) marks"
                    visits.append(VisitLine(round: record.visitIndex, playerIndex: record.playerIndex,
                                            darts: "Lock \(lock): " + record.segments.map(\.label).joined(separator: " · "),
                                            result: opened > 0 ? marks + " · open" : marks))
                }
                let result = state.isCracked ? "Vault cracked" : state.isOver ? "Alarm" : "In progress"
                return OtherGameDetail(
                    summary: config.summary + " · " + result,
                    standings: state.darts.indices.map { i in
                        Standing(playerIndex: i, place: state.place(of: i),
                                 line: "\(state.lockIndex) of \(state.targets.count) locks · alarm \(state.alarm) · "
                                     + (state.darts[i] == 1 ? "1 dart" : "\(state.darts[i]) darts"))
                    },
                    visits: visits)
            case .treben:
                let config: TrebenConfig = try game.decodedConfig()
                let state = TrebenState.replay(config: config, playerCount: count, darts: segments)
                // Replay one visit at a time, so that each line can show the result of the visit.
                var replay = TrebenState(config: config, playerCount: count)
                var visits: [VisitLine] = []
                for record in TrebenState.visitLog(config: config, playerCount: count, darts: segments) {
                    let target = replay.scoreToBeat
                    for segment in record.segments { replay.play(segment) }
                    let player = replay.players[record.playerIndex]
                    let result: String = switch record.segments.count < 3 ? nil : player.lastResult {
                    case .setTarget: "\(record.points) · first score"
                    case .beat: "\(record.points) · beat \(target ?? 0)"
                    case .lostLife: "\(record.points) · " + (player.isOut ? "out" : "lost a life")
                    case .notBeaten: "\(record.points) · did not beat \(target ?? 0)"
                    case nil: "\(record.points)"
                    }
                    visits.append(VisitLine(round: record.visitIndex, playerIndex: record.playerIndex,
                                            darts: record.segments.map(\.label).joined(separator: " · "), result: result))
                }
                return OtherGameDetail(
                    summary: config.summary,
                    standings: state.players.indices.map { i in
                        let p = state.players[i]
                        let lives = p.lives == 1 ? "1 life left" : "\(p.lives) lives left"
                        let status = config.variant == .kingOfTheHill
                            ? (p.points == 1 ? "1 point" : "\(p.points) points") + " · best streak \(p.bestStreak)"
                            : (p.isOut ? "Out" : lives)
                        return Standing(playerIndex: i, place: state.place(of: i), line: status + " · \(p.darts) darts")
                    },
                    visits: visits)
            case .drill:
                let config: DrillConfig = try game.decodedConfig()
                let state = DrillState.replay(config: config, playerCount: count, darts: segments)
                var index = 0
                return OtherGameDetail(
                    summary: config.summary,
                    standings: [Standing(playerIndex: 0, place: nil,
                                         line: "\(state.score) of \(config.maximumScore) points · "
                                             + TrainingText.rate(state.exactHits, of: state.dartCount) + " target hits")],
                    visits: DrillState.visitLog(config: config, playerCount: count, darts: segments).map { record in
                        let targets = record.segments.indices.map { _ in
                            defer { index += 1 }
                            return state.target(ofDart: index).label
                        }
                        let unique = targets.reduce(into: [String]()) { if $0.last != $1 { $0.append($1) } }
                        return VisitLine(round: record.visitIndex, playerIndex: 0,
                                         darts: "at " + unique.joined(separator: "/") + ": "
                                             + record.segments.map(\.label).joined(separator: " · "),
                                         result: "+\(record.points)")
                    })
            case .checkoutTrainer:
                let config: CheckoutTrainerConfig = try game.decodedConfig()
                let state = CheckoutTrainerState.replay(config: config, playerCount: count, darts: segments)
                return OtherGameDetail(
                    summary: config.summary,
                    standings: [Standing(playerIndex: 0, place: nil,
                                         line: "\(state.finishedCount) of \(state.attempts.count) finished")],
                    visits: CheckoutTrainerState.visitLog(config: config, playerCount: count, darts: segments).map { record in
                        let attempt = state.attempts.indices.contains(record.legIndex) ? state.attempts[record.legIndex] : nil
                        return VisitLine(round: record.visitIndex, playerIndex: 0,
                                         darts: "\(config.numbers[record.legIndex]): "
                                             + record.segments.map(\.label).joined(separator: " · "),
                                         result: attempt.map { $0.finished ? "Finished" : "Not finished" } ?? "")
                    })
            case .scoringDrill:
                let config: ScoringDrillConfig = try game.decodedConfig()
                let state = ScoringDrillState.replay(config: config, playerCount: count, darts: segments)
                return OtherGameDetail(
                    summary: config.summary,
                    standings: [Standing(playerIndex: 0, place: nil,
                                         line: "Average " + (state.average.map(TrainingText.decimal) ?? "–")
                                             + (state.isOver ? (state.isBeaten ? " · target beaten" : " · target not beaten") : ""))],
                    visits: ScoringDrillState.visitLog(config: config, playerCount: count, darts: segments).map { record in
                        VisitLine(round: record.visitIndex, playerIndex: 0,
                                  darts: record.segments.map(\.label).joined(separator: " · "), result: "\(record.points)")
                    })
            case .x01, nil:
                throw GameDataError.unknownMode(game.modeRaw)
            }
        }
    }
}

/// The detail list of a Cricket, Shanghai or Klockan game.
struct OtherGameDetailList: View {
    let game: Game
    let detail: OtherGameDetail
    let players: [PlayerSnapshot]
    let onResume: () -> Void

    var body: some View {
        List {
            Section {
                LabeledContent("Game", value: detail.summary)
                LabeledContent("Status", value: game.status == .completed ? "Completed" : "In progress")
                if game.status == .inProgress {
                    Button("Resume Game", systemImage: "play.fill", action: onResume)
                }
            }
            Section("Players") {
                ForEach(detail.standings.sorted { ($0.place ?? 99, $0.playerIndex) < ($1.place ?? 99, $1.playerIndex) },
                        id: \.playerIndex) { standing in
                    HStack(spacing: 12) {
                        PlayerAvatarView(player: players[standing.playerIndex], size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(players[standing.playerIndex].name).font(.headline)
                                if let place = standing.place { PlaceBadge(place: place) }
                            }
                            Text(standing.line).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            Section("Visits") {
                ForEach(Array(detail.visits.enumerated()), id: \.offset) { _, visit in
                    HStack(spacing: 8) {
                        // With one player, the row has room for "Round 1" and needs no name.
                        if players.count == 1 {
                            Text("Round \(visit.round + 1)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        } else {
                            Text("R\(visit.round + 1)")
                                .font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 30, alignment: .leading)
                                .accessibilityLabel("Round \(visit.round + 1)")
                            Text(players[visit.playerIndex].name).lineLimit(1)
                        }
                        Spacer()
                        Text(visit.darts).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        Text(visit.result).font(.subheadline.weight(.semibold).monospacedDigit())
                            .frame(minWidth: 60, alignment: .trailing)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
