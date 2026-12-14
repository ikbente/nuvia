import NuviaCore
import SwiftData
import SwiftUI

/// Adds a saved meal to the diary, as one entry per food. Foods can be left out this time.
struct LogMealView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var request: AddFoodRequest
    @State private var factor = 1.0
    @State private var leftOut: Set<UUID> = []
    @State private var errorMessage: String?

    private let name: String
    private let items: [RecipeDraft.Ingredient]
    private let onFinish: () -> Void

    init(meal: SavedMeal, request: AddFoodRequest, onFinish: @escaping () -> Void = {}) {
        var request = request
        if let usual = meal.meal { request.meal = usual }
        _request = State(initialValue: request)
        name = meal.name
        items = MealDraft(meal).items
        self.onFinish = onFinish
    }

    /// A meal suggested by the assistant.
    init(idea: MealIdea, request: AddFoodRequest) {
        _request = State(initialValue: request)
        name = idea.name
        items = idea.foods.map {
            .init(
                food: .ingredient(
                    name: $0.name, foodKey: $0.key, basis: $0.basis, facts: $0.values, servings: $0.servings, portion: $0.portion))
        }
        onFinish = {}
    }

    private var entries: [EntryDraft] {
        items.filter { !leftOut.contains($0.id) }.map(\.food).entries(meal: request.meal, day: request.day, factor: factor)
    }

    var body: some View {
        let entries = entries
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(name).font(.title2.weight(.semibold))
                        FactsSummary(facts: entries.map(\.total).total())
                    }
                    .padding(.vertical, 4)
                    Stepper(value: $factor, in: 0.5...10, step: 0.5) {
                        LabeledContent("Amount") { Text("\(factor.upToTwoDecimals) ×").monospacedDigit() }
                    }
                    Picker("Meal", selection: $request.meal) {
                        ForEach(Meal.allCases) { Text($0.title).tag($0) }
                    }
                }
                Section {
                    ForEach(items) { item in
                        let isIncluded = !leftOut.contains(item.id)
                        Button { withAnimation { toggle(item.id) } } label: {
                            HStack(spacing: 12) {
                                Image(systemName: isIncluded ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(isIncluded ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.tertiary))
                                    .accessibilityHidden(true)
                                PortionRow(food: scaled(item.food))
                            }
                            .opacity(isIncluded ? 1 : 0.5)
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(isIncluded ? .isSelected : [])
                    }
                } header: {
                    Text("Foods")
                } footer: {
                    Text("Tap a food to leave it out this time.")
                }
            }
            .editorForm()
            .navigationTitle("Add Meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }.tint(.primary)
                }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: "Add to \(Text(request.meal.title))", action: save)
                    .disabled(entries.isEmpty || !entries.allSatisfy(\.isValid))
            }
        }
        .sensoryFeedback(.selection, trigger: leftOut)
        .errorAlert($errorMessage)
    }

    private func scaled(_ food: EntryDraft) -> EntryDraft {
        var food = food
        food.portion = food.portion.scaled(by: factor)
        return food
    }

    private func toggle(_ id: UUID) {
        if leftOut.remove(id) == nil { leftOut.insert(id) }
    }

    private func save() {
        do {
            try context.log(entries)
            dismiss()
            onFinish()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
