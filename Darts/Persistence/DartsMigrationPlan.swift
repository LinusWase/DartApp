import SwiftData

/// The migration plan of the persistent store. Add each new schema version and its stage here.
enum DartsMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [SchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}

extension ModelContainer {
    /// Makes the app container from the current schema and the migration plan.
    /// - Parameter inMemory: True for tests and previews.
    static func makeDarts(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory,
                                               cloudKitDatabase: .none)
        return try ModelContainer(for: schema, migrationPlan: DartsMigrationPlan.self,
                                  configurations: [configuration])
    }
}
