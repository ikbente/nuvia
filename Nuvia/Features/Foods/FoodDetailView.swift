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
    @State private var recipeDraft: RecipeDraft?
    @State private var confirmsDelete = false
    @State private var errorMessage: String?

    private let initialItem: FoodItem
    private let isLoggable: Bool

    /// `isLoggable`: false when the food is already being added, so only information is shown.
    init(item: FoodItem, isLoggable: Bool = true) {
        initialItem = item
        self.isLoggable = isLoggable
        _unit = State(initialValue: item.defaultPortion.unit)
    }

    /// The current version, which changes while this screen is open if the food is edited.
    private var item: FoodItem { food?.item ?? catalog.item(initialItem.id) ?? initialItem }
    private var builtIn: BuiltInFood? { FoodLibrary.food(id: item.id) }
    private var food: Food? {
        initialItem.source == .product
            ? foods.first { Product.idPrefix + ($0.barcode ?? "") == initialItem.id }
            : foods.first { $0.key == initialItem.id }
    }
    /// A bundled product the user has not added yet.
    private var product: Product? {
        food == nil ? ProductLibrary.product(id: initialItem.id, in: L10n.language) : nil
    }
    private var usage: FoodUsage? { usages.first { $0.foodKey == item.id } }
    private var isFavorite: Bool { usage?.isFavorite ?? false }

    /// 1 serving, or 100 of a plain measure.
    private var portion: Portion {
        let current = item.units.contains(unit) ? unit : item.defaultPortion.unit
        return Portion(quantity: current == .gram || current == .milliliter ? 100 : 1, unit: current)
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    FoodHero(key: item.id, name: item.name)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(item.name)
                            .font(.title2.weight(.semibold))
                        if !item.detail.isEmpty {
                            Text(item.detail)
                                .foregroundStyle(.secondary)
                        }
                    }
                    FactsSummary(facts: portion.facts(for: item.facts, basis: item.basis))
                }
                .padding(.vertical, 6)
                Picker("Amount", selection: $unit) {
                    ForEach(item.units) { unit in
                        Text(unit == .gram || unit == .milliliter ? "100 \(unit.title)" : unit.menuTitle(basis: item.basis))
                            .tag(unit)
                    }
                }
            }
            if let builtIn { source(builtIn) }
            ActivitySection(calories: item.defaultPortion.facts(for: item.facts, basis: item.basis).calories)
            actions
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button(isFavorite ? "Remove Favorite" : "Favorite", systemImage: isFavorite ? "star.fill" : "star") {
                    perform {
                        let key = try product.map { try context.keep($0).key } ?? item.id
                        try context.usage(for: key).isFavorite.toggle()
                    }
                }
                .sensoryFeedback(.selection, trigger: isFavorite)
            }
        }
        .safeAreaInset(edge: .bottom) {
            if isLoggable {
                PrimaryButton(title: "Add to Diary") {
                    let request = AddFoodRequest(day: .today())
                    logDraft = product.map { EntryDraft(product: $0, meal: request.meal, day: request.day) }
                        ?? EntryDraft(item: item, usage: usage, meal: request.meal, day: request.day)
                }
            }
        }
        .sheet(item: $logDraft) { LogSheet(draft: $0, product: product) }
        .sheet(item: $formMode) { FoodForm(mode: $0) }
        .sheet(item: $recipeDraft) { RecipeEditorView(draft: $0, recipe: nil) }
        .errorAlert($errorMessage)
    }

    @ViewBuilder
    private func source(_ builtIn: BuiltInFood) -> some View {
        if let composition = builtIn.composition {
            Section {
                ForEach(composition.parts, id: \.foodID) { part in
                    ingredient(
                        part.foodID, FoodLibrary.food(id: part.foodID)?.item.name ?? part.foodID,
                        "\(part.grams.upToOneDecimal) g")
                }
                LabeledContent("Finished weight", value: "\(composition.cookedWeight.upToOneDecimal) g")
                    .fontWeight(.medium)
            } header: {
                Text("Estimated from this recipe")
            } footer: {
                Text("Recipes differ between homes and restaurants, especially in oil, butter and meat, so treat these values as estimates. Ingredient values come from USDA FoodData Central and the Ciqual table; the finished weight is an assumption. Carbs exclude fiber.")
            }
        } else {
            Section("Source") {
                VStack(alignment: .leading, spacing: 4) {
                    Text(builtIn.source == .ciqual ? "ANSES-Ciqual table 2020: \(builtIn.record ?? "")" : "USDA FoodData Central: \(builtIn.record ?? "")")
                    if builtIn.isEstimate {
                        Text("An average for this kind of dish, so treat it as an estimate.")
                    }
                    Text("Carbs exclude fiber, as on European labels.")
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
        }
    }

    private func ingredient(_ key: String?, _ name: String, _ amount: String) -> some View {
        LabeledContent {
            Text(amount)
        } label: {
            HStack(spacing: 12) {
                FoodThumbnail(key: key)
                Text(name)
            }
        }
    }

    @ViewBuilder
    private var actions: some View {
        if let food {
            if let barcode = food.barcode {
                Section {
                    LabeledContent("Barcode", value: barcode)
                } footer: {
                    if food.isFromOpenFoodFacts {
                        Text("Based on data from Open Food Facts contributors, available under the Open Database License.")
                    }
                }
            }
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
        } else if let product {
            Section {
                LabeledContent("Barcode", value: product.barcode)
            } footer: {
                Text("Based on data from Open Food Facts contributors, available under the Open Database License. Compare with the label.")
            }
        } else if item.source == .builtIn {
            Section {
                if let builtIn, builtIn.composition != nil {
                    Button("Make My Own Recipe", systemImage: "frying.pan") { recipeDraft = RecipeDraft(dish: builtIn) }
                }
                Button("Customize a Copy", systemImage: "plus.square.on.square") { formMode = .copy(item) }
            } footer: {
                Text("Your own recipe starts from these ingredients. A copy starts from these values. The original stays available.")
            }
        }
    }

    private func delete(_ model: any PersistentModel) {
        perform {
            if let usage { context.delete(usage) }
            try context.setPhoto(nil, for: item.id)
            context.delete(model)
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
