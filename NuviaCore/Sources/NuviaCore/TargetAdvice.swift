import Foundation

/// A reason to review the daily target. Nothing changes until the user accepts it.
public enum TargetAdvice: Hashable, Sendable {
    /// Food and weight records show that maintenance is this much off.
    case correctMaintenance(by: Double, evidence: AdaptiveEnergy)
    /// Weight moved enough that the recommendation is now different.
    case weightChanged
    case targetReached

    static let smallestChange = 50.0

    /// `goals` and `lastChange` describe the newest target. A target typed in by hand is the
    /// user's own decision and is left alone.
    public static func evaluate(
        profile: BodyProfile, plan: EnergyPlan, goals: DailyGoals, isRecommended: Bool, lastChange: DayKey,
        status: AdaptiveEnergy.Status, today: DayKey
    ) -> TargetAdvice? {
        guard isRecommended else { return nil }
        if plan.limits.contains(.targetReached), abs(plan.calories - goals.calories) >= smallestChange {
            return .targetReached
        }
        if case .ready(let result) = status,
            let correction = result.suggestedCorrection(to: plan.maintenance, lastChange: lastChange, today: today)
        {
            return .correctMaintenance(by: correction, evidence: result)
        }
        if lastChange.days(until: today) >= AdaptiveEnergy.pause,
            abs(plan.calories - goals.calories) >= smallestChange
        {
            return .weightChanged
        }
        return nil
    }
}
