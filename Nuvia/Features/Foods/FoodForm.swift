import NuviaCore
import SwiftData
import SwiftUI

/// Creates or edits one of the user's foods.
struct FoodForm: View {
    enum Mode: Identifiable {
        case create
        case copy(FoodItem)
        case edit(Food)

        var id: String {
            switch self {
            case .create: "create"
            case .copy(let item): "copy-\(item.id)"
            case .edit(let food): food.key
            }
        }
    }

    /// A household serving being edited. Has its own identity so rows keep focus while typing.
    private struct ServingRow: Identifiable, Equatable {
        let id = UUID()
        var label = ""
        var amount = 0.0

        var unit: PortionUnit? {
            let name = label.trimmingCharacters(in: .whitespaces)
            return name.isEmpty || amount <= 0 ? nil : PortionUnit(label: name, amount: amount)
        }
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var brand: String
    @State private var basis: NutritionBasis
    @State private var facts: NutritionFacts
    @State private var rows: [ServingRow]
    @State private var isChanged = false
    @State private var errorMessage: String?
    @State private var photo: Data?
    @State private var originalPhoto: Data?
    private let mode: Mode
    private let onSave: (FoodItem) -> Void

    /// `name` starts a new food. `onSave` gets the saved one.
    init(mode: Mode, name: String = "", onSave: @escaping (FoodItem) -> Void = { _ in }) {
        self.mode = mode
        self.onSave = onSave
        let item: FoodItem? = switch mode {
        case .create: nil
        case .copy(let item): item
        case .edit(let food): food.item
        }
        _name = State(initialValue: item?.name ?? name)
        _brand = State(initialValue: item?.source == .custom ? item?.detail ?? "" : "")
        _basis = State(initialValue: item?.basis ?? .per100g)
        _facts = State(initialValue: item?.facts ?? .zero)
        _rows = State(initialValue: item?.servings.map { ServingRow(label: $0.label, amount: $0.amount) } ?? [])
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var isValid: Bool {
        let limit = basis == .perServing ? 10_000.0 : 100.0
        return !trimmedName.isEmpty && facts.isValid && facts.calories <= (basis == .perServing ? 10_000 : 1_000)
            && max(facts.protein, facts.carbs, facts.fat) <= limit
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                    TextField("Brand or note (optional)", text: $brand)
                }
                Section {
                    Picker("Values for", selection: $basis) {
                        ForEach(NutritionBasis.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    NutritionFields(facts: $facts)
                } header: {
                    Text("Nutrition")
                } footer: {
                    if facts.looksInconsistent { InconsistencyHint(facts: facts) }
                }
                if let measure = basis.measure { servings(measure) }
                OwnPhotoSection(photo: $photo)
            }
            .editorForm()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }.tint(.primary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!isValid)
                }
            }
            .interactiveDismissDisabled(isChanged)
            .onChange(of: [name, brand]) { isChanged = true }
            .onChange(of: facts) { isChanged = true }
            .onChange(of: rows) { isChanged = true }
            .onChange(of: photo) { if photo != originalPhoto { isChanged = true } }
            .onAppear(perform: loadPhoto)
        }
        .errorAlert($errorMessage)
    }

    private var title: LocalizedStringKey {
        switch mode {
        case .create: "New Food"
        case .copy: "Customize Food"
        case .edit: "Edit Food"
        }
    }

    private func servings(_ measure: String) -> some View {
        Section {
            ForEach($rows) { $row in
                HStack {
                    TextField("e.g. slice", text: $row.label)
                    DecimalField(title: "Amount", value: $row.amount)
                        .frame(maxWidth: 90)
                    Text(measure).foregroundStyle(.secondary)
                }
            }
            .onDelete { rows.remove(atOffsets: $0) }
            Button("Add Serving Size", systemImage: "plus") { withAnimation { rows.append(ServingRow()) } }
        } header: {
            Text("Servings")
        } footer: {
            Text("The first serving is suggested when you log this food.")
        }
    }

    private func loadPhoto() {
        guard case .edit(let food) = mode, originalPhoto == nil, photo == nil else { return }
        originalPhoto = try? context.photo(for: food.key)?.data
        photo = originalPhoto
    }

    private func save() {
        let units = basis == .perServing ? [] : rows.compactMap(\.unit)
        let brand = brand.trimmingCharacters(in: .whitespacesAndNewlines)
        let food: Food
        if case .edit(let existing) = mode {
            food = existing
            food.name = trimmedName
            food.brand = brand
            food.basis = basis
            food.basisFacts = facts
            food.servings = units
        } else {
            food = Food(name: trimmedName, brand: brand, basis: basis, facts: facts, servings: units)
            context.insert(food)
        }
        do {
            if photo != originalPhoto { try context.setPhoto(photo, for: food.key) }
            try context.saveOrRollback()
            onSave(food.item)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
