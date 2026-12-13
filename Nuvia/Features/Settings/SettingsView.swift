import NuviaCore
import SwiftData
import SwiftUI

struct SettingsView: View {
    @AppStorage(SettingsKey.appearance) private var appearance = Appearance.system
    @AppStorage(SettingsKey.weightUnit) private var weightUnit = WeightUnit.kilograms
    @Query private var goalRecords: [GoalRecord]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    NavigationLink {
                        GoalsView(goals: goalRecords.goals(on: .today()))
                    } label: {
                        LabeledContent("Daily goals") {
                            Text("\(goalRecords.goals(on: .today()).calories.wholeNumber) kcal")
                        }
                    }
                }
                Section {
                    Picker("Weight", selection: $weightUnit) {
                        ForEach(WeightUnit.allCases) { Text($0.symbol).tag($0) }
                    }
                    Picker("Appearance", selection: $appearance) {
                        ForEach(Appearance.allCases) { Text($0.title).tag($0) }
                    }
                }
                Section {
                    NavigationLink("Data and Backup") { DataView() }
                }
                Section {
                    LabeledContent("Version", value: Bundle.main.versionText)
                } footer: {
                    Text("Your diary and weight history stay on this iPhone. Ingredient values come from USDA FoodData Central; Turkish dishes are estimates from typical recipes.")
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.page)
            .navigationTitle("Settings")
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
