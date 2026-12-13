import NuviaCore
import SwiftUI

/// A daily target with the steps that led to it.
struct PlanSections: View {
    let plan: EnergyPlan

    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text("Daily target")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(plan.calories.wholeNumber)
                        .font(.system(size: 52, weight: .semibold, design: .rounded))
                        .minimumScaleFactor(0.6)
                    Text("kcal").font(.title3).foregroundStyle(.secondary)
                }
                .monospacedDigit()
                paceText
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 6)
            .accessibilityElement(children: .combine)
        } footer: {
            if !plan.limits.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(plan.limits, id: \.self) { limit in
                        Label { Text(limit.explanation) } icon: { Image(systemName: "info.circle") }
                    }
                }
            }
        }
        Section {
            row("Basal rate (BMR)", "What your body uses at complete rest", plan.basal)
            row("Maintenance (TDEE)", "With your activity; keeps your weight stable", plan.maintenance)
            if plan.objective != .maintain {
                LabeledContent {
                    Text("\(plan.adjustment.signedWholeNumber) kcal")
                } label: {
                    Text(plan.objective == .lose ? "Deficit" : "Surplus")
                }
            }
        } header: {
            Text("How it is worked out")
        }
        Section("Daily nutrients") {
            nutrient("Protein", plan.goals.protein)
            nutrient("Carbs", plan.goals.carbs)
            nutrient("Fat", plan.goals.fat)
            nutrient("Fiber", plan.goals.fiber ?? DailyGoals.adequateFiber)
        }
        Section {
        } footer: {
            Text("Equation: Mifflin-St Jeor. These are estimates that can be off by 10% or more, so treat them as a starting point, not as medical advice. They do not apply during pregnancy or breastfeeding; with a medical condition or a history of eating disorders, ask a doctor or dietitian first.")
        }
    }

    private var paceText: Text {
        switch plan.objective {
        case .maintain: Text("To keep your weight")
        case .lose: Text("To lose about \(unit.rateText(abs(plan.weeklyChange))) a week")
        case .gain: Text("To gain about \(unit.rateText(plan.weeklyChange)) a week")
        }
    }

    private func row(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, _ value: Double) -> some View {
        LabeledContent {
            Text("\(value.wholeNumber) kcal").monospacedDigit()
        } label: {
            Text(title)
            Text(detail)
        }
    }

    private func nutrient(_ title: LocalizedStringKey, _ grams: Double) -> some View {
        LabeledContent { Text("\(grams.wholeNumber) g").monospacedDigit() } label: { Text(title) }
    }
}
