import Foundation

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
