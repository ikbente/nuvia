import Foundation

/// A reason to review the daily target. Nothing changes until the user accepts it.
public enum TargetAdvice: Hashable, Sendable {
    /// Food and weight records show that maintenance is this much off.
    case correctMaintenance(by: Double, evidence: AdaptiveEnergy)
    /// Weight moved enough that the recommendation is now different.
    case weightChanged
    /// The target comes from a version that slowed the chosen pace down without saying so.
    case calculationCorrected
    case targetReached

    static let smallestChange = 50.0

    /// `goals` and `lastChange` describe the newest target. A target typed in by hand is the
    /// user's own decision and is left alone. `kilograms` is the weight `plan` was made for.
    public static func evaluate(
        profile: BodyProfile, plan: EnergyPlan, kilograms: Double, goals: DailyGoals, isRecommended: Bool, lastChange: DayKey,
        status: AdaptiveEnergy.Status, today: DayKey
    ) -> TargetAdvice? {
        guard isRecommended else { return nil }
        let isOutdated = abs(plan.recommendedCalories - goals.calories) >= smallestChange
        if plan.limits.contains(.targetReached), isOutdated {
            return .targetReached
        }
        if case .ready(let result) = status,
            let correction = result.suggestedCorrection(to: plan.maintenance, lastChange: lastChange, today: today)
        {
            return .correctMaintenance(by: correction, evidence: result)
        }
        guard isOutdated else { return nil }
        if let capped = EnergyPlan.cappedCalories(profile: profile, kilograms: kilograms, today: today),
            abs(capped - goals.calories) < smallestChange
        {
            return .calculationCorrected
        }
        return lastChange.days(until: today) >= AdaptiveEnergy.pause ? .weightChanged : nil
    }
}
