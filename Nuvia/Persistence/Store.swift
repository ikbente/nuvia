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
        keepCopyBeforeUpgrade()
        let opened = try container(ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none))
        UserDefaults.standard.set(version, forKey: SettingsKey.storeVersion)
        return opened
    }

    /// Major version of the current schema.
    private static let version = 3

    /// The database as it was before each upgrade. Only deleting all data removes them.
    static let upgradeCopies = (2...version).map {
        directory.appending(path: "before-v\($0)", directoryHint: .isDirectory)
    }

    /// Copies the closed database files before a newer schema opens them for the first time. A
    /// failed copy does not stop the app: the migration itself only adds columns and tables.
    private static func keepCopyBeforeUpgrade() {
        let last = UserDefaults.standard.integer(forKey: SettingsKey.storeVersion)
        guard last < version, !files.isEmpty else { return }
        copyFiles(files, to: upgradeCopies[upgradeCopies.count - 1])
        // Version 1 always showed kilograms unless told otherwise; an update must not change that.
        if last < 2, UserDefaults.standard.string(forKey: SettingsKey.weightUnit) == nil {
            UserDefaults.standard.set(WeightUnit.kilograms.rawValue, forKey: SettingsKey.weightUnit)
        }
    }

    static func copyFiles(_ files: [URL], to folder: URL) {
        let manager = FileManager.default
        guard !manager.fileExists(atPath: folder.path(percentEncoded: false)) else { return }
        // Filled under another name first, so a half-finished copy is never taken for a good one.
        let temporary = folder.appendingPathExtension("partial")
        do {
            try? manager.removeItem(at: temporary)
            try manager.createDirectory(at: temporary, withIntermediateDirectories: true)
            for file in files { try manager.copyItem(at: file, to: temporary.appending(path: file.lastPathComponent)) }
            try manager.moveItem(at: temporary, to: folder)
        } catch {
            try? manager.removeItem(at: temporary)
        }
    }

    static func inMemory() throws -> ModelContainer {
        try container(ModelConfiguration(schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none))
    }

    static func container(_ configuration: ModelConfiguration) throws -> ModelContainer {
        try ModelContainer(for: schema, migrationPlan: NuviaMigrationPlan.self, configurations: configuration)
    }

    static var schema: Schema { Schema(versionedSchema: SchemaV3.self) }

    /// Database files that exist on disk, for rescue export.
    static var files: [URL] {
        ["", "-wal", "-shm"]
            .map { URL(filePath: url.path(percentEncoded: false) + $0) }
            .filter { FileManager.default.fileExists(atPath: $0.path(percentEncoded: false)) }
    }
}

extension ModelContext {
    /// Sets the targets from today on, leaving earlier days untouched.
    func setGoals(_ goals: DailyGoals, from day: DayKey = .today(), isRecommended: Bool = false) throws {
        let key = day.rawValue
        let existing = try fetch(FetchDescriptor<GoalRecord>(predicate: #Predicate { $0.dayKey == key }))
        if let record = existing.first {
            record.goals = goals
            record.isRecommended = isRecommended
        } else {
            insert(GoalRecord(day: day, goals: goals, isRecommended: isRecommended))
        }
        try saveOrRollback()
    }

    func profile() throws -> Profile? { try fetch(FetchDescriptor<Profile>()).first }

    /// Stores the profile. A new objective or target starts measuring progress from `kilograms`.
    func setProfile(_ body: BodyProfile, kilograms: Double, today: DayKey = .today()) throws {
        var body = body
        let existing = try profile()
        let old = existing?.body
        if old?.objective != body.objective || old?.targetKilograms != body.targetKilograms || body.startKilograms == nil {
            body.startKilograms = kilograms
            body.startDay = today
        }
        // What was learned belongs to the old level of activity.
        if let old, old.activity != body.activity { body.maintenanceOffset = 0 }
        if let existing { existing.body = body } else { insert(Profile(body)) }
        try saveOrRollback()
    }
}
