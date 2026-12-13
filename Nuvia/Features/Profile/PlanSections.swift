import NuviaCore
import SwiftUI

/// A daily target with the steps that led to it.
struct PlanSections: View {
    let plan: EnergyPlan
    /// The fastest pace that fits without a limit, offered as an alternative.
    let unlimitedRate: Double?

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
            let others = plan.limits.filter { !$0.slowsPace }
            if !others.isEmpty { LimitNotes(limits: others) }
        }
        if plan.isPaceLimited { PaceSection(plan: plan, unlimitedRate: unlimitedRate) }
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

extension PlanSections {
    init(profile: BodyProfile, kilograms: Double) {
        let today = DayKey.today()
        plan = EnergyPlan(profile: profile, kilograms: kilograms, today: today)
        unlimitedRate = EnergyPlan.fastestUnlimitedRate(profile: profile, kilograms: kilograms, today: today)
    }
}

/// What was asked for beside what is safe. The chosen goal is never replaced, only explained.
private struct PaceSection: View {
    let plan: EnergyPlan
    let unlimitedRate: Double?

    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional

    var body: some View {
        Section {
            row("Your goal", "Saved as you chose it", "\(unit.rateText(plan.requestedRate)) a week")
            row("Deficit it would need", "At 7,700 kcal per kilogram", "\(plan.requestedAdjustment.wholeNumber) kcal a day")
            row("Recommended deficit", "Within the safety limits", "\(abs(plan.adjustment).wholeNumber) kcal a day")
            row("Expected pace", "At the recommended target", "about \(unit.rateText(abs(plan.weeklyChange))) a week")
        } header: {
            Text("Your goal and a safe pace")
        } footer: {
            VStack(alignment: .leading, spacing: 8) {
                LimitNotes(limits: plan.limits.filter(\.slowsPace))
                if let unlimitedRate, unlimitedRate < plan.requestedRate {
                    Label {
                        Text("\(unit.rateText(unlimitedRate)) a week is the fastest choice that fits all limits for you.")
                    } icon: {
                        Image(systemName: "checkmark.circle")
                    }
                }
            }
        }
        .monospacedDigit()
    }

    private func row(_ title: LocalizedStringKey, _ detail: LocalizedStringKey, _ value: LocalizedStringKey) -> some View {
        LabeledContent {
            Text(value)
        } label: {
            Text(title)
            Text(detail)
        }
    }
}

private struct LimitNotes: View {
    let limits: [EnergyPlan.Limit]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(limits, id: \.self) { limit in
                Label { Text(limit.explanation) } icon: { Image(systemName: "info.circle") }
            }
        }
    }
}
