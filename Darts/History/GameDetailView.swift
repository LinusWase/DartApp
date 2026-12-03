import DartsCore
import SwiftData
import SwiftUI

/// The details of one game: final scoreboard, legs and every visit.
struct GameDetailView: View {
    let game: Game
    let onResume: () -> Void
    let onDelete: () -> Void

    @Query private var players: [Player]
    @State private var confirmDelete = false

    var body: some View {
        Group {
            if game.mode == .x01 {
                switch Self.load(game) {
                case .success(let data):
                    content(data)
                case .failure(let error):
                    ContentUnavailableView("Cannot Show Game", systemImage: "exclamationmark.triangle",
                                           description: Text(error.localizedDescription))
                }
            } else {
                switch OtherGameDetail.load(game) {
                case .success(let detail):
                    OtherGameDetailList(game: game, detail: detail, players: snapshots, onResume: onResume)
                case .failure(let error):
                    ContentUnavailableView("Cannot Show Game", systemImage: "exclamationmark.triangle",
                                           description: Text(error.localizedDescription))
                }
            }
        }
        .navigationTitle(game.createdAt.formatted(date: .abbreviated, time: .shortened))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if game.canDeleteFromHistory {
                ToolbarItem(placement: .destructiveAction) {
                    Button("Delete", systemImage: "trash", role: .destructive) { confirmDelete = true }
                        .deleteGameConfirmation(game.deleteTitle(playerNames: snapshots.map(\.name)),
                                                isPresented: $confirmDelete, onDelete: onDelete)
                }
            }
        }
    }

    private struct Loaded {
        var config: X01Config
        var state: X01State
        var visits: [X01VisitRecord]
    }

    private static func load(_ game: Game) -> Result<Loaded, any Error> {
        Result {
            let config = try game.x01Config()
            let segments = try game.segments(of: game.sortedDarts)
            let count = game.playerIDs.count
            return Loaded(config: config,
                          state: X01Engine.replay(config: config, playerCount: count, darts: segments),
                          visits: X01Engine.visitLog(config: config, playerCount: count, darts: segments))
        }
    }

    private var snapshots: [PlayerSnapshot] {
        let byID = Dictionary(players.map { ($0.id, PlayerSnapshot($0)) }, uniquingKeysWith: { first, _ in first })
        return game.playerIDs.map { byID[$0] ?? .unknown(id: $0) }
    }

    private func content(_ data: Loaded) -> some View {
        let names = snapshots
        let hasSets = data.config.format.sets != nil
        return List {
            Section {
                LabeledContent("Game", value: data.config.summary)
                LabeledContent("Status", value: game.status == .completed ? "Completed" : "In progress")
                if game.status == .inProgress {
                    Button("Resume Game", systemImage: "play.fill", action: onResume)
                }
            }

            Section("Players") {
                ForEach(names.indices, id: \.self) { index in
                    let player = data.state.players[index]
                    HStack(spacing: 12) {
                        PlayerAvatarView(player: names[index], size: 32)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(names[index].name).font(.headline)
                                if let place = data.state.place(of: index) { PlaceBadge(place: place) }
                            }
                            Text(playerLine(player, hasSets: hasSets))
                                .font(.caption).foregroundStyle(.secondary).monospacedDigit()
                        }
                        Spacer()
                        if game.status == .inProgress {
                            Text("\(player.remaining)").font(.title3.bold()).monospacedDigit()
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }

            if !data.state.legResults.isEmpty {
                Section("Legs") {
                    let results = data.state.legResults
                    ForEach(Array(results.enumerated()), id: \.offset) { offset, leg in
                        // A leg that continued after a match win has a second finisher: show the place.
                        let continued = offset > 0 && results[offset - 1].setIndex == leg.setIndex
                            && results[offset - 1].legIndex == leg.legIndex
                        let place = continued ? data.state.place(of: leg.winnerIndex).map { " (\(ordinal($0)) place)" } ?? "" : ""
                        LabeledContent {
                            Text("\(leg.winnerDarts) darts · \(leg.checkout) out").monospacedDigit()
                        } label: {
                            Text(legTitle(set: leg.setIndex, leg: leg.legIndex, hasSets: hasSets)
                                 + " · " + names[leg.winnerIndex].name + place)
                        }
                    }
                }
            }

            ForEach(legGroups(data.visits), id: \.key) { group in
                Section(legTitle(set: group.set, leg: group.leg, hasSets: hasSets) + " · Visits") {
                    ForEach(Array(group.visits.enumerated()), id: \.offset) { _, record in
                        VisitRow(record: record, playerName: names[record.playerIndex].name)
                    }
                }
            }
        }
    }

    private func playerLine(_ player: X01PlayerState, hasSets: Bool) -> String {
        var parts: [String] = []
        if hasSets { parts.append("Sets \(player.setsWon)") }
        parts.append("Legs \(player.totalLegsWon)")
        parts.append(player.matchDarts == 1 ? "1 dart" : "\(player.matchDarts) darts")
        if let average = player.threeDartAverage {
            parts.append("Avg " + average.formatted(.number.precision(.fractionLength(1))))
        }
        return parts.joined(separator: " · ")
    }

    private func legTitle(set: Int, leg: Int, hasSets: Bool) -> String {
        hasSets ? "Set \(set + 1) Leg \(leg + 1)" : "Leg \(leg + 1)"
    }

    private struct LegGroup {
        var set: Int
        var leg: Int
        var visits: [X01VisitRecord]
        var key: String { "\(set)-\(leg)" }
    }

    private func legGroups(_ visits: [X01VisitRecord]) -> [LegGroup] {
        var groups: [LegGroup] = []
        for record in visits {
            if let last = groups.last, last.set == record.setIndex, last.leg == record.legIndex {
                groups[groups.count - 1].visits.append(record)
            } else {
                groups.append(LegGroup(set: record.setIndex, leg: record.legIndex, visits: [record]))
            }
        }
        return groups
    }
}

/// One visit in the history: round, player, darts, points and remaining score.
private struct VisitRow: View {
    let record: X01VisitRecord
    let playerName: String

    var body: some View {
        HStack(spacing: 8) {
            Text("R\(record.visitIndex + 1)")
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary).frame(width: 30, alignment: .leading)
            Text(playerName).lineLimit(1)
            Spacer()
            Text(record.visit.segments.map(\.label).joined(separator: " · "))
                .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            Text(record.visit.isBust ? "BUST" : "\(record.visit.points)")
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .foregroundStyle(record.visit.isBust ? .red : (record.isCheckout ? Color.accentColor : .primary))
                .frame(minWidth: 40, alignment: .trailing)
            Text("\(record.remainingAfter)")
                .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                .frame(minWidth: 34, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        var text = "Round \(record.visitIndex + 1), \(playerName), "
        text += record.visit.segments.map(\.spokenName).joined(separator: ", ")
        text += record.visit.isBust ? ", bust" : ", \(record.visit.points) points"
        text += record.isCheckout ? ", checkout" : ", \(record.remainingAfter) left"
        return text
    }
}
