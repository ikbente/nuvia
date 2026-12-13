import NuviaCore
import SwiftUI

/// One food in a list, with calories for the portion that would be logged.
struct FoodRow: View {
    let item: FoodItem
    var usage: FoodUsage?

    @Environment(\.dynamicTypeSize) private var typeSize

    private var draft: EntryDraft { EntryDraft(item: item, usage: usage, meal: .snacks, day: .today()) }

    var body: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            FoodThumbnail(key: item.source == .logged ? nil : item.id)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 5) {
                    Text(item.name)
                        .lineLimit(2)
                    if usage?.isFavorite == true {
                        Image(systemName: "star.fill")
                            .font(.caption2)
                            .foregroundStyle(.tint)
                            .accessibilityLabel("Favorite")
                    }
                }
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            if !isLarge { Spacer(minLength: 8) }
            VStack(alignment: isLarge ? .leading : .trailing, spacing: 2) {
                Text("\(isEstimate ? "~" : "")\(draft.total.calories.wholeNumber)")
                    .font(.body.weight(.medium))
                    .monospacedDigit()
                    .accessibilityLabel("\(draft.total.calories.wholeNumber) kcal")
                Text(draft.portion.text)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }

    private var isEstimate: Bool { FoodLibrary.food(id: item.id)?.isEstimate == true }

    private var subtitle: String { item.detail }
}

extension BuiltInFood.Category {
    var title: LocalizedStringKey {
        switch self {
        case .main: "Main dishes"
        case .dough: "Pizza, pastries and dumplings"
        case .sandwich: "Sandwiches and wraps"
        case .soup: "Soups"
        case .side: "Sides"
        case .dessert: "Desserts and pastries"
        case .grain: "Grains and pasta"
        case .bread: "Bread"
        case .legume: "Legumes"
        case .vegetable: "Vegetables"
        case .fruit: "Fruit"
        case .dairy: "Dairy"
        case .protein: "Meat, fish and eggs"
        case .nut: "Nuts and seeds"
        case .fat: "Oils and fats"
        case .sauce: "Sauces and condiments"
        case .sweet: "Sweeteners and sweets"
        case .snack: "Snacks"
        case .drink: "Drinks"
        }
    }
}
