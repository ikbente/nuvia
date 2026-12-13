import NuviaCore
import SwiftData
import SwiftUI

struct FoodDetailView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(FoodCatalog.self) private var catalog
    @Query private var usages: [FoodUsage]
    @Query private var foods: [Food]

    @State private var unit: PortionUnit
    @State private var logDraft: EntryDraft?
    @State private var formMode: FoodForm.Mode?
    @State private var confirmsDelete = false
    @State private var errorMessage: String?

    private let initialItem: FoodItem

    init(item: FoodItem) {
        initialItem = item
        _unit = State(initialValue: item.defaultPortion.unit)
        let id = item.id
        _usages = Query(filter: #Predicate<FoodUsage> { $0.foodKey == id })
    }

    /// The current version, which changes while this screen is open if the food is edited.
    private var item: FoodItem { catalog.item(initialItem.id) ?? initialItem }
    private var builtIn: BuiltInFood? { FoodLibrary.food(id: item.id) }
    private var food: Food? { foods.first { $0.key == item.id } }
    private var isFavorite: Bool { usages.first?.isFavorite ?? false }

    /// 1 serving, or 100 of a plain measure.
    private var portion: Portion {
        let current = item.units.contains(unit) ? unit : item.defaultPortion.unit
        return Portion(quantity: current == .gram || current == .milliliter ? 100 : 1, unit: current)
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name)
                            .font(.title2.weight(.semibold))
                        if !item.detail.isEmpty && builtIn?.kind != .ingredient {
                            Text(item.detail)
                                .foregroundStyle(.secondary)
                        }
                    }
                    FactsSummary(facts: portion.facts(for: item.facts, basis: item.basis))
                }
                .padding(.vertical, 6)
                Picker("Amount", selection: $unit) {
                    ForEach(item.units) { unit in
                        Text(unit == .gram || unit == .milliliter ? "100 \(unit.label)" : unit.menuTitle(basis: item.basis))
                            .tag(unit)
                    }
                }
            }
            if let builtIn { source(builtIn) }
            actions
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(isFavorite ? "Remove Favorite" : "Favorite", systemImage: isFavorite ? "star.fill" : "star") {
                    perform { try context.usage(for: item.id).isFavorite.toggle() }
                }
                .sensoryFeedback(.selection, trigger: isFavorite)
            }
        }
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Add to Diary") {
                let request = AddFoodRequest(day: .today())
                logDraft = EntryDraft(item: item, usage: usages.first, meal: request.meal, day: request.day)
            }
        }
        .sheet(item: $logDraft) { draft in
            NavigationStack {
                EntryEditorView(draft: draft, mode: .add) { logDraft = nil }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Cancel", systemImage: "xmark") { logDraft = nil }.tint(.primary)
                        }
                    }
            }
        }
        .sheet(item: $formMode) { FoodForm(mode: $0) }
        .errorAlert($errorMessage)
    }

    @ViewBuilder
    private func source(_ builtIn: BuiltInFood) -> some View {
        if let composition = builtIn.composition {
            Section {
                ForEach(composition.parts, id: \.foodID) { part in
                    LabeledContent(
                        FoodLibrary.food(id: part.foodID)?.item.name ?? part.foodID,
                        value: "\(part.grams.upToOneDecimal) g")
                }
                LabeledContent("Finished weight", value: "\(composition.cookedWeight.upToOneDecimal) g")
                    .fontWeight(.medium)
            } header: {
                Text("Estimated from this recipe")
            } footer: {
                Text("Recipes differ between homes and restaurants, especially in oil, butter and meat, so treat these values as estimates. Ingredient values come from USDA FoodData Central; the finished weight is an assumption. Carbs exclude fibre.")
            }
        } else {
            Section("Source") {
                Text("USDA FoodData Central: \(builtIn.item.detail). Carbs exclude fibre, as on European labels.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        if let food {
            Section {
                Button("Edit Food", systemImage: "pencil") { formMode = .edit(food) }
                Button("Delete Food", systemImage: "trash", role: .destructive) { confirmsDelete = true }
                    .foregroundStyle(.red)
                    .confirmationDialog("Delete \(food.name)?", isPresented: $confirmsDelete, titleVisibility: .visible) {
                        Button("Delete Food", role: .destructive) { delete(food) }
                    } message: {
                        Text("Diary entries you already logged stay as they are.")
                    }
            }
        } else if item.source == .builtIn {
            Section {
                Button("Customize a Copy", systemImage: "plus.square.on.square") { formMode = .copy(item) }
            } footer: {
                Text("Saves an editable version with your own values in My Foods.")
            }
        }
    }

    private func delete(_ food: Food) {
        perform {
            for usage in usages { context.delete(usage) }
            context.delete(food)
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

extension EntryDraft: @retroactive Identifiable {
    public var id: String { "\(foodKey ?? name)-\(day.rawValue)" }
}
