import NuviaCore
import SwiftData
import SwiftUI

/// Reviews one entry before it is saved. Used for manual entry, library foods and editing,
/// and the only place from which something reaches the diary.
struct EntryEditorView: View {
    enum Mode {
        case add
        case edit(DiaryEntry)
    }

    @Environment(\.modelContext) private var context
    @Environment(FoodCatalog.self) private var catalog
    @State private var draft: EntryDraft
    @State private var savesToFoods = false
    @State private var showsNutrition: Bool
    @State private var confirmsDelete = false
    @State private var errorMessage: String?
    @FocusState private var nameIsFocused: Bool

    private let mode: Mode
    private let original: EntryDraft
    private let product: Product?
    private let onFinish: () -> Void

    /// `product`: the scanned or searched product this draft came from. It is kept in My Foods
    /// with any corrections made here, so it works offline next time.
    init(draft: EntryDraft, mode: Mode, product: Product? = nil, onFinish: @escaping () -> Void) {
        self.product = product
        _draft = State(initialValue: draft)
        _showsNutrition = State(initialValue: draft.foodKey == nil)
        self.mode = mode
        self.original = draft
        self.onFinish = onFinish
    }

    private var isEditing: Bool { if case .edit = mode { true } else { false } }
    /// Typed in by hand rather than picked from the library.
    private var isManual: Bool { draft.foodKey == nil }

    var body: some View {
        Form {
            summary
            AmountSection(draft: $draft)
            when
            nutrition
            if !isEditing, let key = draft.foodKey, let item = catalog.item(key), item.source != .recipe {
                Section {
                    NavigationLink("About This Food") { FoodDetailView(item: item, isLoggable: false) }
                }
            }
            if isManual && !isEditing && product == nil {
                Section {
                    Toggle("Save to My Foods", isOn: $savesToFoods)
                }
            }
            if case .edit(let entry) = mode {
                Section {
                    Button("Delete Entry", role: .destructive) { confirmsDelete = true }
                        .confirmationDialog("Delete this entry?", isPresented: $confirmsDelete) {
                            Button("Delete Entry", role: .destructive) { delete(entry) }
                        }
                }
            }
        }
        .editorForm()
        .navigationTitle(isEditing ? "Edit Entry" : product != nil ? "Add Product" : isManual ? "New Entry" : "Add Food")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isEditing {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(!draft.isValid || draft == original)
                }
            }
        }
        .safeAreaInset(edge: .bottom) {
            if !isEditing {
                PrimaryButton(title: "Add to \(Text(draft.meal.title))", action: save)
                    .disabled(!draft.isValid)
            }
        }
        .interactiveDismissDisabled(draft != original)
        .errorAlert($errorMessage)
        .onAppear { if isManual && !isEditing && draft.name.isEmpty { nameIsFocused = true } }
    }

    // MARK: Sections

    private var summary: some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                if isManual {
                    if let product, let url = product.imageURL {
                        FoodHero(key: Product.idPrefix + product.barcode, name: product.name, productURL: url)
                    }
                    TextField("Food name", text: $draft.name)
                        .font(.title2.weight(.semibold))
                        .focused($nameIsFocused)
                        .submitLabel(.done)
                } else {
                    VStack(alignment: .leading, spacing: 3) {
                        FoodHero(key: draft.foodKey ?? "", name: draft.name)
                        Text(draft.name)
                            .font(.title2.weight(.semibold))
                            .padding(.top, 8)
                        if let key = draft.foodKey, let food = FoodLibrary.food(id: key), food.isEstimate {
                            Text(food.kind == .dish ? "Estimate based on a typical recipe" : "Average of similar products and recipes")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                FactsSummary(facts: draft.total)
                if let product { productNote(product) }
            }
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private func productNote(_ product: Product) -> some View {
        if !product.isFromOpenFoodFacts {
            Text("New barcode \(product.barcode). Copy the values from the label.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else if product.isComplete {
            Text("From Open Food Facts. Compare with the label and correct it if needed.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        } else {
            Label("Some values are missing in Open Food Facts. Fill them in from the label.", systemImage: "exclamationmark.triangle")
                .font(.footnote)
        }
    }

    private var when: some View {
        Section {
            Picker("Meal", selection: $draft.meal) {
                ForEach(Meal.allCases) { Text($0.title).tag($0) }
            }
            DatePicker(
                "Time",
                selection: Binding(
                    get: { draft.day.date(withTimeOf: draft.time) },
                    set: { draft.day = DayKey($0); draft.time = $0 }),
                // An entry already on a later day stays editable; saving refuses any other later day.
                in: ...max(DayKey.today(), original.day).lastMoment)
        }
    }

    private var nutrition: some View {
        Section {
            DisclosureGroup("Nutrition values", isExpanded: $showsNutrition) {
                if isManual {
                    Picker("Values for", selection: Binding(get: { draft.basis }, set: { draft.setBasis($0) })) {
                        ForEach(NutritionBasis.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                } else {
                    LabeledContent("Values for") { Text(draft.basis.title) }
                }
                NutritionFields(facts: $draft.facts)
            }
        } footer: {
            if draft.facts.looksInconsistent { InconsistencyHint(facts: draft.facts) }
        }
    }

    // MARK: Actions

    private func save() {
        do {
            switch mode {
            case .add:
                if let product {
                    draft.foodKey = try saveProduct(product).key
                } else if isManual && savesToFoods {
                    let food = Food(name: draft.trimmedName, basis: draft.basis, facts: draft.facts)
                    context.insert(food)
                    draft.foodKey = food.key
                }
                try context.log(draft)
            case .edit(let entry):
                try context.update(entry, with: draft)
            }
            onFinish()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func saveProduct(_ product: Product) throws -> Food {
        let food = try context.keep(product)
        food.name = draft.trimmedName
        food.basis = draft.basis
        food.basisFacts = draft.facts
        food.servings = draft.servings
        return food
    }

    private func delete(_ entry: DiaryEntry) {
        do {
            context.delete(entry)
            try context.saveOrRollback()
            onFinish()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension ModelContext {
    /// The user's own copy of a product, created on first use. It works offline from then on.
    func keep(_ product: Product) throws -> Food {
        if let existing = try food(barcode: product.barcode) {
            if existing.imageURL == nil { existing.imageURL = product.imageURL?.absoluteString }
            return existing
        }
        let food = Food(
            name: product.name, brand: product.brand, barcode: product.barcode,
            isFromOpenFoodFacts: product.isFromOpenFoodFacts, imageURL: product.imageURL?.absoluteString,
            basis: product.basis, facts: product.facts, servings: product.serving.map { [$0] } ?? [])
        insert(food)
        return food
    }
}

extension Food {
    /// `FoodItem.id` of this food.
    var key: String { "custom:\(id.uuidString)" }
}
