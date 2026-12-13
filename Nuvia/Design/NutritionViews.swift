import NuviaCore
import SwiftUI

/// Calories with the three macros beside them, updating live while a portion changes.
struct FactsSummary: View {
    let facts: NutritionFacts

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            main
            if let fiber = facts.fiber {
                Text("Fiber \(fiber.upToOneDecimal) g")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .monospacedDigit()
        .animation(.snappy, value: facts)
    }

    private var main: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(alignment: .lastTextBaseline, spacing: 18))
        return layout {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(facts.calories.wholeNumber)
                    .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                    .contentTransition(.numericText(value: facts.calories))
                Text("kcal")
                    .foregroundStyle(.secondary)
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            ForEach(Macro.allCases) { macro in
                let pair = typeSize.isAccessibilitySize
                    ? AnyLayout(HStackLayout(spacing: 8)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 2))
                pair {
                    HStack(spacing: 4) {
                        Circle().fill(macro.color).frame(width: 7, height: 7)
                        Text(macro.title).font(.caption).foregroundStyle(.secondary)
                    }
                    Text("\(macro.grams(in: facts).upToOneDecimal) g")
                        .font(.subheadline.weight(.semibold))
                }
                .accessibilityElement(children: .combine)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

struct NutritionFields: View {
    @Binding var facts: NutritionFacts

    var body: some View {
        NumberRow(title: "Calories", unit: "kcal", value: $facts.calories)
        NumberRow(title: "Protein", unit: "g", value: $facts.protein)
        NumberRow(title: "Carbs", unit: "g", value: $facts.carbs)
        NumberRow(title: "Fat", unit: "g", value: $facts.fat)
        NumberRow(title: "Fiber (if known)", unit: "g", optional: $facts.fiber)
    }
}

struct InconsistencyHint: View {
    let facts: NutritionFacts

    var body: some View {
        Text("These macros add up to about \(facts.caloriesFromMacros.wholeNumber) kcal. Check the values if that looks wrong; you can save them either way.")
    }
}

extension NutritionBasis {
    var title: LocalizedStringKey {
        switch self {
        case .per100g: "100 g"
        case .per100ml: "100 ml"
        case .perServing: "1 serving"
        }
    }

    /// Unit symbol for an amount of this basis; nil when the weight is unknown.
    var measure: String? {
        switch self {
        case .per100g: "g"
        case .per100ml: "ml"
        case .perServing: nil
        }
    }
}

extension PortionUnit {
    /// The label in the shown language. Labels the user typed are not in the table and stay as they are.
    var title: String {
        String(localized: String.LocalizationValue(label), table: "Servings", bundle: L10n.bundle, locale: L10n.locale)
    }

    /// "bowl (250 g)", or just "g".
    func menuTitle(basis: NutritionBasis) -> String {
        guard !isMeasure, let measure = basis.measure else { return title }
        return "\(title) (\(amount.upToOneDecimal) \(measure))"
    }
}

extension Portion {
    /// "250 g" or "1.5 × bowl".
    var text: String {
        unit.isMeasure
            ? "\(quantity.upToTwoDecimals) \(unit.title)"
            : "\(quantity.upToTwoDecimals) × \(unit.title)"
    }
}
