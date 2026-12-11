import DartsCore
import SwiftUI

/// The Heist: the vault with its locks and the alarm, a row for each player of the team, the current lock above
/// the pad, and the result screen.
struct HeistGameView: View {
    let session: GameSession<HeistState>
    let onClose: () -> Void

    private var state: HeistState { session.state }

    var body: some View {
        GameScreen(session: session, title: session.config.summary,
                   progress: "Round \(state.round + 1) · Lock \(min(state.lockIndex + 1, state.targets.count)) of \(state.targets.count)",
                   highlightedNumbers: state.currentTarget.map { [$0] } ?? [],
                   claimText: { _ in claimText }, gameOverText: { gameOverText }, onClose: onClose) {
            ScrollView {
                VStack(spacing: 8) {
                    HeistVaultCard(state: state)
                    ForEach(session.players.indices, id: \.self) { index in
                        HeistTeamRow(player: session.players[index], state: state, index: index,
                                     isActive: !state.isOver && state.currentPlayerIndex == index)
                    }
                }
                .padding(12)
                .animation(.snappy(duration: 0.2), value: state.currentPlayerIndex)
            }
        } accessory: {
            VStack(spacing: 6) {
                HeistLockBanner(state: state)
                VisitStrip(player: session.players[state.currentPlayerIndex], visit: state.currentVisit,
                           resultText: state.currentVisit.points == 1 ? "1 mark" : "\(state.currentVisit.points) marks",
                           hits: state.currentVisitHits)
            }
        } result: {
            HeistResultView(players: session.players, state: state, onUndo: session.undo, onDone: onClose)
        }
    }

    /// For example "Lock 2 open · Lock 3: 17". "Next:" names only the next player (`GameScreen`).
    private var claimText: String {
        let opened = (state.lastOpenedLock ?? 0) + 1
        return "Lock \(opened) open" + (state.currentTarget.map { " · Lock \(opened + 1): \(heistTargetText($0))" } ?? "")
    }

    private var gameOverText: String {
        state.isCracked ? "The vault is open. The team wins." : "The alarm went off. The team loses."
    }
}

/// Text for a lock target: "17" or "Bull".
func heistTargetText(_ target: Int) -> String { target == 25 ? "Bull" : "\(target)" }

extension HeistConfig {
    /// For example "The Heist · 5 locks · Alarm 25".
    nonisolated var summary: String { "The Heist · \(locks) locks · Alarm \(alarm)" }
}

/// The locks of the vault in sequence, and the alarm.
struct HeistVaultCard: View {
    let state: HeistState

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    ForEach(state.targets.indices, id: \.self) { index in
                        lock(index)
                    }
                }
            }
            .scrollIndicators(.hidden)
            HeistAlarmGauge(state: state)
        }
        .padding(12)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private func lock(_ index: Int) -> some View {
        let isOpen = index < state.lockIndex
        let isCurrent = index == state.lockIndex
        return VStack(spacing: 2) {
            Image(systemName: isOpen ? "lock.open.fill" : "lock.fill")
                .font(.caption)
                .foregroundStyle(isOpen ? Color.goodText : isCurrent ? Color.accentColor : .secondary)
            Text(heistTargetText(state.targets[index]))
                .font(.headline.monospacedDigit())
                .lineLimit(1).fixedSize()
        }
        .frame(minWidth: 44, minHeight: 48)
        .padding(.horizontal, 4)
        .background(isCurrent ? AnyShapeStyle(Color.accentColor.opacity(0.18)) : AnyShapeStyle(.fill.tertiary),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            if isCurrent {
                RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lock \(index + 1), \(heistTargetText(state.targets[index])), "
                            + (isOpen ? "open" : isCurrent ? "current, \(state.lockMarks) of 3 marks" : "closed"))
    }
}

/// The alarm: a bar that fills with each dart without a mark, with the numbers as text.
struct HeistAlarmGauge: View {
    let state: HeistState

    private var fraction: Double { Double(state.alarm) / Double(state.config.alarm) }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Label("Alarm", systemImage: "bell.fill").font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(state.alarm) of \(state.config.alarm)").font(.subheadline.monospacedDigit())
                    .foregroundStyle(fraction >= 0.75 ? Color.badText : .secondary)
            }
            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.fill.tertiary)
                    Capsule().fill(fraction >= 0.75 ? Color.red : Color.orange)
                        .frame(width: geometry.size.width * min(fraction, 1))
                }
            }
            .frame(height: 8)
            .animation(.snappy(duration: 0.2), value: state.alarm)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Alarm \(state.alarm) of \(state.config.alarm). \(state.alarmLeft) darts without a mark left.")
    }
}

/// One player of the team: the darts and the last visit (a dart with a mark is green).
struct HeistTeamRow: View {
    let player: PlayerSnapshot
    let state: HeistState
    let index: Int
    let isActive: Bool

    @ScaledMetric(relativeTo: .subheadline) private var slotWidth: CGFloat = 40
    @ScaledMetric(relativeTo: .subheadline) private var slotHeight: CGFloat = 24

    var body: some View {
        HStack(spacing: 10) {
            PlayerAvatarView(player: player, size: 34)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    if isActive {
                        Image(systemName: "arrowtriangle.right.fill").font(.caption2).foregroundStyle(Color.accentColor)
                    }
                    Text(player.name).font(.headline).lineLimit(1)
                }
                Text(state.darts[index] == 1 ? "1 dart" : "\(state.darts[index]) darts")
                    .font(.caption).foregroundStyle(.secondary).monospacedDigit()
            }
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                ForEach(0..<3, id: \.self) { slot in
                    let hits = state.lastVisitHits[index]
                    DartSlot(segment: state.lastVisits[index]?[slot], isHit: hits.indices.contains(slot) && hits[slot],
                             font: .subheadline.weight(.semibold))
                        .frame(width: slotWidth, height: slotHeight)
                }
            }
        }
        .padding(12)
        .background {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(isActive ? AnyShapeStyle(Color.accentColor.opacity(0.14)) : AnyShapeStyle(.background.secondary))
        }
        .overlay {
            if isActive {
                RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.accentColor, lineWidth: 2)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(player.name), \(state.darts[index]) darts"
                            + (state.lastVisits[index].map { ", last visit " + spokenDarts($0, hits: state.lastVisitHits[index]) } ?? "")
                            + (isActive ? ", throwing now" : ""))
    }
}

/// The current lock above the pad: the target in large text and the marks.
struct HeistLockBanner: View {
    let state: HeistState

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "lock.fill").font(.title3).foregroundStyle(Color.accentColor)
                .frame(width: 26).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text("Lock \(min(state.lockIndex + 1, state.targets.count)): "
                     + (state.currentTarget.map(heistTargetText) ?? "Open")).font(.headline)
                // One line that gets smaller: the banner has the same height in each turn.
                Text("\(state.lockMarks) of \(HeistState.marksToOpen) marks · \(state.alarmLeft) misses before the alarm")
                    .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6)
            }
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                ForEach(0..<HeistState.marksToOpen, id: \.self) { mark in
                    Circle().fill(mark < state.lockMarks ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.fill.tertiary))
                        .frame(width: 10, height: 10)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(.background.secondary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Lock \(state.lockIndex + 1), target " + (state.currentTarget.map(heistTargetText) ?? "open")
                            + ", \(state.lockMarks) of 3 marks. \(state.alarmLeft) misses before the alarm.")
    }
}

/// The result screen of The Heist: the result of the team, the locks and the alarm.
struct HeistResultView: View {
    let players: [PlayerSnapshot]
    let state: HeistState
    let onUndo: () -> Void
    let onDone: () -> Void

    var body: some View {
        ResultScaffold(placements: state.placements.map { $0.map { players[$0] } }, subtitle: state.config.summary,
                       headline: state.isCracked ? "Vault Cracked" : "The Alarm Went Off",
                       systemImage: state.isCracked ? "lock.open.fill" : "bell.fill",
                       symbolColour: state.isCracked ? .yellow : .red,
                       onUndo: onUndo, onDone: onDone) {
            VStack(alignment: .leading, spacing: 12) {
                LabeledContent("Locks Open", value: "\(state.lockIndex) of \(state.targets.count)")
                LabeledContent("Alarm", value: "\(state.alarm) of \(state.config.alarm)")
                Divider()
                ForEach(players.indices, id: \.self) { index in
                    LabeledContent(players[index].name, value: state.darts[index] == 1 ? "1 dart" : "\(state.darts[index]) darts")
                }
            }
            .monospacedDigit()
        }
    }
}

#Preview {
    let state = HeistState.replay(config: HeistConfig(seed: 7), playerCount: 2,
                                  darts: [.triple(10), .single(4), .miss, .single(4), .double(4), .miss])
    ScrollView {
        HeistVaultCard(state: state)
        HeistTeamRow(player: PreviewData.snapshots(2)[0], state: state, index: 0, isActive: true)
        HeistLockBanner(state: state)
    }
    .padding()
}
