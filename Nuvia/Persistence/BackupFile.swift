import Foundation
import NuviaCore

/// Reads a backup the user picked. Only checks it: nothing is changed.
enum BackupFile {
    static func read(_ url: URL) throws -> Backup {
        let hasAccess = url.startAccessingSecurityScopedResource()
        defer { if hasAccess { url.stopAccessingSecurityScopedResource() } }
        return try Backup.decode(Data(contentsOf: url))
    }

    static func text(for error: any Error) -> String {
        switch error as? Backup.ReadError {
        case .notABackup: String.app("This file is not a Nuvia backup.")
        case .newerVersion: String.app("This backup was made by a newer version of Nuvia. Update the app first.")
        case .damaged: String.app("This backup is damaged and cannot be restored. Nothing was changed.")
        case nil: error.localizedDescription
        }
    }
}
