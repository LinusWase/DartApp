import Foundation
import SwiftData

/// The migration plan of the persistent store. Add each new schema version and its stage here.
enum DartsMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self, SchemaV6.self]
    }

    static var stages: [MigrationStage] {
        [v1ToV2, v2ToV3, v3ToV4, v4ToV5, v5ToV6]
    }

    /// Version 2 adds `LegacyPlayerStats`. The other models do not change, so the migration is lightweight.
    static let v1ToV2 = MigrationStage.lightweight(fromVersion: SchemaV1.self, toVersion: SchemaV2.self)

    /// Version 3 adds the checkout settings of `Player`, all with default values (style "learned"),
    /// so the migration is lightweight.
    static let v2ToV3 = MigrationStage.lightweight(fromVersion: SchemaV2.self, toVersion: SchemaV3.self)

    /// Version 4 adds two optional fields (`Player.usualScoringTargetCode`, `DartThrow.suggestedTargetCode`),
    /// both `nil` for old data, so the migration is lightweight.
    static let v3ToV4 = MigrationStage.lightweight(fromVersion: SchemaV3.self, toVersion: SchemaV4.self)

    /// Version 5 adds the `Tournament` model and three optional fields of `Game` (`nil` for old games),
    /// so the migration is lightweight.
    static let v4ToV5 = MigrationStage.lightweight(fromVersion: SchemaV4.self, toVersion: SchemaV5.self)

    /// Version 6 adds `DartThrow.bankedAfter` with the default value false (no bank in old darts),
    /// so the migration is lightweight.
    static let v5ToV6 = MigrationStage.lightweight(fromVersion: SchemaV5.self, toVersion: SchemaV6.self)
}

extension ModelContainer {
    /// Makes the app container from the current schema and the migration plan.
    /// - Parameters:
    ///   - inMemory: True for tests and previews.
    ///   - url: A store file for tests. `nil` uses the default store of the app.
    static func makeDarts(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV6.self)
        let configuration = if let url {
            ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, migrationPlan: DartsMigrationPlan.self,
                                  configurations: [configuration])
    }
}
