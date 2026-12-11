import DartsCore
import SwiftUI

/// All statistics of the game type, for each selected player.
struct AllStatsView: View {
    let report: StatsReport
    let names: StatsPlayers

    var body: some View {
        List {
            let items = StatsCatalog.items(for: report.filter.gameType)
            if report.players.count == 1, let stats = report.players.first {
                ForEach(items) { item in
                    LabeledContent(item.title, value: item.text(for: stats))
                        .monospacedDigit()
                }
            } else {
                ComparisonTable(items: items, players: report.players, names: names)
            }
        }
        .navigationTitle("All Statistics")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The per-number details of the mode: double hit rates (X01), marks per target (Cricket),
/// hit % per number (Shanghai) or per target (Klockan).
struct ModeDetailsView: View {
    let report: StatsReport
    let names: StatsPlayers

    private struct Row: Identifiable {
        let id: String
        let title: String
        let value: (PlayerStats) -> String
    }

    private func percent(_ value: Double?) -> String {
        value.map { StatItem.format($0, .percent) } ?? "–"
    }

    private var rows: [Row] {
        switch report.filter.gameType {
        case .x01Combined, .x01:
            return ((1...20).reversed().map { $0 } + [25]).map { n in
                Row(id: "d\(n)", title: n == 25 ? "Bull" : "D\(n)") { stats in
                    let attempts = stats.x01.doubleAttempts[n]
                    return attempts == 0 ? "–" : "\(percent(stats.doubleHitRate(n))) (\(stats.x01.doubleHits[n])/\(attempts))"
                }
            }
        case .cricket:
            return CricketTarget.numbers.indices.map { i in
                let number = CricketTarget.numbers[i]
                return Row(id: "t\(number)", title: number == 25 ? "Bull" : "\(number)") { "\($0.cricket.marksPerTarget[i])" }
            }
        case .shanghai:
            return (1...20).map { n in
                Row(id: "s\(n)", title: "\(n)") { percent($0.shanghaiHitPercentage(n)) }
            }
        case .klockan:
            return (1...KlockanState.bullTarget).map { n in
                Row(id: "k\(n)", title: klockanTargetText(n)) { percent($0.klockanHitPercentage(n)) }
            }
        case .treben, .colours, .showdown, .checkoutClash, .cartographer, .heist, .doubleOrNothing, .all:
            return []
        }
    }

    var body: some View {
        List {
            Section {
                ScrollView(.horizontal) {
                    Grid(alignment: .trailing, horizontalSpacing: 16, verticalSpacing: 8) {
                        GridRow {
                            Text("").gridColumnAlignment(.leading)
                            ForEach(report.players, id: \.playerID) {
                                Text(names.name($0.playerID)).font(.caption.weight(.semibold))
                            }
                        }
                        Divider()
                        ForEach(rows) { row in
                            GridRow {
                                Text(row.title).font(.subheadline.monospacedDigit()).gridColumnAlignment(.leading)
                                ForEach(report.players, id: \.playerID) { stats in
                                    Text(row.value(stats)).font(.subheadline.monospacedDigit())
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
            } footer: {
                Text(footer)
            }
        }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var title: String {
        switch report.filter.gameType {
        case .x01Combined, .x01: "Double Hit Rates"
        case .cricket: "Marks per Target"
        case .shanghai: "Hit % per Number"
        case .klockan: "Hit % per Target"
        case .treben, .colours, .showdown, .checkoutClash, .cartographer, .heist, .doubleOrNothing, .all: ""
        }
    }

    private var footer: String {
        switch report.filter.gameType {
        case .x01Combined, .x01: "Darts at a finish that aimed at each double, and how many hit it."
        case .cricket: "All marks on each target, extra marks included."
        case .shanghai: "Darts that hit the round's number, of all darts in that round."
        case .klockan: "Darts that hit the target, of all darts at that target."
        case .treben, .colours, .showdown, .checkoutClash, .cartographer, .heist, .doubleOrNothing, .all: ""
        }
    }
}

/// The hit counts of every segment, and the totals of each number.
struct SegmentTableView: View {
    let players: [PlayerStats]
    let names: StatsPlayers

    @State private var playerID: UUID?

    private var stats: PlayerStats? { players.first { $0.playerID == playerID } ?? players.first }

    var body: some View {
        List {
            if players.count > 1 {
                Picker("Player", selection: Binding { playerID ?? players.first?.playerID } set: { playerID = $0 }) {
                    ForEach(players, id: \.playerID) { Text(names.name($0.playerID)).tag(Optional($0.playerID)) }
                }
            }
            if let stats {
                Section("Outside the Numbers") {
                    LabeledContent("Miss (0)", value: stats.count(of: .miss).formatted())
                    LabeledContent("Bounce-out", value: stats.count(of: .bounceOut).formatted())
                    LabeledContent("Bounce-out %", value: stats.bounceOutPercentage.map { StatItem.format($0, .percent) } ?? "–")
                }
                Section("Numbers") {
                    Grid(alignment: .trailing, horizontalSpacing: 12, verticalSpacing: 6) {
                        GridRow {
                            Text("").gridColumnAlignment(.leading)
                            Text("Single"); Text("Double"); Text("Triple"); Text("Total")
                        }
                        .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        ForEach((1...20).reversed(), id: \.self) { n in
                            GridRow {
                                Text("\(n)").font(.headline.monospacedDigit()).gridColumnAlignment(.leading)
                                Text(stats.count(of: .single(n)).formatted())
                                Text(stats.count(of: .double(n)).formatted())
                                Text(stats.count(of: .triple(n)).formatted())
                                Text(stats.total(ofNumber: n).formatted()).bold()
                            }
                            .font(.subheadline.monospacedDigit())
                            .accessibilityElement(children: .combine)
                        }
                        GridRow {
                            Text("Bull").font(.headline).gridColumnAlignment(.leading)
                            Text(stats.count(of: .outerBull).formatted())
                            Text(stats.count(of: .bull).formatted())
                            Text("–")
                            Text(stats.total(ofNumber: 25).formatted()).bold()
                        }
                        .font(.subheadline.monospacedDigit())
                    }
                }
            }
        }
        .navigationTitle("Segments")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The players ranked by one statistic. It uses all players with games in the filter.
struct LeaderboardView: View {
    let report: StatsReport
    let names: StatsPlayers

    @State private var statID = ""

    private var items: [StatItem] { StatsCatalog.items(for: report.filter.gameType) }
    private var item: StatItem { items.first { $0.id == statID } ?? items[0] }

    private var ranked: [PlayerStats] {
        report.everyone
            .filter { item.value($0) != nil }
            .sorted {
                let a = item.value($0)!, b = item.value($1)!
                if a != b { return item.higherIsBetter ? a > b : a < b }
                return names.name($0.playerID) < names.name($1.playerID)
            }
    }

    var body: some View {
        List {
            Picker("Statistic", selection: $statID) {
                ForEach(items) { Text($0.title).tag($0.id) }
            }
            Section {
                ForEach(Array(ranked.enumerated()), id: \.element.playerID) { index, stats in
                    HStack(spacing: 12) {
                        Group {
                            if index == 0 {
                                Image(systemName: "crown.fill").foregroundStyle(Color.accentColor)
                                    .accessibilityLabel("Leader")
                            } else {
                                Text("\(index + 1)").font(.headline.monospacedDigit())
                            }
                        }
                        .frame(width: 28, alignment: .leading)
                        PlayerAvatarView(player: names.snapshot(stats.playerID), size: 28)
                        Text(names.name(stats.playerID)).lineLimit(1).truncationMode(.middle)
                            .fontWeight(index == 0 ? .bold : .regular)
                        Spacer()
                        VStack(alignment: .trailing) {
                            Text(item.text(for: stats)).font(.headline.monospacedDigit())
                            Text(stats.gamesPlayed == 1 ? "1 game" : "\(stats.gamesPlayed) games")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            } footer: {
                Text("All players with completed games in the filter.")
            }
        }
        .navigationTitle("Leaderboard")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { if statID.isEmpty { statID = items.first?.id ?? "" } }
    }
}

/// The record of a player against each opponent.
struct HeadToHeadView: View {
    let records: [HeadToHead]
    let names: StatsPlayers

    var body: some View {
        List {
            Section {
                ForEach(records, id: \.opponentID) { record in
                    NavigationLink {
                        HeadToHeadDetailView(record: record, names: names)
                    } label: {
                        HStack(spacing: 12) {
                            PlayerAvatarView(player: names.snapshot(record.opponentID), size: 30)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("vs \(names.name(record.opponentID))").font(.headline)
                                Text(record.games == 1 ? "1 game" : "\(record.games) games")
                                    .font(.caption).foregroundStyle(.secondary)
                                FormView(results: record.recentForm)
                            }
                            Spacer()
                            Text("\(record.wins)–\(record.losses)" + (record.draws > 0 ? "–\(record.draws)" : ""))
                                .font(.title3.weight(.bold).monospacedDigit())
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Against \(names.name(record.opponentID)): \(record.wins) wins, "
                                        + "\(record.losses) losses, \(record.draws) draws, in \(record.games) games")
                    .accessibilityAddTraits(.isButton)
                }
            } footer: {
                Text("Wins – losses – draws. The better place in a game wins. Form: the last 5 games, the most recent first.")
            }
        }
        .navigationTitle("Head-to-Head")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The last results as small letters: W (win, green), L (loss, red), D (draw, grey). Text and colour together.
struct FormView: View {
    let results: [HeadToHead.Result]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(results.enumerated()), id: \.offset) { _, result in
                Text(letter(result))
                    .font(.caption2.weight(.bold))
                    .frame(width: 18, height: 18)
                    .foregroundStyle(.white)
                    .background(colour(result), in: RoundedRectangle(cornerRadius: 4))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Form: " + results.map(word).joined(separator: ", "))
    }

    private func letter(_ result: HeadToHead.Result) -> String {
        switch result {
        case .win: "W"
        case .loss: "L"
        case .draw: "D"
        }
    }

    private func word(_ result: HeadToHead.Result) -> String {
        switch result {
        case .win: "win"
        case .loss: "loss"
        case .draw: "draw"
        }
    }

    private func colour(_ result: HeadToHead.Result) -> Color {
        switch result {
        case .win: .green
        case .loss: .red
        case .draw: .gray
        }
    }
}

/// The record against one opponent (C8): games, X01 legs, averages, checkout %, 180s, comebacks and the form.
struct HeadToHeadDetailView: View {
    let record: HeadToHead
    let names: StatsPlayers

    var body: some View {
        List {
            Section {
                LabeledContent("Games", value: "\(record.games)")
                LabeledContent("Won – Lost – Drawn", value: "\(record.wins) – \(record.losses) – \(record.draws)")
                LabeledContent("Form") { FormView(results: record.recentForm) }
            } header: {
                Text("vs \(names.name(record.opponentID))")
            }
            if record.x01.darts > 0 {
                Section {
                    LabeledContent("Legs", value: "\(record.legsWon) – \(record.legsLost)"
                                   + " (" + (record.legDifference > 0 ? "+" : "") + "\(record.legDifference))")
                    LabeledContent("3-Dart Average", value: average(record.average) + " vs " + average(record.opponentAverage))
                    if let difference = record.averageDifference {
                        LabeledContent("Average Difference",
                                       value: (difference > 0 ? "+" : "") + difference.formatted(.number.precision(.fractionLength(2))))
                    }
                    LabeledContent("Checkout %", value: record.checkoutPercentage.map {
                        $0.formatted(.number.precision(.fractionLength(1))) + " % (\(record.x01.checkoutLegs)/\(record.x01.finishDarts))"
                    } ?? "–")
                    LabeledContent("180s", value: "\(record.x01.visits180) vs \(record.opponentX01.visits180)")
                    LabeledContent("Comebacks", value: "\(record.x01.comebackLegs) legs · \(record.x01.comebackGames) games")
                } header: {
                    Text("X01")
                } footer: {
                    Text("Only the X01 games of the two players without other players. A leg comeback: the leg won after you trailed by 100 or more "
                         + "while the leader was on a finish. A game comeback: the game won after you trailed by 2 legs "
                         + "(1 set in a game with sets).")
                }
            }
        }
        .navigationTitle("Head-to-Head")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func average(_ value: Double?) -> String {
        value.map { $0.formatted(.number.precision(.fractionLength(2))) } ?? "–"
    }
}
