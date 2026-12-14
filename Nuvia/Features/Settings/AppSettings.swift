import SwiftUI

enum SettingsKey {
    static let appearance = "appearance"
    static let theme = "theme"
    static let weightUnit = "weightUnit"
    static let heightUnit = "heightUnit"
    /// `DayKey` until which target suggestions are hidden.
    static let adviceHiddenUntil = "adviceHiddenUntil"
    /// True once the corrected calculation of 1.3 was declined; it is explained only once.
    static let keepsOldTarget = "keepsOldTarget"
    static let showsHabits = "showsHabits"
    static let showsStreaks = "showsStreaks"
    static let habitsAreCollapsed = "habitsAreCollapsed"
    static let showsActivities = "showsActivities"
    static let loadsProductPhotos = "loadsProductPhotos"
    static let recognitionMethod = "recognitionMethod"
    /// `FoodPreferences` as JSON.
    static let foodPreferences = "foodPreferences"
    static let mealReminder = "mealReminder"
    static let mealReminderTime = "mealReminderTime"
    static let weightReminder = "weightReminder"
    static let weightReminderTime = "weightReminderTime"
    static let weightReminderDay = "weightReminderDay"
    /// Major schema version that last opened the database.
    static let storeVersion = "storeVersion"
    /// Seconds since 1970; 0 when no backup was made.
    static let lastBackup = "lastBackup"
}

enum SettingsDefault {
    /// Minutes after midnight.
    static let mealReminderTime = 20 * 60
    static let weightReminderTime = 7 * 60 + 30
    /// Monday; 1 is Sunday.
    static let weightReminderDay = 2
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
