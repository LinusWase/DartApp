import DartsCore
import SwiftData
import SwiftUI

/// Adds a new player, or changes the name, the avatar and the checkout style of a player.
struct PlayerEditorView: View {
    /// The player to change, or `nil` to add a new player.
    let player: Player?
    /// Called with a new player after the save. Not called for a changed player.
    var onCreate: ((Player) -> Void)?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(StatsStore.self) private var stats
    @Query private var allPlayers: [Player]
    @State private var name = ""
    @State private var emoji = ""
    @State private var colorName = PlayerColor.allCases.randomElement()!.rawValue
    @State private var errorMessage: String?
    @State private var checkoutStyle = CheckoutStyle.learned
    @State private var scoringNumber = 20
    @State private var favouriteDouble: Int?
    /// The `Segment.code` of the usual scoring target, or `nil` for "Not Set".
    @State private var usualTarget: String?
    /// The learned checkout profile for the summary, calculated off the main thread. `nil` until it is ready.
    @State private var learned: (profile: CheckoutProfile?, usualTarget: String?)?

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// The problem with the name, or `nil` if the name can be saved. Names are unique, case does not matter.
    private var nameProblem: String? {
        guard !trimmedName.isEmpty else { return nil }
        // An existing player keeps the name: names that were the same before this check stay possible.
        if let player, player.name.trimmingCharacters(in: .whitespacesAndNewlines)
            .caseInsensitiveCompare(trimmedName) == .orderedSame { return nil }
        let taken = allPlayers.contains {
            $0.id != player?.id && $0.name.trimmingCharacters(in: .whitespacesAndNewlines)
                .caseInsensitiveCompare(trimmedName) == .orderedSame
        }
        return taken ? "A player with the name \(trimmedName) already exists." : nil
    }

    private var canSave: Bool { !trimmedName.isEmpty && nameProblem == nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        PlayerAvatarView(player: PlayerSnapshot(id: UUID(), name: trimmedName.isEmpty ? "?" : trimmedName,
                                                                colorName: colorName, emoji: emoji), size: 80)
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }
                Section {
                    TextField("Name", text: $name)
                        .textInputAutocapitalization(.words)
                        .submitLabel(.done)
                } header: {
                    Text("Name")
                } footer: {
                    if let nameProblem {
                        Label(nameProblem, systemImage: "exclamationmark.circle.fill")
                            .foregroundStyle(.red)
                    }
                }
                Section {
                    TextField("Emoji (optional)", text: $emoji)
                        .onChange(of: emoji) { _, newValue in
                            if newValue.count > 1 { emoji = String(newValue.suffix(1)) }
                        }
                } header: {
                    Text("Emoji")
                } footer: {
                    Text("The avatar shows the emoji. Without an emoji, it shows the initials.")
                }
                Section("Colour") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(PlayerColor.allCases) { option in
                            Button {
                                colorName = option.rawValue
                            } label: {
                                Circle()
                                    .fill(option.color.gradient)
                                    .frame(width: 36, height: 36)
                                    .overlay {
                                        if option.rawValue == colorName {
                                            Image(systemName: "checkmark").font(.headline)
                                                .foregroundStyle(option.needsDarkText ? Color.black.opacity(0.8) : Color.white)
                                        }
                                    }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(option.title)
                            .accessibilityAddTraits(option.rawValue == colorName ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 4)
                }
                checkoutSection
                scoringTargetSection
            }
            .navigationTitle(player == nil ? "New Player" : "Edit Player")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!canSave)
                }
            }
            .alert("Cannot Save", isPresented: Binding(presenting: $errorMessage)) {
                Button("OK") {}
            } message: {
                Text(errorMessage ?? "")
            }
            .task(id: [stats.hasLoaded ? String(stats.version) : "", usualTarget ?? ""]) {
                guard let player, stats.hasLoaded else { return }
                let request = CheckoutProfileRequest.learned(playerID: player.id,
                                                             usualScoringTarget: usualTarget.flatMap(Segment.init(code:)))
                let analyses = stats.analyses
                let target = usualTarget
                let profile = await Task.detached(priority: .userInitiated) { request.resolve(analyses: analyses) }.value
                guard !Task.isCancelled else { return }
                learned = (profile, target)
            }
            .onAppear {
                if let player {
                    name = player.name
                    emoji = player.emoji ?? ""
                    colorName = player.colorName
                    checkoutStyle = player.checkoutStyle
                    scoringNumber = player.scoringNumber
                    favouriteDouble = player.favouriteDouble
                    usualTarget = player.usualScoringTargetCode
                }
            }
        }
    }

    /// The X01 checkout style: standard, learned, or a number and a favourite double.
    private var checkoutSection: some View {
        Section {
            Picker("Checkout Routes", selection: $checkoutStyle) {
                ForEach(CheckoutStyle.allCases) { Text($0.title).tag($0) }
            }
            if checkoutStyle == .chosen {
                Picker("Scoring Number", selection: $scoringNumber) {
                    ForEach((1...20).reversed(), id: \.self) { Text("\($0)").tag($0) }
                }
                Picker("Favourite Double", selection: $favouriteDouble) {
                    Text("None").tag(Int?.none)
                    ForEach([25] + Array((1...20).reversed()), id: \.self) { Text(doubleTitle($0)).tag(Int?.some($0)) }
                }
            }
        } header: {
            Text("X01 Checkout")
        } footer: {
            Text(checkoutStyle.detail + (checkoutStyle == .learned ? learnedSummary.map { " " + $0 } ?? "" : ""))
        }
    }

    private static let standardTargets = Set((1...20).map { "T\($0)" } + [Segment.bull.code])

    /// The usual X01 scoring target: the heatmap assumes that the player aims at it (`TargetLevel.assumed`).
    private var scoringTargetSection: some View {
        Section {
            Picker("Usual Scoring Target", selection: $usualTarget) {
                Text("Not Set").tag(String?.none)
                ForEach([20, 19, 18], id: \.self) { Text("T\($0)").tag(String?.some("T\($0)")) }
                Divider()
                ForEach(Array((1...17).reversed()), id: \.self) { Text("T\($0)").tag(String?.some("T\($0)")) }
                Text("Bull").tag(String?.some(Segment.bull.code))
                // A backup can hold another scoring segment: keep it selectable.
                if let usualTarget, !Self.standardTargets.contains(usualTarget),
                   let segment = Segment(code: usualTarget) {
                    Text(segment.label).tag(String?.some(usualTarget))
                }
            }
        } header: {
            Text("X01 Scoring")
        } footer: {
            Text("The board shows how often you hit this target. The app assumes that you aim at it in X01 "
                 + "when you have more than 170 left.")
        }
    }

    /// What the app learned for the player, for example "Now: aims at 19, best doubles D16 and D8."
    private var learnedSummary: String? {
        guard player != nil else { return nil }
        guard stats.hasLoaded, let learned, learned.usualTarget == usualTarget else { return nil }
        guard let profile = learned.profile else {
            return "Now: not enough darts at a finish or at doubles yet, so the routes are standard."
        }
        let best = (Array(1...20) + [25])
            .filter { profile.doubleRates[$0] > profile.averageRate + 0.02 }
            .sorted { profile.doubleRates[$0] > profile.doubleRates[$1] }
            .prefix(2).map(doubleTitle)
        var parts = ["aims at \(profile.scoringNumber)"]
        if !best.isEmpty { parts.append("best doubles " + best.formatted(.list(type: .and))) }
        return "Now: " + parts.joined(separator: ", ") + "."
    }

    private func save() {
        let storedEmoji = emoji.isEmpty ? nil : emoji
        if let player {
            player.name = trimmedName
            player.emoji = storedEmoji
            player.colorName = colorName
            player.checkoutStyle = checkoutStyle
            player.scoringNumber = scoringNumber
            player.favouriteDouble = favouriteDouble
            player.usualScoringTargetCode = usualTarget
        }
        let created = player == nil
            ? Player(name: trimmedName, colorName: colorName, emoji: storedEmoji, checkoutStyleRaw: checkoutStyle.rawValue,
                     scoringNumber: scoringNumber, favouriteDouble: favouriteDouble,
                     usualScoringTargetCode: usualTarget)
            : nil
        if let created { context.insert(created) }
        do {
            try context.save()
            if let created { onCreate?(created) }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

#Preview("New") {
    PlayerEditorView(player: nil)
        .modelContainer(PreviewData.container)
        .environment(StatsStore())
}
