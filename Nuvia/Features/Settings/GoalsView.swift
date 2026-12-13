import NuviaCore
import SwiftData
import SwiftUI

struct GoalsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var goals: DailyGoals
    @State private var saveError: String?
    private let original: DailyGoals

    init(goals: DailyGoals) {
        original = goals
        _goals = State(initialValue: goals)
    }

    private var isValid: Bool {
        DailyGoals.calorieRange.contains(goals.calories)
            && [goals.protein, goals.carbs, goals.fat].allSatisfy(DailyGoals.macroRange.contains)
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
            } footer: {
                Text("These macros add up to about \(goals.facts.caloriesFromMacros.wholeNumber) kcal.")
            }
            Section {
                Button("Use Reference Values") { goals = .reference }
                    .disabled(goals == .reference)
            } footer: {
                Text("The starting values are the EU reference intakes for an average adult. They are general estimates, not medical advice: set whatever suits you. Changes apply from today; earlier days keep their targets.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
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
            try context.setGoals(goals)
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
