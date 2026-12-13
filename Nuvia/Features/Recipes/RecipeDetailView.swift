import NuviaCore
import SwiftData
import SwiftUI

/// A recipe of the user's own: picture, ingredients for any number of servings, and nutrition.
struct RecipeDetailView: View {
    private enum Basis: String, CaseIterable, Identifiable {
        case serving, hundredGrams, whole
        var id: String { rawValue }

        var title: LocalizedStringKey {
            switch self {
            case .serving: "Serving"
            case .hundredGrams: "100 g"
            case .whole: "Whole recipe"
            }
        }
    }

    let recipe: Recipe

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var usages: [FoodUsage]
    @State private var servings: Double
    @State private var basis = Basis.serving
    @State private var editing: RecipeDraft?
    @State private var logDraft: EntryDraft?
    @State private var confirmsDelete = false
    @State private var logged = 0
    @State private var errorMessage: String?

    init(recipe: Recipe) {
        self.recipe = recipe
        _servings = State(initialValue: recipe.servings)
    }

    private var usage: FoodUsage? { usages.first { $0.foodKey == recipe.key } }
    private var isFavorite: Bool { usage?.isFavorite ?? false }

    var body: some View {
        // Deleting leaves the screen; until then there is nothing to show.
        if recipe.isDeleted || recipe.modelContext == nil { Color.page.ignoresSafeArea() } else { content }
    }

    private var content: some View {
        let nutrition = recipe.nutrition
        return List {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    FoodCollage(
                        ownKey: recipe.key, foodKeys: recipe.sortedIngredients.compactMap(\.foodKey), symbol: "frying.pan")
                        .frame(maxWidth: .infinity)
                        .frame(height: 220)
                        .clipShape(.rect(cornerRadius: 16, style: .continuous))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(recipe.name).font(.title2.weight(.semibold))
                        Text("\(recipe.servings.upToTwoDecimals) servings · \(recipe.ingredients.count) ingredients")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Picker("Nutrition for", selection: $basis) {
                        ForEach(Basis.allCases.filter { $0 != .hundredGrams || nutrition.per100g != nil }) {
                            Text($0.title).tag($0)
                        }
                    }
                    .pickerStyle(.segmented)
                    FactsSummary(facts: facts(nutrition))
                    EnergyShare(facts: nutrition.perServing)
                }
                .padding(.vertical, 6)
            }
            if recipe.isMealPrep == true {
                Section("Meal prep") {
                    PrepControls(recipe: recipe) { logged += 1 }
                        .padding(.vertical, 4)
                }
            }
            Section {
                Stepper(value: $servings, in: 0.5...100, step: 0.5) {
                    LabeledContent("Servings") { Text(servings.upToTwoDecimals).monospacedDigit() }
                }
                ForEach(recipe.sortedIngredients) { ingredient in
                    PortionRow(food: scaled(ingredient))
                }
                if let weight = recipe.totalWeight {
                    LabeledContent("Finished weight", value: "\((weight * factor).wholeNumber) g")
                        .fontWeight(.medium)
                }
            } header: {
                Text("Ingredients")
            } footer: {
                if factor != 1 {
                    Text("Amounts are for \(servings.upToTwoDecimals) servings. The saved recipe stays at \(recipe.servings.upToTwoDecimals).")
                }
            }
            if !recipe.notes.isEmpty {
                Section("Notes") { Text(recipe.notes) }
            }
            ActivitySection(calories: nutrition.perServing.calories)
            Section {
                Button("Edit Recipe", systemImage: "pencil") { editing = RecipeDraft(recipe: recipe) }
                Button("Delete Recipe", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                    .foregroundStyle(.red)
                    .confirmationDialog("Delete \(recipe.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                        Button("Delete Recipe", role: .destructive, action: delete)
                    } message: {
                        Text("Diary entries you already logged stay as they are.")
                    }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(isFavorite ? "Remove Favorite" : "Favorite", systemImage: isFavorite ? "star.fill" : "star") {
                    perform { try context.usage(for: recipe.key).isFavorite.toggle() }
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Add to Diary") {
                let request = AddFoodRequest(day: .today())
                logDraft = EntryDraft(item: recipe.item, usage: usage, meal: request.meal, day: request.day)
            }
        }
        .sheet(item: $logDraft) { LogSheet(draft: $0) { logged += 1 } }
        .sheet(item: $editing) { RecipeEditorView(draft: $0, recipe: recipe) }
        .onChange(of: recipe.servings) { servings = recipe.servings }
        .sensoryFeedback(.success, trigger: logged)
        .errorAlert($errorMessage)
    }

    private var factor: Double { recipe.servings > 0 ? servings / recipe.servings : 1 }

    private func scaled(_ ingredient: RecipeIngredient) -> EntryDraft {
        var food = EntryDraft.ingredient(ingredient)
        food.portion = food.portion.scaled(by: factor)
        return food
    }

    private func facts(_ nutrition: RecipeNutrition) -> NutritionFacts {
        switch basis {
        case .serving: nutrition.perServing
        case .hundredGrams: nutrition.per100g ?? nutrition.perServing
        case .whole: nutrition.total
        }
    }

    private func delete() {
        perform {
            if let usage { context.delete(usage) }
            try context.setPhoto(nil, for: recipe.key)
            context.delete(recipe)
        }
        dismiss()
    }

    private func perform(_ change: () throws -> Void) {
        do {
            try change()
            try context.saveOrRollback()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// Where the energy comes from, as one divided bar with its values in words.
private struct EnergyShare: View {
    let facts: NutritionFacts

    var body: some View {
        let parts = Macro.allCases.map { ($0, $0.grams(in: facts) * ($0 == .fat ? 9 : 4)) }
        let sum = parts.map(\.1).reduce(0, +)
        if sum > 0 {
            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { proxy in
                    HStack(spacing: 2) {
                        ForEach(parts.filter { $0.1 > 0 }, id: \.0) { macro, energy in
                            Capsule()
                                .fill(macro.color)
                                .frame(width: max((proxy.size.width - 4) * energy / sum, 3))
                        }
                    }
                }
                .frame(height: 6)
                .accessibilityHidden(true)
                Text("Energy: \(percent(parts[0].1 / sum)) protein, \(percent(parts[1].1 / sum)) carbs, \(percent(parts[2].1 / sum)) fat")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private func percent(_ share: Double) -> String {
        share.formatted(.percent.precision(.fractionLength(0)).locale(L10n.locale))
    }
}

/// The entry editor on its own sheet, for adding a food from its detail screen.
struct LogSheet: View {
    let draft: EntryDraft
    var product: Product?
    var onFinish: () -> Void = {}

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            EntryEditorView(draft: draft, mode: .add, product: product) {
                dismiss()
                onFinish()
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }.tint(.primary)
                }
            }
        }
    }
}
