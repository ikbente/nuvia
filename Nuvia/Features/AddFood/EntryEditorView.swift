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
    @State private var draft: EntryDraft
    @State private var savesToFoods = false
    @State private var showsNutrition: Bool
    @State private var confirmsDelete = false
    @State private var errorMessage: String?
    @FocusState private var nameIsFocused: Bool

    private let mode: Mode
    private let original: EntryDraft
    private let onFinish: () -> Void

    init(draft: EntryDraft, mode: Mode, onFinish: @escaping () -> Void) {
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
            amount
            when
            nutrition
            if isManual && !isEditing {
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
        .navigationTitle(isEditing ? "Edit Entry" : isManual ? "New Entry" : "Add Food")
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
                Button(action: save) {
                    Text("Add to \(Text(draft.meal.title))")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.glassProminent)
                .controlSize(.large)
                .disabled(!draft.isValid)
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.bottom, 8)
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
                    TextField("Food name", text: $draft.name)
                        .font(.title2.weight(.semibold))
                        .focused($nameIsFocused)
                        .submitLabel(.done)
                } else {
                    Text(draft.name)
                        .font(.title2.weight(.semibold))
                }
                FactsSummary(facts: draft.total)
            }
            .padding(.vertical, 4)
        }
    }

    private var amount: some View {
        Section("Amount") {
            HStack(spacing: 12) {
                stepButton("Less", symbol: "minus", up: false)
                DecimalField(title: "Quantity", value: $draft.portion.quantity, alignment: .center)
                    .font(.title3.weight(.semibold))
                    .frame(minWidth: 60)
                stepButton("More", symbol: "plus", up: true)
            }
            Picker("Unit", selection: Binding(get: { draft.portion.unit }, set: { draft.setUnit($0) })) {
                ForEach(draft.units) { unit in
                    Text(unit.menuTitle(basis: draft.basis)).tag(unit)
                }
            }
        }
    }

    private func stepButton(_ title: LocalizedStringKey, symbol: String, up: Bool) -> some View {
        Button { draft.step(up: up) } label: {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .font(.body.weight(.semibold))
                .frame(width: 44, height: 36)
                .background(Color.track, in: .capsule)
        }
        .buttonStyle(.borderless)
        .buttonRepeatBehavior(.enabled)
        .sensoryFeedback(.selection, trigger: draft.portion.quantity)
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
                    set: { draft.day = DayKey($0); draft.time = $0 }))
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
                if isManual && savesToFoods {
                    let food = Food(name: draft.trimmedName, basis: draft.basis, facts: draft.facts)
                    context.insert(food)
                    draft.foodKey = food.key
                }
                try context.log(draft)
            case .edit(let entry):
                entry.apply(draft)
                try context.saveOrRollback()
            }
            onFinish()
        } catch {
            errorMessage = error.localizedDescription
        }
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

extension Food {
    /// `FoodItem.id` of this food.
    var key: String { "custom:\(id.uuidString)" }
}
