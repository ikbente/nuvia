import NuviaCore
import SwiftData
import SwiftUI

struct SettingsView: View {
    @AppStorage(SettingsKey.appearance) private var appearance = Appearance.system
    @AppStorage(SettingsKey.weightUnit) private var weightUnit = WeightUnit.regional
    @Query private var goalRecords: [GoalRecord]

    var body: some View {
        NavigationStack {
            Form {
                Section {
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
                Section {
                    Picker("Weight unit", selection: $weightUnit) {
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
                    Link("Open Food Facts", destination: URL(string: "https://world.openfoodfacts.org")!)
                    LabeledContent("Version", value: Bundle.main.versionText)
                } footer: {
                    Text("Your diary and weight history stay on this iPhone. Only barcodes and online searches are sent to Open Food Facts, whose data is licensed under the ODbL. Values of basic foods come from USDA FoodData Central and the ANSES-Ciqual table 2020; dishes are estimates.")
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
