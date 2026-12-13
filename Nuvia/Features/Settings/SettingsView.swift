import NuviaCore
import SwiftData
import SwiftUI

struct SettingsView: View {
    @AppStorage(SettingsKey.appearance) private var appearance = Appearance.system
    @AppStorage(SettingsKey.weightUnit) private var weightUnit = WeightUnit.regional
    @AppStorage(SettingsKey.heightUnit) private var heightUnit = HeightUnit.regional
    @AppStorage(SettingsKey.showsWater) private var showsWater = false
    @AppStorage(SettingsKey.waterGoal) private var waterGoal = SettingsDefault.waterGoal
    @AppStorage(SettingsKey.mealReminder) private var remindsOfMeals = false
    @AppStorage(SettingsKey.weightReminder) private var remindsOfWeight = false
    @Query private var goalRecords: [GoalRecord]

    var body: some View {
        NavigationStack {
            Form {
                Section("Profile and goals") {
                    NavigationLink("Profile and calorie target") { EnergyDetailView() }
                    NavigationLink {
                        GoalsView(goals: goalRecords.goals(on: .today()))
                    } label: {
                        LabeledContent("Daily goals") {
                            if let goals = goalRecords.goals(on: .today()) {
                                Text("\(goals.calories.wholeNumber) kcal")
                            } else {
                                Text("Not set")
                            }
                        }
                    }
                }
                Section("Display") {
                    Picker(
                        "Language",
                        selection: Binding(get: { LanguageStore.shared.selected }, set: { LanguageStore.shared.select($0) })
                    ) {
                        ForEach(AppLanguage.allCases) { $0.title.tag($0) }
                    }
                    Picker("Appearance", selection: $appearance) {
                        ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                    }
                    ThemePicker()
                }
                Section("Units") {
                    Picker("Weight unit", selection: $weightUnit) {
                        ForEach(WeightUnit.allCases) { Text($0.symbol).tag($0) }
                    }
                    Picker("Height unit", selection: $heightUnit) {
                        ForEach(HeightUnit.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
                Section("Daily use") {
                    NavigationLink {
                        RemindersView()
                    } label: {
                        LabeledContent("Reminders") { Text(remindsOfMeals || remindsOfWeight ? "On" : "Off") }
                    }
                    Toggle("Track water on Today", isOn: $showsWater.animation())
                    if showsWater {
                        Stepper(value: $waterGoal, in: 500...5_000, step: 250) {
                            LabeledContent("Water goal") { Text("\((waterGoal / 1_000).upToTwoDecimals) l") }
                        }
                    }
                }
                Section("Data") {
                    NavigationLink("Data and Backup") { DataView() }
                    NavigationLink("Privacy") { PrivacyView() }
                }
                Section("About") {
                    NavigationLink("Sources and Credits") { CreditsView() }
                    LabeledContent("Version", value: Bundle.main.versionText)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.page)
            .navigationTitle("Settings")
        }
    }
}

/// Colour swatches, so the choice is seen instead of read.
private struct ThemePicker: View {
    var body: some View {
        let selected = ThemeStore.shared.theme
        VStack(alignment: .leading, spacing: 12) {
            LabeledContent("Color") { Text(selected.title) }
            HStack {
                ForEach(AppTheme.allCases) { theme in
                    Button { withAnimation { ThemeStore.shared.theme = theme } } label: {
                        Circle()
                            .fill(theme.brand.color)
                            .frame(width: 34, height: 34)
                            .overlay {
                                if theme == selected {
                                    Image(systemName: "checkmark")
                                        .font(.footnote.bold())
                                        .foregroundStyle(theme.onBrand.color)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(theme.title))
                    .accessibilityAddTraits(theme == selected ? .isSelected : [])
                }
            }
        }
        .sensoryFeedback(.selection, trigger: selected)
    }
}

/// What leaves the phone, and the one switch that changes it.
private struct PrivacyView: View {
    @AppStorage(SettingsKey.loadsProductPhotos) private var loadsProductPhotos = true

    var body: some View {
        Form {
            Section {
                Text("Your diary, weight, profile, recipes and photos stay on this iPhone. Nuvia has no account, no ads and no analytics.")
            }
            Section {
                Text("When you scan an unknown barcode or search for packaged foods, Nuvia sends that barcode or search term to Open Food Facts. Nothing about you is added.")
                Toggle("Load product pictures", isOn: $loadsProductPhotos)
            } header: {
                Text("Open Food Facts")
            } footer: {
                Text("Loading a picture tells Open Food Facts which product is shown. Photos of dishes and basic foods are part of the app and never loaded from the internet.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .navigationTitle("Privacy")
        .navigationBarTitleDisplayMode(.inline)
    }
}

extension AppLanguage {
    /// Languages are named in their own language.
    var title: Text {
        switch self {
        case .system: Text("System")
        case .english: Text(verbatim: "English")
        case .french: Text(verbatim: "Français")
        }
    }
}

extension Bundle {
    var versionText: String {
        let version = infoDictionary?["CFBundleShortVersionString"] as? String ?? "–"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "–"
        return "\(version) (\(build))"
    }
}
