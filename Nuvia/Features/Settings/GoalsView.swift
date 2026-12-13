import NuviaCore
import SwiftData
import SwiftUI

/// Daily targets typed in by hand, or taken from the profile.
struct GoalsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.dayKey) private var weights: [WeightEntry]
    @State private var goals: DailyGoals
    @State private var saveError: String?
    private let original: DailyGoals?

    init(goals: DailyGoals?) {
        original = goals
        _goals = State(initialValue: goals ?? DailyGoals(calories: 0, protein: 0, carbs: 0, fat: 0))
    }

    private var isValid: Bool {
        DailyGoals.calorieRange.contains(goals.calories)
            && [goals.protein, goals.carbs, goals.fat, goals.fiber ?? 0].allSatisfy(DailyGoals.macroRange.contains)
    }

    private var recommended: DailyGoals? {
        guard let body = profiles.first?.body, let weight = weights.last?.kilograms ?? body.startKilograms else { return nil }
        return EnergyPlan(profile: body, kilograms: weight, today: .today()).goals
    }

    var body: some View {
        Form {
            Section {
                NumberRow(title: "Calories", unit: "kcal", value: $goals.calories)
            } footer: {
                if !DailyGoals.calorieRange.contains(goals.calories) {
                    Text("Enter a target between 500 and 10,000 kcal.")
                }
            }
            Section {
                NumberRow(title: "Protein", unit: "g", value: $goals.protein)
                NumberRow(title: "Carbs", unit: "g", value: $goals.carbs)
                NumberRow(title: "Fat", unit: "g", value: $goals.fat)
                NumberRow(
                    title: "Fiber", unit: "g",
                    value: Binding(get: { goals.fiber ?? 0 }, set: { goals.fiber = $0 > 0 ? $0 : nil }))
            } footer: {
                Text("These nutrients add up to about \(goals.facts.caloriesFromMacros.wholeNumber) kcal.")
            }
            if let recommended {
                Section {
                    Button("Use Recommended \(recommended.calories.wholeNumber) kcal") { goals = recommended }
                        .disabled(goals == recommended)
                } footer: {
                    Text("Worked out from your profile. Nuvia only suggests changes to a recommended target; one you type in yourself stays until you change it.")
                }
            }
            Section {
            } footer: {
                Text("Changes apply from today. Earlier days keep their targets.")
            }
        }
        .editorForm()
        .navigationTitle("Daily Goals")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save", action: save)
                    .disabled(!isValid || goals == original)
            }
        }
        .errorAlert($saveError)
    }

    private func save() {
        do {
            try context.setGoals(goals, isRecommended: goals == recommended)
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
