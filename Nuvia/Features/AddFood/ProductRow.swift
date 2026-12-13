import NuviaCore
import SwiftUI

/// A packaged product found online.
struct ProductRow: View {
    let product: Product

    var body: some View {
        HStack(spacing: 12) {
            AsyncImage(url: product.imageURL) { image in
                image.resizable().scaledToFit()
            } placeholder: {
                Image(systemName: "takeoutbag.and.cup.and.straw")
                    .foregroundStyle(.tertiary)
            }
            .frame(width: 40, height: 40)
            .background(.fill.quaternary)
            .clipShape(.rect(cornerRadius: 8, style: .continuous))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(product.name).lineLimit(2)
                if !product.brand.isEmpty {
                    Text(product.brand)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(product.facts.calories.wholeNumber)
                    .font(.body.weight(.medium))
                    .monospacedDigit()
                    .accessibilityLabel("\(product.facts.calories.wholeNumber) kcal")
                Text(product.basis.title)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

extension EntryDraft {
    init(product: Product, meal: Meal, day: DayKey) {
        self.init(
            item: FoodItem(
                id: product.barcode, source: .logged, name: product.name, basis: product.basis,
                facts: product.facts, servings: product.serving.map { [$0] } ?? []),
            meal: meal, day: day)
    }
}
