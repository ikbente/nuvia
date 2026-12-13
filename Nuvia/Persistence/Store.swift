import Foundation
import NuviaCore
import SwiftData

/// Opens the on-device database. Never deletes or recreates it: a store that will not open
/// is reported to the user, who can retry or export the raw files.
enum Store {
    static let directory = URL.applicationSupportDirectory.appending(path: "Nuvia", directoryHint: .isDirectory)
    static let url = directory.appending(path: "nuvia.store")

    static func open() throws -> ModelContainer {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return try container(ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
    }

    static func inMemory() throws -> ModelContainer {
        try container(ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    static func container(_ configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(for: schema, migrationPlan: NuviaMigrationPlan.self, configurations: configuration)
    }

    static var schema: Schema { Schema(versionedSchema: SchemaV1.self) }

    /// Database files that exist on disk, for rescue export.
    static var files: [URL] {
        ["", "-wal", "-shm"]
            .map { URL(filePath: url.path(percentEncoded: false) + $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
    }
}

extension ModelContext {
    /// Sets the targets from today on, leaving earlier days untouched.
    func setGoals(_ goals: DailyGoals, from day: DayKey = .today()) throws {
        let key = day.rawValue
        let existing = try fetch(FetchDescriptor<GoalRecord>(predicate: #Predicate { $0.dayKey == key }))
        if let record = existing.first {
            record.goals = goals
        } else {
            insert(GoalRecord(day: day, goals: goals))
        }
        try saveOrRollback()
    }
}
