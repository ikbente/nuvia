import NuviaCore
import SwiftData
import SwiftUI

/// Suggests reviewing the target when records or weight call for it. Takes no space otherwise.
struct TargetAdviceCard: View {
    let today: DayKey

    @Environment(\.modelContext) private var context
    @Query private var entries: [DiaryEntry]
    @Query private var profiles: [Profile]
    @Query private var goalRecords: [GoalRecord]
    @Query(sort: \WeightEntry.dayKey) private var weights: [WeightEntry]
    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional
    /// Day until which suggestions stay away after "Not Now".
    @AppStorage(SettingsKey.adviceHiddenUntil) private var hiddenUntil = 0
    @AppStorage(SettingsKey.keepsOldTarget) private var keepsOldTarget = false
    @State private var errorMessage: String?

    init(today: DayKey) {
        self.today = today
        let first = today.adding(days: -28).rawValue
        _entries = Query(filter: #Predicate<DiaryEntry> { $0.dayKey >= first })
    }

    private var advice: (advice: TargetAdvice, plan: EnergyPlan, goals: DailyGoals)? {
        guard today.rawValue >= hiddenUntil, let body = profiles.first?.body, let record = goalRecords.record(on: today),
            let weight = WeightTrendline(weights.map(\.point)).current
        else { return nil }
        let plan = EnergyPlan(profile: body, kilograms: weight, today: today)
        let status = AdaptiveEnergy.evaluate(
            totals: Statistics.dailyTotals(entries.map { (day: $0.day, facts: $0.facts) }),
            weights: weights.map(\.point), basal: plan.basal, today: today)
        guard
            let advice = TargetAdvice.evaluate(
                profile: body, plan: plan, kilograms: weight, goals: record.goals, isRecommended: record.isRecommended ?? false,
                lastChange: DayKey(rawValue: record.dayKey), status: status, today: today),
            advice != .calculationCorrected || !keepsOldTarget
        else { return nil }
        var corrected = body
        if case .correctMaintenance(let amount, _) = advice { corrected.maintenanceOffset += amount }
        return (advice, EnergyPlan(profile: corrected, kilograms: weight, today: today), record.goals)
    }

    var body: some View {
        if let (advice, plan, goals) = advice {
            VStack(alignment: .leading, spacing: 12) {
                Label(title(advice), systemImage: "lightbulb")
                    .font(.headline)
                explanation(advice, plan)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text("New target: \(Text("\(plan.recommendedCalories.wholeNumber) kcal").fontWeight(.semibold).foregroundStyle(.primary)) instead of \(goals.calories.wholeNumber) kcal.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Not Now") { withAnimation { decline(advice) } }
                        .buttonStyle(.bordered)
                        .tint(.primary)
                    Button { accept(advice, plan) } label: { Text("Update Target").foregroundStyle(Color.onBrand) }
                        .buttonStyle(.borderedProminent)
                }
            }
            .surface()
            .errorAlert($errorMessage)
        }
    }

    private func title(_ advice: TargetAdvice) -> LocalizedStringKey {
        switch advice {
        case .correctMaintenance: "Your records suggest a new target"
        case .weightChanged: "Your weight has changed"
        case .calculationCorrected: "Your target can now match your pace"
        case .targetReached: "You reached your target weight"
        }
    }

    /// An estimate is not known to the calorie.
    private static func rounded(_ calories: Double) -> String { ((calories / 10).rounded() * 10).wholeNumber }

    private func explanation(_ advice: TargetAdvice, _ plan: EnergyPlan) -> Text {
        switch advice {
        case .correctMaintenance(let amount, let evidence):
            amount < 0
                ? Text("Over \(evidence.period) days you ate \(evidence.averageIntake.wholeNumber) kcal a day on average. Your weight trend shows that you use less energy than estimated, about \(Self.rounded(evidence.maintenance)) kcal a day.")
                : Text("Over \(evidence.period) days you ate \(evidence.averageIntake.wholeNumber) kcal a day on average. Your weight trend shows that you use more energy than estimated, about \(Self.rounded(evidence.maintenance)) kcal a day.")
        case .weightChanged: Text("A different weight needs a different amount of energy.")
        case .calculationCorrected:
            plan.alternative == nil
                ? Text("Earlier versions slowed down the pace you chose without saying so. The new target matches your \(unit.rateText(plan.rate)) a week. Losing this fast is more demanding, so you can also keep your target or choose a slower pace in your profile.")
                : Text("Earlier versions slowed down the pace you chose without saying so. Your \(unit.rateText(plan.rate)) a week would mean eating too little, so this is the safer target for you.")
        case .targetReached: Text("You can now eat at maintenance to keep it.")
        }
    }

    /// The corrected calculation is explained once, everything else may come back.
    private func decline(_ advice: TargetAdvice) {
        if advice == .calculationCorrected { keepsOldTarget = true } else { hiddenUntil = today.adding(days: 14).rawValue }
    }

    private func accept(_ advice: TargetAdvice, _ plan: EnergyPlan) {
        do {
            if case .correctMaintenance(let amount, _) = advice, let profile = profiles.first {
                profile.maintenanceOffset += amount
            }
            try context.setGoals(plan.goals, from: today, isRecommended: true)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
