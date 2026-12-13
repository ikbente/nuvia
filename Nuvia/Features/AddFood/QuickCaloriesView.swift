import NuviaCore
import SwiftData
import SwiftUI

/// Calories without looking up a food, for when only the number is known.
struct QuickCaloriesView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: EntryDraft
    @State private var showsNutrients = false
    @State private var errorMessage: String?
    @FocusState private var caloriesAreFocused: Bool

    init(request: AddFoodRequest) {
        _draft = State(initialValue: EntryDraft(meal: request.meal, day: request.day))
    }

    private var isValid: Bool { draft.facts.isValid && draft.facts.calories > 0 && draft.facts.calories <= 10_000 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .firstTextBaseline) {
                        DecimalField(title: "Calories", value: $draft.facts.calories, alignment: .center)
                            .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                            .focused($caloriesAreFocused)
                        Text("kcal")
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }
                Section {
                    Picker("Meal", selection: $draft.meal) {
                        ForEach(Meal.allCases) { Text($0.title).tag($0) }
                    }
                    TextField("Name (optional)", text: $draft.name)
                        .submitLabel(.done)
                }
                Section {
                    DisclosureGroup("Nutrients (optional)", isExpanded: $showsNutrients) {
                        NumberRow(title: "Protein", unit: "g", value: $draft.facts.protein)
                        NumberRow(title: "Carbs", unit: "g", value: $draft.facts.carbs)
                        NumberRow(title: "Fat", unit: "g", value: $draft.facts.fat)
                        NumberRow(title: "Fiber (if known)", unit: "g", optional: $draft.facts.fiber)
                    }
                } footer: {
                    Text("Protein, carbs and fat left empty count as 0 g in your day.")
                }
            }
            .editorForm()
            .navigationTitle("Quick Calories")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }.tint(.primary)
                }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: "Add to \(Text(draft.meal.title))", action: save)
                    .disabled(!isValid)
            }
        }
        .errorAlert($errorMessage)
        .onAppear { caloriesAreFocused = true }
    }

    private func save() {
        do {
            var entry = draft
            if entry.trimmedName.isEmpty { entry.name = String.app("Quick calories") }
            try context.log(entry)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
