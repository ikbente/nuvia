import SwiftUI

enum SettingsKey {
    static let appearance = "appearance"
    static let weightUnit = "weightUnit"
    /// Seconds since 1970; 0 when no backup was made.
    static let lastBackup = "lastBackup"
}

enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }
}
