import Foundation
import Observation
import SwiftUI

/// A named setup of a mode (G7): the options, the players in order and the random order switch.
/// The setup screen stores the presets of each mode as JSON in `SettingsKeys.setup(modeID, "presets")`.
/// The stored keys of the JSON must not change.
nonisolated struct SetupPreset: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var name: String
    /// The encoded configuration of the mode.
    var config: Data
    var playerIDs: [UUID]
    var randomOrder: Bool
}

/// The presets of one mode, in the order of the menu (by name).
nonisolated enum SetupPresets {
    /// The most presets of one mode.
    static let maximum = 12

    static func decode(_ data: Data) -> [SetupPreset] {
        (try? JSONDecoder().decode([SetupPreset].self, from: data)) ?? []
    }

    static func encode(_ presets: [SetupPreset]) -> Data {
        (try? JSONEncoder().encode(presets)) ?? Data()
    }

    /// Adds a preset. A preset with the same name (case ignored) is replaced. The list stays sorted by name,
    /// and a new preset beyond `maximum` is refused (the result is `nil`).
    static func saving(_ preset: SetupPreset, in presets: [SetupPreset]) -> [SetupPreset]? {
        var result = presets.filter { $0.name.compare(preset.name, options: .caseInsensitive) != .orderedSame }
        guard result.count < maximum else { return nil }
        result.append(preset)
        return result.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    /// A trimmed name, or `nil` for an empty name.
    static func cleanName(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : String(trimmed.prefix(40))
    }
}

/// The presets of one mode for the setup screen. It keeps them in memory and writes each change to UserDefaults.
@Observable
final class SetupPresetStore {
    private let key: String
    private(set) var presets: [SetupPreset]

    init(modeID: String, defaults: UserDefaults = .standard) {
        key = SettingsKeys.setup(modeID, "presets")
        self.defaults = defaults
        presets = SetupPresets.decode(defaults.data(forKey: key) ?? Data())
    }

    @ObservationIgnored private let defaults: UserDefaults

    /// Saves a preset. Returns false when the mode has the maximum number of presets.
    func save(_ preset: SetupPreset) -> Bool {
        guard let saved = SetupPresets.saving(preset, in: presets) else { return false }
        store(saved)
        return true
    }

    func delete(_ preset: SetupPreset) { store(presets.filter { $0.id != preset.id }) }

    private func store(_ list: [SetupPreset]) {
        presets = list
        defaults.set(SetupPresets.encode(list), forKey: key)
    }
}

/// The Presets menu of the setup screen: apply a preset, "Save as Preset…" and "Delete Preset".
/// The setup screen asks for the name in `PresetNameSheet` and confirms a delete: dialogs of a toolbar item
/// do not run their actions reliably.
struct SetupPresetMenu: View {
    let store: SetupPresetStore
    let canSave: Bool
    let onSave: () -> Void
    let apply: (SetupPreset) -> Void
    /// Asks to delete a preset. The setup screen confirms it.
    let onDelete: (SetupPreset) -> Void
    /// The summary of the options of a preset, for example "501 · Double Out", or `nil`.
    var detail: (SetupPreset) -> String? = { _ in nil }

    var body: some View {
        let presets = store.presets
        Menu {
            ForEach(presets) { preset in
                Button { apply(preset) } label: {
                    Text(preset.name)
                    if let detail = detail(preset) { Text(detail) }
                }
            }
            if !presets.isEmpty { Divider() }
            if presets.count >= SetupPresets.maximum {
                // A full list: the button explains why it cannot save.
                Button("\(SetupPresets.maximum) Presets: Delete One to Save", systemImage: "plus") {}
                    .disabled(true)
            } else {
                Button("Save as Preset…", systemImage: "plus", action: onSave)
                    .disabled(!canSave)
            }
            if !presets.isEmpty {
                Menu("Delete Preset", systemImage: "trash") {
                    ForEach(presets) { preset in
                        Button(preset.name, role: .destructive) { onDelete(preset) }
                    }
                }
            }
        } label: {
            Label("Presets", systemImage: "bookmark")
        }
        .accessibilityIdentifier("Presets")
    }
}

/// Asks for the name of a new preset.
struct PresetNameSheet: View {
    @State var name: String
    let onSave: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit(save)
                } footer: {
                    Text("The preset keeps the options and the players. A preset with the same name is replaced.")
                }
            }
            .navigationTitle("Save as Preset")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(SetupPresets.cleanName(name) == nil)
                }
            }
            .onAppear { focused = true }
        }
        .presentationDetents([.medium])
    }

    private func save() {
        guard SetupPresets.cleanName(name) != nil else { return }
        onSave(name)
        dismiss()
    }
}
