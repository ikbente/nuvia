import NuviaCore
import SwiftUI

/// A daily target with the steps that led to it. The result for the chosen pace always comes
/// first; where it is too low for this person, a safer target stands beside it.
struct PlanSections: View {
    let profile: BodyProfile
    let kilograms: Double
    private let plan: EnergyPlan
    private let moderateRate: Double?

    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional

    init(profile: BodyProfile, kilograms: Double) {
        self.profile = profile
        self.kilograms = kilograms
        let today = DayKey.today()
        plan = EnergyPlan(profile: profile, kilograms: kilograms, today: today)
        moderateRate = EnergyPlan.moderateRate(profile: profile, kilograms: kilograms, today: today)
    }

    var body: some View {
        if let alternative = plan.alternative {
            Section {
                LabeledContent("Calculated target") { Text(plan.resultText).fontWeight(.semibold) }
                deficit
                if let duration = duration(plan.rate) {
                    LabeledContent("Estimated time") { DurationLabel(duration: duration) }
                }
            } header: {
                HStack {
                    Text("Your choice: \(unit.rateText(plan.rate)) a week")
                    Spacer()
                    if let zone = plan.zone { ZoneBadge(zone: zone) }
                }
                .textCase(nil)
            }
            Section { PaceNotice(plan: plan, moderateRate: moderateRate).padding(.vertical, 4) }
            Section {
                amount(
                    alternative.calories,
                    alternative.weeklyRate < 0.05
                        ? Text("Keeps your weight") : Text("To lose about \(unit.rateText(alternative.weeklyRate)) a week"))
                if let duration = duration(alternative.weeklyRate) {
                    LabeledContent("Estimated time") { DurationLabel(duration: duration) }
                }
            } header: {
                Text("Safer target for you")
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Nuvia offers this as your daily target. Your chosen pace stays saved.")
                    if duration(plan.rate) != nil { timeNote }
                }
            }
        } else {
            Section {
                amount(plan.calories, paceText)
                if let zone = plan.zone {
                    LabeledContent("Pace") { ZoneBadge(zone: zone) }
                }
                if let duration = duration(plan.rate) {
                    LabeledContent("Estimated time") { DurationLabel(duration: duration) }
                }
            } footer: {
                VStack(alignment: .leading, spacing: 8) {
                    if duration(plan.rate) != nil { timeNote }
                    ForEach(plan.limits, id: \.self) { limit in
                        Label { Text(limit.explanation) } icon: { Image(systemName: "info.circle") }
                    }
                }
            }
            // A moderate pace needs no comment.
            if let zone = plan.zone, zone != .moderate || !plan.concerns.isEmpty {
                Section { PaceNotice(plan: plan, moderateRate: moderateRate).padding(.vertical, 4) }
            }
        }
        Section {
            row("Basal rate (BMR)", "What your body uses at complete rest", plan.basal)
            row("Maintenance (TDEE)", "With your activity; keeps your weight stable", plan.roundedMaintenance)
            if plan.objective != .maintain, plan.alternative == nil { deficit }
        } header: {
            Text("How it is worked out")
        } footer: {
            if plan.objective != .maintain {
                Text("One kilogram of body weight counts as 7,700 kcal, spread over the days of a week.")
            }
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

    private var deficit: some View {
        LabeledContent(plan.objective == .gain ? "Surplus" : "Deficit") {
            Text("\(abs(plan.adjustment).wholeNumber) kcal a day").monospacedDigit()
        }
    }

    private var timeNote: some View {
        plan.zone == .aggressive
            ? Text("The time is an estimate at a steady pace, not a deadline. Real weight loss usually slows down, and a pace this fast is rarely kept up.")
            : Text("The time is an estimate at a steady pace, not a deadline. Real weight moves up and down and usually changes more slowly towards the end.")
    }

    private func duration(_ rate: Double) -> GoalDuration? {
        guard plan.objective != .maintain, let target = profile.targetKilograms else { return nil }
        // A trickle of a pace would promise decades.
        return rate < 0.05 ? nil : GoalDuration(from: kilograms, to: target, weeklyRate: rate)
    }

    private func amount(_ calories: Double, _ detail: Text) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Daily target")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(calories.wholeNumber)
                    .font(.system(size: 52, weight: .semibold, design: .rounded))
                    .minimumScaleFactor(0.6)
                Text("kcal").font(.title3).foregroundStyle(.secondary)
            }
            .monospacedDigit()
            detail.foregroundStyle(.secondary)
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }

    private var paceText: Text {
        switch plan.objective {
        case .maintain: Text("To keep your weight")
        case .lose: Text("To lose \(unit.rateText(plan.rate)) a week")
        case .gain: Text("To gain \(unit.rateText(plan.rate)) a week")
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
