import DartsCore
import Foundation
import Testing
@testable import Darts

/// The named setups of a mode (G7).
@Suite struct SetupPresetTests {
    func preset(_ name: String, start: Int = 501) throws -> SetupPreset {
        SetupPreset(name: name, config: try JSONEncoder().encode(X01Config(startScore: start)),
                    playerIDs: [UUID(), UUID()], randomOrder: false)
    }

    @Test func saveSortsAndReplacesTheSameName() throws {
        var presets: [SetupPreset] = []
        presets = try #require(SetupPresets.saving(try preset("Office 501"), in: presets))
        presets = try #require(SetupPresets.saving(try preset("Cricket night"), in: presets))
        presets = try #require(SetupPresets.saving(try preset("office 501", start: 301), in: presets))
        #expect(presets.map(\.name) == ["Cricket night", "office 501"])
        let config = try JSONDecoder().decode(X01Config.self, from: presets[1].config)
        #expect(config.startScore == 301)
        // A round trip of the stored data.
        #expect(SetupPresets.decode(SetupPresets.encode(presets)) == presets)
        #expect(SetupPresets.decode(Data()).isEmpty)
    }

    @Test func maximumAndNames() throws {
        var presets: [SetupPreset] = []
        for n in 1...SetupPresets.maximum {
            presets = try #require(SetupPresets.saving(try preset("Game \(n)"), in: presets))
        }
        #expect(SetupPresets.saving(try preset("One more"), in: presets) == nil)
        #expect(SetupPresets.saving(try preset("Game 3", start: 701), in: presets)?.count == SetupPresets.maximum,
                "A replacement is not a new preset")
        #expect(SetupPresets.cleanName("  Anna & Erik \n") == "Anna & Erik")
        #expect(SetupPresets.cleanName("   ") == nil)
    }
}
