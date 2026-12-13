import NuviaCore
import SwiftData
import SwiftUI

/// Searches foods and adds them to a recipe. Stays open so several can be added in a row.
struct IngredientPicker: View {
    let add: (EntryDraft) -> Void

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
                            description: Text("Create “\(query)” in Foods first, then add it here."))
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
            .navigationTitle("Add Ingredients")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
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

    private func row(_ item: FoodItem) -> some View {
        Button { picked = .ingredient(item) } label: {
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
