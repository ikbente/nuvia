import NuviaCore
import SwiftData
import SwiftUI

/// The scanned meal, to check and correct. Only "Add to …" stores something.
struct ScanReviewView: View {
    @State private var draft: ScanDraft
    @State private var request: AddFoodRequest
    @State private var time = Date.now
    @State private var edited: Edited?
    @State private var adding: Adding?
    @State private var errorMessage: String?
    @Environment(\.modelContext) private var context

    private let photo: UIImage?
    private let onFinish: () -> Void

    private struct Edited: Identifiable { let id: ScanDraft.Item.ID }
    private enum Adding: String, Identifiable {
        case food, ingredient, dish
        var id: Self { self }
    }

    init(draft: ScanDraft, photo: UIImage?, request: AddFoodRequest, onFinish: @escaping () -> Void) {
        _draft = State(initialValue: draft)
        _request = State(initialValue: request)
        self.photo = photo
        self.onFinish = onFinish
    }

    var body: some View {
        Form {
            summary
            if let dish = draft.dish { section(dish) }
            foods
            Section {
                Picker("Meal", selection: $request.meal) {
                    ForEach(Meal.allCases) { Text($0.title).tag($0) }
                }
                DatePicker(
                    "Time",
                    selection: Binding(
                        get: { request.day.date(withTimeOf: time) },
                        set: { request.day = DayKey($0); time = $0 }),
                    in: ...DayKey.today().lastMoment)
            } footer: {
                uncertainty
            }
        }
        .editorForm()
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) {
                if draft.openCount > 0 {
                    Label("Still to check: \(draft.openCount)", systemImage: "questionmark.circle.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.attention)
                }
                PrimaryButton(title: "Add to \(Text(request.meal.title))", action: save)
                    .disabled(!draft.isReady)
            }
            .padding(.top, draft.isReady ? 0 : 10)
            // The disabled button is see-through, so the list must not show behind it.
            .background {
                if !draft.isReady { Rectangle().fill(.bar).ignoresSafeArea() }
            }
        }
        .sheet(item: $edited) { ScanItemSheet(draft: $draft, id: $0.id) }
        .sheet(item: $adding) { adding in
            switch adding {
            case .food: IngredientPicker(title: "Add Foods", startsWithServing: true) { draft.add($0) }
            case .ingredient: IngredientPicker { draft.add($0, toDish: true) }
            case .dish: IngredientPicker(title: "Choose the Dish", choose: { draft.groupAsDish($0) })
            }
        }
        .errorAlert($errorMessage)
    }

    // MARK: Parts

    private var summary: some View {
        Section {
            if let photo {
                ScanPhoto(image: photo, height: 150)
                    .listRowInsets(EdgeInsets(top: 10, leading: 10, bottom: 10, trailing: 10))
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Estimated total, about")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                FactsSummary(facts: draft.total.roundedAsEstimate)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("scanTotal")
        }
    }

    private func section(_ dish: ScanDraft.Dish) -> some View {
        Section {
            if let parts = dish.parts {
                LabeledContent {
                    Text("\(parts.compactMap { $0.food?.total }.total().calories.wholeNumber) kcal").monospacedDigit()
                } label: {
                    Text(dish.item.name.isEmpty ? String.app("Dish") : dish.item.name).font(.headline)
                }
            } else {
                row(dish.item)
            }
            if dish.parts != nil || !dish.visible.isEmpty || !dish.typicalRecipe.isEmpty {
                Picker(
                    "Calculate by",
                    selection: Binding(
                        get: { draft.countsIngredients }, set: { value in withAnimation { draft.countIngredients(value) } })
                ) {
                    Text("Whole dish").tag(false)
                    Text("By ingredients").tag(true)
                }
                .pickerStyle(.segmented)
            }
            if let parts = dish.parts {
                ForEach(parts) { row($0) }
                    .onDelete { offsets in offsets.map { parts[$0].id }.forEach { draft.remove($0) } }
                Button("Add Ingredient", systemImage: "plus") { adding = .ingredient }
            } else if !dish.typicalRecipe.isEmpty {
                DisclosureGroup("Typical recipe for this amount") {
                    ForEach(dish.typicalRecipe.enumerated().map { $0 }, id: \.offset) { PortionRow(food: $0.element) }
                    Text("Nuvia’s usual recipe, oil included. It was not read from the photo.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            if !dish.visible.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    Text(dish.parts == nil ? "Seen in the photo, already included" : "Seen in the photo")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(dish.visible.map(\.seenName).formatted(.list(type: .and, width: .narrow).locale(L10n.locale)))
                }
                .accessibilityElement(children: .combine)
            }
            Button("Not One Dish") { withAnimation { draft.splitDish() } }
        } header: {
            Text("Dish")
        } footer: {
            if let doubt = dish.doubt, dish.parts == nil { Text(doubt.text) }
        }
    }

    private var foods: some View {
        Section {
            ForEach(draft.foods) { row($0) }
                .onDelete { offsets in offsets.map { draft.foods[$0].id }.forEach { draft.remove($0) } }
            Button("Add Food", systemImage: "plus") { adding = .food }
            if draft.dish == nil, draft.foods.count > 1 {
                Button("This Is One Dish") { adding = .dish }
            }
        } header: {
            if draft.dish == nil { Text("Foods") } else { Text("Also on the table") }
        }
    }

    private func row(_ item: ScanDraft.Item) -> some View {
        HStack(spacing: 12) {
            Button { edited = Edited(id: item.id) } label: { ScanRow(item: item) }
                .buttonStyle(.plain)
            if item.status == .check {
                Button("Confirm", systemImage: "checkmark") { withAnimation { draft.confirm(item.id) } }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)
                    .accessibilityLabel("Confirm \(item.name)")
                    .accessibilityIdentifier("confirm")
            }
        }
    }

    /// Names what the estimate rests on, so it is not taken for a measurement.
    private var uncertainty: some View {
        let sources = Set(draft.counted.map(\.amountSource))
        return VStack(alignment: .leading, spacing: 6) {
            Text("This is an estimate, not a measurement.")
            if sources.contains(.photo) {
                Text("Some amounts were judged from the photo. A photo cannot show a weight, so adjust them if you know better.")
            }
            if sources.contains(.usualServing) {
                Text("Where nothing is known about the amount, one usual serving is assumed.")
            }
            if draft.dish != nil, !draft.countsIngredients {
                Text("The dish uses Nuvia’s usual recipe. More oil, sauce or another preparation changes the calories.")
            }
        }
    }

    private func save() {
        do {
            try context.log(
                draft.entries(meal: request.meal, day: request.day, time: time, unnamedDish: String.app("Dish")))
            onFinish()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

/// One food of the scanned meal with its amount, where the amount comes from, and what is open.
private struct ScanRow: View {
    let item: ScanDraft.Item

    var body: some View {
        HStack(spacing: 12) {
            FoodThumbnail(key: item.food?.foodKey)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name.isEmpty ? String.app("Dish") : item.name)
                if item.status != .noAmount, let food = item.food {
                    Text(item.amountSource.text(for: food))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                state
            }
            Spacer(minLength: 8)
            if let food = item.food, item.status != .noAmount {
                Text("\(food.total.calories.wholeNumber) kcal")
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var state: some View {
        switch item.status {
        case .ready: EmptyView()
        case .check: label("Is this right?")
        case .noFood: label(item.candidates.isEmpty ? "No matching food. Choose one." : "Which food is this?")
        case .noAmount: label("Enter the amount")
        }
    }

    private func label(_ text: LocalizedStringKey) -> some View {
        // Not a `Label`: inside a list it gets the wide icon column of a row.
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Image(systemName: "questionmark.circle.fill").accessibilityHidden(true)
            Text(text)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(Color.attention)
    }
}

/// Everything about one food: which one it is and how much. Changes apply at once.
struct ScanItemSheet: View {
    @Binding var draft: ScanDraft
    let id: ScanDraft.Item.ID

    @Environment(\.dismiss) private var dismiss
    @State private var searches = false
    @State private var creates = false

    var body: some View {
        NavigationStack {
            // Gone as soon as it is removed, while the sheet is still closing.
            if let item = draft[id] { form(item) }
        }
        .presentationDetents([.medium, .large])
        .sheet(isPresented: $searches) {
            IngredientPicker(title: "Choose Food", search: draft[id]?.seenName ?? "", choose: { draft.choose($0, for: id) })
        }
        .sheet(isPresented: $creates) {
            FoodForm(mode: .create, name: draft[id]?.seenName ?? "") { draft.choose($0, for: id) }
        }
    }

    private func form(_ item: ScanDraft.Item) -> some View {
        Form {
            if let food = item.food {
                Section {
                    VStack(alignment: .leading, spacing: 14) {
                        Text(food.name).font(.title2.weight(.semibold))
                        FactsSummary(facts: food.total)
                    }
                    .padding(.vertical, 4)
                } footer: {
                    if !item.seenName.isEmpty, item.seenName != food.name { Text("Recognized as “\(item.seenName)”.") }
                }
                AmountSection(draft: Binding(get: { draft[id]?.food ?? food }, set: { draft.setFood($0, for: id) }))
            } else {
                Section {
                    Text(item.seenName.isEmpty ? String.app("Dish") : item.seenName).font(.title2.weight(.semibold))
                    Text("Nuvia has no food with exactly this name. Choose one or enter your own values.")
                        .foregroundStyle(.secondary)
                }
            }
            Section("Another food?") {
                ForEach(item.candidates.filter { $0.id != item.food?.foodKey }) { candidate in
                    Button { draft.choose(candidate, for: id) } label: {
                        HStack(spacing: 12) {
                            FoodThumbnail(key: candidate.id)
                            Text(candidate.name)
                            Spacer(minLength: 0)
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
                Button("Search Foods", systemImage: "magnifyingglass") { searches = true }
                Button("Enter Your Own Values", systemImage: "square.and.pencil") { creates = true }
            }
            Section {
                Button("Remove", role: .destructive) {
                    draft.remove(id)
                    dismiss()
                }
            }
        }
        .editorForm()
        .navigationTitle("Food")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Done") {
                    draft.confirm(id)
                    dismiss()
                }
            }
        }
    }
}

extension ScanDraft.AmountSource {
    /// "1 × piece ≈ 130 g, estimated from the photo"
    func text(for food: EntryDraft) -> String {
        var amount = food.portion.text
        if !food.portion.unit.isMeasure, let measure = food.basis.measure {
            amount += " ≈ \(food.portion.baseAmount.wholeNumber) \(measure)"
        }
        return switch self {
        case .user: amount
        case .photo: String.app("\(amount), estimated from the photo")
        case .usualServing: String.app("\(amount), usual serving")
        case .recipe: String.app("\(amount), usual recipe")
        }
    }
}

extension MealScan.Doubt {
    var text: String {
        switch self {
        case .nearTie(let other): String.app("SigLIP 2 finds “\(other)” just as likely. Check the name.")
        case .otherSuggestion(let other): String.app("Apple’s model finds “\(other)” more fitting. Check the name.")
        case .otherDish(let other): String.app("Apple’s model sees “\(other)”. Check the name.")
        case .noneFits: String.app("Apple’s model finds that none of the suggested names fits. Check the name.")
        case .oneOpinion: String.app("Only one model named this dish. Check the name.")
        }
    }
}
