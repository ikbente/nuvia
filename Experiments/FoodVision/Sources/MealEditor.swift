import SwiftUI

/// The combined meal. Every name can be corrected, added or removed, and a dish can be turned into
/// separate foods and back.
struct MealEditor: View {
    @Binding var meal: Meal
    let dishNames: [String]
    let emptyText: String

    @FocusState private var focused: Meal.Item.ID?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if meal.isEmpty {
                Text(emptyText).font(.headline).accessibilityIdentifier("noFood")
            }
            if let dish = meal.dish {
                header(dish)
                VStack(alignment: .leading, spacing: 0) {
                    heading("Ingredients of this dish")
                    rows(.ingredients, identifier: "ingredient")
                    addButton("Add ingredient", to: .ingredients)
                }
                .padding(.leading, 14)
                // The line shows that everything beside it belongs to the dish.
                .overlay(alignment: .leading) {
                    Capsule().fill(Color.brand.opacity(0.35)).frame(width: 3)
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                if !meal.foods.isEmpty { heading(meal.dish == nil ? "Separate foods" : "Beside the dish") }
                rows(.foods, identifier: "separateFood")
                HStack {
                    addButton("Add food", to: .foods)
                    Spacer()
                    if meal.dish == nil, !meal.foods.isEmpty {
                        Menu("It is one dish") {
                            ForEach(dishNames, id: \.self) { name in Button(name) { meal.group(as: name) } }
                            Button("Another dish…") { meal.group(as: "") }
                        }
                        .font(.subheadline.weight(.medium))
                        .frame(minHeight: 44)
                    }
                }
            }
            Text("Check every name. Nothing is logged, and a photo cannot show the exact portion or calories.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func header(_ dish: Meal.Dish) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            heading("Dish")
            HStack(spacing: 4) {
                TextField("Name of the dish", text: Binding(
                    get: { dish.name },
                    // A text field also writes unchanged text back, which is not a decision.
                    set: { if $0 != dish.name { meal.name(dish: $0) } }))
                    .font(.title3.weight(.semibold))
                    .submitLabel(.done)
                    .accessibilityIdentifier("dishName")
                Menu {
                    ForEach(dishNames, id: \.self) { name in Button(name) { meal.name(dish: name) } }
                    Divider()
                    Button("Not a dish", systemImage: "square.split.2x1") { meal.split() }
                } label: {
                    Image(systemName: "chevron.up.chevron.down")
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .accessibilityLabel("Change the dish")
                .accessibilityIdentifier("changeDish")
            }
            if let doubt = dish.doubt {
                unsureButton { meal.dish?.doubt = nil }
                Text(doubt).font(.footnote).foregroundStyle(.secondary)
            }
        }
    }

    private func rows(_ part: Meal.Part, identifier: String) -> some View {
        ForEach(meal[part]) { item in
            HStack(spacing: 8) {
                TextField("Name", text: Binding(
                    get: { item.name },
                    set: { name in
                        guard name != item.name else { return }
                        meal.edit(item.id, in: part) {
                            $0.name = name
                            $0.isCertain = true
                        }
                    }))
                    .focused($focused, equals: item.id)
                    .submitLabel(.done)
                    .accessibilityIdentifier(identifier)
                if !item.isCertain {
                    unsureButton { meal.edit(item.id, in: part) { $0.isCertain = true } }
                }
                Button { meal[part].removeAll { $0.id == item.id } } label: {
                    Image(systemName: "minus.circle")
                        .foregroundStyle(.secondary)
                        .frame(width: 44, height: 44)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Remove \(item.name)")
            }
        }
    }

    /// Marks a doubtful name. Tapping it accepts the name as it is.
    private func unsureButton(accept: @escaping () -> Void) -> some View {
        Button(action: accept) {
            HStack(spacing: 4) {
                Image(systemName: "questionmark.circle.fill").foregroundStyle(.orange)
                Text("Unsure")
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(.orange.opacity(0.18), in: .capsule)
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .accessibilityHint("Accepts the name as it is")
    }

    private func addButton(_ title: LocalizedStringKey, to part: Meal.Part) -> some View {
        Button(title, systemImage: "plus") {
            let item = Meal.Item(name: "")
            meal[part].append(item)
            focused = item.id
        }
        .font(.subheadline.weight(.medium))
        .frame(minHeight: 44)
    }

    private func heading(_ title: LocalizedStringKey) -> some View {
        Text(title)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
    }
}
