import NuviaCore
import SwiftData
import SwiftUI

struct RecipeEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: RecipeDraft
    @State private var editing: RecipeDraft.Ingredient?
    @State private var picksIngredient = false
    @State private var errorMessage: String?
    @State private var photo: Data?
    @State private var originalPhoto: Data?

    private let original: RecipeDraft
    private let recipe: Recipe?

    init(draft: RecipeDraft, recipe: Recipe?) {
        _draft = State(initialValue: draft)
        original = draft
        self.recipe = recipe
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        TextField("Recipe name", text: $draft.name)
                            .font(.title2.weight(.semibold))
                        FactsSummary(facts: draft.nutrition.perServing)
                        Text(perServingCaption)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    .padding(.vertical, 4)
                }
                ingredients
                yield
                OwnPhotoSection(photo: $photo)
                Section("Notes") {
                    TextField("Optional", text: $draft.notes, axis: .vertical)
                        .lineLimit(2...8)
                }
            }
            .editorForm()
            .navigationTitle(recipe == nil ? "New Recipe" : "Edit Recipe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }.tint(.primary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!draft.isValid)
                }
            }
            .interactiveDismissDisabled(draft != original || photo != originalPhoto)
            .onAppear(perform: loadPhoto)
        }
        .sheet(isPresented: $picksIngredient) {
            IngredientPicker { draft.ingredients.append(.init(food: $0)) }
        }
        .sheet(item: $editing) { ingredient in
            IngredientAmountSheet(food: ingredient.food) { food in
                guard let index = draft.ingredients.firstIndex(where: { $0.id == ingredient.id }) else { return }
                draft.ingredients[index].food = food
            }
        }
        .errorAlert($errorMessage)
    }

    private var perServingCaption: LocalizedStringKey {
        let whole = draft.nutrition.total.calories.wholeNumber
        if let per100g = draft.nutrition.per100g {
            return "Per serving · \(per100g.calories.wholeNumber) kcal per 100 g · \(whole) kcal in total"
        }
        return "Per serving · \(whole) kcal in total"
    }

    private var ingredients: some View {
        Section("Ingredients") {
            ForEach(draft.ingredients) { ingredient in
                Button { editing = ingredient } label: {
                    HStack(spacing: 12) {
                        FoodThumbnail(key: ingredient.food.foodKey)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ingredient.food.name)
                            Text(ingredient.food.portion.text)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 12)
                        Text("\(ingredient.food.total.calories.wholeNumber) kcal")
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .onDelete { draft.ingredients.remove(atOffsets: $0) }
            .onMove { draft.ingredients.move(fromOffsets: $0, toOffset: $1) }
            Button("Add Ingredients", systemImage: "plus") { picksIngredient = true }
        }
    }

    private var yield: some View {
        Section {
            NumberRow(title: "Servings", unit: "", value: $draft.servings)
            NumberRow(title: "Finished weight", unit: "g", value: $draft.totalWeight)
            if let sum = draft.ingredients.map(\.food).ingredientWeight(), sum.rounded() != draft.totalWeight {
                Button("Use Ingredient Total (\(sum.wholeNumber) g)") { draft.totalWeight = sum.rounded() }
            }
        } header: {
            Text("Yield")
        } footer: {
            Text("Weigh the finished dish to log it in grams. The ingredient total is only close when little water is added or lost while cooking. Leave it empty to log by serving.")
        }
    }

    private func loadPhoto() {
        guard let recipe, originalPhoto == nil, photo == nil else { return }
        originalPhoto = try? context.photo(for: recipe.key)?.data
        photo = originalPhoto
    }

    private func save() {
        do {
            let saved = try context.save(draft, to: recipe)
            if photo != originalPhoto {
                try context.setPhoto(photo, for: saved.key)
                try context.saveOrRollback()
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
