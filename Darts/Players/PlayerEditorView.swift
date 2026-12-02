import SwiftData
import SwiftUI

/// Adds a new player, or changes the name and avatar of a player.
struct PlayerEditorView: View {
    /// The player to change, or `nil` to add a new player.
    let player: Player?
    /// Called with a new player after the save. Not called for a changed player.
    var onCreate: ((Player) -> Void)?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allPlayers: [Player]
    @State private var name = ""
    @State private var emoji = ""
    @State private var colorName = PlayerColor.allCases.randomElement()!.rawValue
    @State private var errorMessage: String?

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
            .onAppear {
                if let player {
                    name = player.name
                    emoji = player.emoji ?? ""
                    colorName = player.colorName
                }
            }
        }
    }

    private func save() {
        let storedEmoji = emoji.isEmpty ? nil : emoji
        if let player {
            player.name = trimmedName
            player.emoji = storedEmoji
            player.colorName = colorName
        }
        let created = player == nil ? Player(name: trimmedName, colorName: colorName, emoji: storedEmoji) : nil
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
}
