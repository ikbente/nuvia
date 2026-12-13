import NuviaCore
import SwiftData
import SwiftUI

/// Creates or edits a saved meal: foods that are logged together.
struct MealEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var draft: MealDraft
    @State private var editing: RecipeDraft.Ingredient?
    @State private var picksFood = false
    @State private var confirmsDelete = false
    @State private var errorMessage: String?

    private let original: MealDraft
    private let saved: SavedMeal?

    init(draft: MealDraft, saved: SavedMeal?) {
        _draft = State(initialValue: draft)
        original = draft
        self.saved = saved
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        TextField("Meal name", text: $draft.name)
                            .font(.title2.weight(.semibold))
                            .submitLabel(.done)
                        FactsSummary(facts: draft.facts)
                    }
                    .padding(.vertical, 4)
                    Picker("Usually for", selection: $draft.meal) {
                        Text("Any meal").tag(Meal?.none)
                        ForEach(Meal.allCases) { Text($0.title).tag(Optional($0)) }
                    }
                }
                Section("Foods") {
                    ForEach(draft.items) { item in
                        Button { editing = item } label: { PortionRow(food: item.food) }
                            .buttonStyle(.plain)
                    }
                    .onDelete { draft.items.remove(atOffsets: $0) }
                    .onMove { draft.items.move(fromOffsets: $0, toOffset: $1) }
                    Button("Add Foods", systemImage: "plus") { picksFood = true }
                }
                if let saved {
                    Section {
                        Button("Delete Meal", role: .destructive) { confirmsDelete = true }
                            .confirmationDialog("Delete \(saved.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                                Button("Delete Meal", role: .destructive) { delete(saved) }
                            } message: {
                                Text("Diary entries you already logged stay as they are.")
                            }
                    }
                }
            }
            .editorForm()
            .navigationTitle(saved == nil ? "New Meal" : "Edit Meal")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }.tint(.primary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!draft.isValid)
                }
            }
            .interactiveDismissDisabled(draft != original)
        }
        .sheet(isPresented: $picksFood) {
            IngredientPicker(title: "Add Foods", startsWithServing: true) { draft.items.append(.init(food: $0)) }
        }
        .sheet(item: $editing) { item in
            IngredientAmountSheet(food: item.food) { food in
                guard let index = draft.items.firstIndex(where: { $0.id == item.id }) else { return }
                draft.items[index].food = food
            }
        }
        .errorAlert($errorMessage)
    }

    private func save() {
        do {
            try context.save(draft, to: saved)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func delete(_ meal: SavedMeal) {
        do {
            context.delete(meal)
            try context.saveOrRollback()
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// A food with its amount and calories, in recipes and meals.
struct PortionRow: View {
    let food: EntryDraft

    var body: some View {
        HStack(spacing: 12) {
            FoodThumbnail(key: food.foodKey)
            VStack(alignment: .leading, spacing: 2) {
                Text(food.name)
                Text(food.portion.text)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Text("\(food.total.calories.wholeNumber) kcal")
                .monospacedDigit()
                .foregroundStyle(.secondary)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
