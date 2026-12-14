import NuviaCore
import SwiftData
import SwiftUI

/// Everything about the user and the app: body, goals, look, reminders and data.
struct ProfileView: View {
    @AppStorage(SettingsKey.appearance) private var appearance = Appearance.system
    @AppStorage(SettingsKey.weightUnit) private var weightUnit = WeightUnit.regional
    @AppStorage(SettingsKey.heightUnit) private var heightUnit = HeightUnit.regional
    @AppStorage(SettingsKey.showsActivities) private var showsActivities = true
    @AppStorage(SettingsKey.recognitionMethod) private var recognitionMethod = RecognitionMethod.standard
    @AppStorage(SettingsKey.mealReminder) private var remindsOfMeals = false
    @AppStorage(SettingsKey.weightReminder) private var remindsOfWeight = false
    @Query private var goalRecords: [GoalRecord]
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.dayKey) private var weights: [WeightEntry]
    @Query private var habits: [Habit]
    @State private var managesHabits = false

    var body: some View {
        let goals = goalRecords.goals(on: .today())
        NavigationStack {
            Form {
                Section {
                    NavigationLink { EnergyDetailView() } label: {
                        ProfileSummary(body: profiles.first?.body, kilograms: weights.last?.kilograms, goals: goals)
                    }
                }
                Section("Goals") {
                    NavigationLink {
                        GoalsView(goals: goals)
                    } label: {
                        LabeledContent("Daily goals") {
                            if let goals {
                                Text("\(goals.calories.wholeNumber) kcal")
                            } else {
                                Text("Not set")
                            }
                        }
                    }
                    NavigationLink("Weight and BMI") { WeightDetailView(today: .today()) }
                }
                Section("Habits") {
                    Button { managesHabits = true } label: {
                        LabeledContent("Your habits") { Text(habits.count, format: .number) }
                            .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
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
                Section {
                    Toggle("Activity equivalents", isOn: $showsActivities)
                } footer: {
                    Text("Shows on food screens how long a walk, a ride or a run takes to use a similar amount of energy.")
                }
                Section("AI Food Scanner") {
                    NavigationLink { ScannerSettingsView() } label: {
                        LabeledContent("Method") { Text(recognitionMethod.title) }
                    }
                }
                Section("AI Assistant") {
                    NavigationLink("Food Preferences and Conversations") { AssistantSettingsView() }
                }
                Section("Units") {
                    Picker("Weight unit", selection: $weightUnit) {
                        ForEach(WeightUnit.allCases) { Text($0.symbol).tag($0) }
                    }
                    Picker("Height unit", selection: $heightUnit) {
                        ForEach(HeightUnit.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                }
                Section("Notifications") {
                    NavigationLink {
                        RemindersView()
                    } label: {
                        LabeledContent("Reminders") {
                            Text(remindsOfMeals || remindsOfWeight || habits.contains { $0.reminder != nil } ? "On" : "Off")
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
            .navigationTitle("Profile")
            .reservesBottomBar()
        }
        .sheet(isPresented: $managesHabits) { HabitsView() }
    }
}

/// Weight, goal and target at a glance.
private struct ProfileSummary: View {
    let profile: BodyProfile?
    let kilograms: Double?
    let goals: DailyGoals?

    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional

    init(body: BodyProfile?, kilograms: Double?, goals: DailyGoals?) {
        profile = body
        self.kilograms = kilograms ?? body?.startKilograms
        self.goals = goals
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: "person.fill")
                .font(.title2)
                .foregroundStyle(Color.onBrand)
                .frame(width: 54, height: 54)
                .background(Color.brand.gradient, in: .circle)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                if let profile {
                    Text(profile.objective.title).font(.headline)
                    if let kilograms {
                        Group {
                            if let target = profile.targetKilograms {
                                Text("\(unit.text(kilograms)) now, target \(unit.text(target))")
                            } else {
                                Text(unit.text(kilograms))
                            }
                        }
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    }
                    if let goals {
                        Text("\(goals.calories.wholeNumber) kcal a day")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                } else {
                    Text("Set Up Profile").font(.headline)
                    Text("Answer a few questions to get a calorie target made for you.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
        }
        .padding(.vertical, 6)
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
            Section("AI Food Scanner") {
                Text("Photos for the scanner are read by models on this iPhone. They are never uploaded and not kept: closing the scanner discards them.")
            }
            Section("AI Assistant") {
                Text("Apple’s model on this iPhone writes the answers, from a short summary of your diary that Nuvia prepares. Questions, answers and your data are never uploaded. Conversations are stored only here, and you can delete them at any time.")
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
