import NuviaCore
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

/// Backup, restore, spreadsheet export and deletion.
struct DataView: View {
    private enum Export {
        case backup, diary, weight

        var type: UTType { self == .backup ? .json : .commaSeparatedText }

        var filename: String {
            let day = DayKey.today().isoText
            switch self {
            case .backup: return "Nuvia-backup-\(day)"
            case .diary: return "Nuvia-diary-\(day)"
            case .weight: return "Nuvia-weight-\(day)"
            }
        }
    }

    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.lastBackup) private var lastBackup = 0.0
    @State private var export = Export.backup
    @State private var document: DataDocument?
    @State private var showsExporter = false
    @State private var showsImporter = false
    @State private var pendingRestore: Backup?
    @State private var confirmsDelete = false
    @State private var confirmsDeleteAgain = false
    @State private var message: String?
    @State private var errorMessage: String?

    var body: some View {
        Form {
            Section {
                Button("Back Up Now", systemImage: "square.and.arrow.up") { prepare(.backup) }
                Button("Restore from Backup", systemImage: "square.and.arrow.down") { showsImporter = true }
            } header: {
                Text("Backup")
            } footer: {
                Text("\(lastBackupText) Deleting Nuvia deletes its data, so save a backup to Files or iCloud Drive now and then. Updates keep your data.")
            }
            Section {
                Button("Export Diary as CSV", systemImage: "tablecells") { prepare(.diary) }
                Button("Export Weight as CSV", systemImage: "scalemass") { prepare(.weight) }
            } header: {
                Text("Spreadsheet")
            }
            Section {
                Button("Clear Product Cache", systemImage: "eraser") {
                    Task {
                        await ProductService.shared.clearCache()
                        await ImageStore.shared.clear()
                        message = String.app("The product cache is empty.")
                    }
                }
            } footer: {
                Text("Removes downloaded product information. Foods you logged or saved are kept.")
            }
            Section {
                Button("Delete All Data", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                    .foregroundStyle(.red)
            } footer: {
                Text("Removes your diary, foods, recipes, meals, habits, photos, weights, profile and goals from this iPhone.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .navigationTitle("Data and Backup")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(
            isPresented: $showsExporter, document: document, contentType: export.type,
            defaultFilename: export.filename
        ) { result in
            switch result {
            case .success: if export == .backup { lastBackup = Date.now.timeIntervalSince1970 }
            case .failure(let error): errorMessage = error.localizedDescription
            }
        }
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.json]) { read($0) }
        .alert(
            "Replace all data?", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
            presenting: pendingRestore
        ) { backup in
            Button("Replace", role: .destructive) { restore(backup) }
            Button("Cancel", role: .cancel) {}
        } message: { backup in
            Text("The backup from \(backup.exportedAt, format: .dateTime.day().month().year()) replaces everything now in Nuvia. It contains:\nDiary entries: \(backup.entries.count)\nFoods: \(backup.foods.count)\nRecipes: \(backup.recipes.count)\nMeals: \(backup.meals.count)\nHabits: \(backup.habits.count)\nWeights: \(backup.weights.count)")
        }
        .alert("Delete all data?", isPresented: $confirmsDelete) {
            Button("Continue", role: .destructive) { confirmsDeleteAgain = true }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This cannot be undone. Back up first if you may want it back.")
        }
        .alert("Are you sure?", isPresented: $confirmsDeleteAgain) {
            Button("Delete Everything", role: .destructive, action: deleteAll)
            Button("Cancel", role: .cancel) {}
        }
        .alert(message ?? "", isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button("OK", role: .cancel) {}
        }
        .errorAlert($errorMessage)
    }

    private var lastBackupText: String {
        guard lastBackup > 0 else { return String.app("You have not made a backup yet.") }
        let date = Date(timeIntervalSince1970: lastBackup).formatted(Date.FormatStyle(date: .abbreviated, time: .omitted, locale: L10n.locale))
        return String.app("Last backup: \(date).")
    }

    private func text(for error: any Error) -> String {
        switch error as? Backup.ReadError {
        case .notABackup: String.app("This file is not a Nuvia backup.")
        case .newerVersion: String.app("This backup was made by a newer version of Nuvia. Update the app first.")
        case .damaged: String.app("This backup is damaged and cannot be restored. Nothing was changed.")
        case nil: error.localizedDescription
        }
    }

    private func prepare(_ kind: Export) {
        do {
            let backup = try context.makeBackup()
            let data: Data = switch kind {
            case .backup: try backup.encoded()
            case .diary: Data(CSV.diary(backup.entries).utf8)
            case .weight: Data(CSV.weight(backup.weights).utf8)
            }
            export = kind
            document = DataDocument(data: data)
            showsExporter = true
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func read(_ result: Result<URL, any Error>) {
        do {
            let url = try result.get()
            let hasAccess = url.startAccessingSecurityScopedResource()
            defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
            pendingRestore = try Backup.decode(Data(contentsOf: url))
        } catch {
            errorMessage = text(for: error)
        }
    }

    private func restore(_ backup: Backup) {
        do {
            try context.restore(backup)
            message = String.app("Your backup was restored.")
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func deleteAll() {
        do {
            try context.deleteAllData()
            try? FileManager.default.removeItem(at: Store.safetyCopy)
            for copy in Store.upgradeCopies { try? FileManager.default.removeItem(at: copy) }
            Task {
                await ProductService.shared.clearCache()
                await ImageStore.shared.clear()
            }
            Reminders.refresh(context)
            message = String.app("All data was deleted.")
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct DataDocument: FileDocument {
    static let readableContentTypes: [UTType] = [.json, .commaSeparatedText]
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
