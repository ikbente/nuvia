import NuviaCore
import SwiftData
import SwiftUI

/// Searches foods and adds them to a recipe. Stays open so several can be added in a row, unless
/// `choose` asks for a single food.
struct IngredientPicker: View {
    var title: LocalizedStringKey = "Add Ingredients"
    /// Meals start with a usual serving, recipes with 100 g.
    var startsWithServing = false
    /// Filled into the search field at the start.
    var search = ""
    var add: (EntryDraft) -> Void = { _ in }
    /// Takes one food without an amount and closes.
    var choose: ((FoodItem) -> Void)?

    @Environment(\.dismiss) private var dismiss
    @Environment(FoodCatalog.self) private var catalog
    @Query private var usages: [FoodUsage]
    @State private var query = ""
    @State private var searchIsActive = false
    @State private var picked: EntryDraft?
    @State private var added: Set<String> = []

    var body: some View {
        NavigationStack {
            List {
                if query.isEmpty {
                    if startsWithServing { recent }
                    ForEach(BuiltInFood.Category.ingredients) { category in
                        Section {
                            ForEach(FoodLibrary.foods.filter { $0.category == category }) { row($0.item) }
                        } header: {
                            Text(category.title)
                        }
                    }
                } else {
                    let found = catalog.search(query, usage: usages.byKey)
                    if found.isEmpty {
                        ContentUnavailableView(
                            "No matching foods", systemImage: "magnifyingglass",
                            description: Text("Create “\(query)” under Recipes first, then add it here."))
                            .listRowBackground(Color.clear)
                    }
                    ForEach(found) { row($0) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.page)
            .scrollDismissesKeyboard(.immediately)
            .searchable(
                text: $query, isPresented: $searchIsActive,
                placement: .navigationBarDrawer(displayMode: .always), prompt: "Search foods")
            .autocorrectionDisabled()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    if choose == nil { Button("Done") { dismiss() } } else { Button("Cancel") { dismiss() } }
                }
            }
            .onAppear { query = search }
        }
        .sheet(item: $picked) { food in
            IngredientAmountSheet(food: food) {
                add($0)
                added.insert($0.name)
                query = ""
                // An active search hides the Done button.
                searchIsActive = false
            }
        }
        .sensoryFeedback(.success, trigger: added)
    }

    @ViewBuilder
    private var recent: some View {
        let items = usages.filter { $0.lastUsedAt != nil }.sorted { $0.lastUsedAt! > $1.lastUsedAt! }
            .lazy.compactMap { catalog.item($0.foodKey) }.prefix(15)
        if !items.isEmpty { Section("Recent") { ForEach(Array(items)) { row($0) } } }
    }

    private func draft(_ item: FoodItem) -> EntryDraft {
        var food = EntryDraft.ingredient(item)
        if startsWithServing { food.portion = item.defaultPortion }
        return food
    }

    private func row(_ item: FoodItem) -> some View {
        Button {
            if let choose {
                choose(item)
                dismiss()
            } else {
                picked = draft(item)
            }
        } label: {
            HStack(spacing: 12) {
                FoodThumbnail(key: item.source == .logged ? nil : item.id)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.name)
                    if !item.detail.isEmpty {
                        Text(item.detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 12)
                if added.contains(item.name) {
                    Image(systemName: "checkmark").foregroundStyle(.tint).accessibilityLabel("Added")
                }
                Text("\(item.facts.calories.wholeNumber) kcal / \(Text(item.basis.title))")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// Sets how much of an ingredient goes into a recipe.
struct IngredientAmountSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State var food: EntryDraft
    let save: (EntryDraft) -> Void

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(food.name).font(.title2.weight(.semibold))
                        FactsSummary(facts: food.total)
                    }
                    .padding(.vertical, 4)
                }
                AmountSection(draft: $food)
            }
            .editorForm()
            .navigationTitle("Ingredient")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }.tint(.primary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        save(food)
                        dismiss()
                    }
                    .disabled(!food.isValid)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
