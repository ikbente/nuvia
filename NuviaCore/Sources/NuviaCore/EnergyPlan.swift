import Foundation

/// The sex used by the metabolic equation, which was measured for these two groups only.
public enum Sex: String, Codable, CaseIterable, Identifiable, Sendable {
    case female, male
    public var id: String { rawValue }
}

public enum ActivityLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case sedentary, light, moderate, active, veryActive

    public var id: String { rawValue }

    /// Usual multipliers applied to the basal rate.
    public var factor: Double {
        switch self {
        case .sedentary: 1.2
        case .light: 1.375
        case .moderate: 1.55
        case .active: 1.725
        case .veryActive: 1.9
        }
    }
}

public enum WeightObjective: String, Codable, CaseIterable, Identifiable, Sendable {
    case lose, maintain, gain
    public var id: String { rawValue }

    /// Weekly changes offered, in kilograms.
    public var weeklyRates: [Double] {
        switch self {
        case .lose: [0.25, 0.5, 0.75, 1]
        case .maintain: []
        case .gain: [0.1, 0.25, 0.5]
        }
    }

    public var defaultRate: Double {
        switch self {
        case .lose: 0.5
        case .maintain: 0
        case .gain: 0.25
        }
    }
}

/// What someone tells Nuvia about themselves. Current weight is not part of it: it comes from
/// the weight history.
public struct BodyProfile: Codable, Hashable, Sendable {
    public var birthDay: DayKey
    public var sex: Sex
    public var heightCm: Double
    public var activity: ActivityLevel
    public var objective: WeightObjective
    /// Desired change in kilograms per week, always positive.
    public var weeklyRate: Double
    public var targetKilograms: Double?
    /// Weight and day when the current objective was set, for showing progress.
    public var startKilograms: Double?
    public var startDay: DayKey?
    /// Learned difference between real and estimated maintenance, in kcal per day.
    public var maintenanceOffset: Double

    public init(
        birthDay: DayKey, sex: Sex, heightCm: Double, activity: ActivityLevel, objective: WeightObjective,
        weeklyRate: Double, targetKilograms: Double? = nil, startKilograms: Double? = nil,
        startDay: DayKey? = nil, maintenanceOffset: Double = 0
    ) {
        self.birthDay = birthDay
        self.sex = sex
        self.heightCm = heightCm
        self.activity = activity
        self.objective = objective
        self.weeklyRate = weeklyRate
        self.targetKilograms = targetKilograms
        self.startKilograms = startKilograms
        self.startDay = startDay
        self.maintenanceOffset = maintenanceOffset
    }

    public static let validAges = 13...110

    /// Completed years on a day.
    public func age(on day: DayKey) -> Int { (day.rawValue - birthDay.rawValue) / 10_000 }

    public func isValid(on day: DayKey) -> Bool {
        Self.validAges.contains(age(on: day)) && HeightUnit.validCentimeters.contains(heightCm)
            && weeklyRate.isFinite && (0...1).contains(weeklyRate) && maintenanceOffset.isFinite
            && [targetKilograms, startKilograms].compactMap(\.self).allSatisfy(WeightUnit.validKilograms.contains)
    }
}

/// A daily target worked out from a profile. A starting point, not a prescription.
public struct EnergyPlan: Hashable, Sendable {
    /// Why the plan differs from what was asked for.
    public enum Limit: String, CaseIterable, Sendable {
        /// Under 18: weight change needs professional guidance.
        case minor
        /// BMI is below 18.5, so no deficit is suggested.
        case underweight
        /// The target would mean a BMI below 18.5.
        case targetTooLow
        case targetReached
        /// More than 1% of body weight a week.
        case rateTooFast
        /// The deficit would exceed a quarter of maintenance.
        case deficitTooLarge
        /// The target would fall below the lowest intake Nuvia suggests.
        case minimumIntake

        /// True for limits that slow the chosen pace down instead of changing the objective.
        public var slowsPace: Bool { [.rateTooFast, .deficitTooLarge, .minimumIntake].contains(self) }
    }

    /// Basal metabolic rate, kcal per day.
    public let basal: Double
    /// Estimated daily expenditure, including anything learned from the diary.
    public let maintenance: Double
    /// Objective after safety limits.
    public let objective: WeightObjective
    public let calories: Double
    /// Expected change in kilograms per week, negative when losing.
    public let weeklyChange: Double
    public let goals: DailyGoals
    public let limits: [Limit]
    /// The pace asked for in kilograms per week, before any limit. Zero when maintaining.
    public let requestedRate: Double

    /// Energy the requested pace would take in theory, kcal per day.
    public var requestedAdjustment: Double { requestedRate * Self.energyPerKilogram / 7 }

    /// True when the target follows a slower pace than the one asked for.
    public var isPaceLimited: Bool { limits.contains(where: \.slowsPace) }

    /// Difference between the target and maintenance, kcal per day.
    public var adjustment: Double { calories - maintenance }

    public static let energyPerKilogram = 7_700.0
    static let maximumDeficit = 0.25

    public static func minimumIntake(_ sex: Sex) -> Double { sex == .male ? 1_500 : 1_200 }

    /// Mifflin-St Jeor (1990), kcal per day.
    public static func basalRate(kilograms: Double, heightCm: Double, age: Int, sex: Sex) -> Double {
        10 * kilograms + 6.25 * heightCm - 5 * Double(age) + (sex == .male ? 5 : -161)
    }

    /// Lowest target weight offered for a height.
    public static func minimumTarget(heightCm: Double) -> Double {
        BodyMass.kilograms(bmi: 18.5, heightCm: heightCm)
    }

    public init(profile: BodyProfile, kilograms: Double, today: DayKey) {
        let age = profile.age(on: today)
        let basal = Self.basalRate(
            kilograms: kilograms, heightCm: profile.heightCm, age: age, sex: profile.sex)
        let maintenance = max(basal * profile.activity.factor + profile.maintenanceOffset, basal)
        var limits: [Limit] = []
        var objective = profile.objective
        var rate = max(profile.weeklyRate, 0)

        if age < BodyMass.adultAge {
            if objective != .maintain { limits.append(.minor) }
            objective = .maintain
        } else if objective == .lose {
            let lowest = Self.minimumTarget(heightCm: profile.heightCm)
            if kilograms < lowest {
                limits.append(.underweight)
                objective = .maintain
            } else if let target = profile.targetKilograms, kilograms <= max(target, lowest) {
                limits.append(target < lowest ? .targetTooLow : .targetReached)
                objective = .maintain
            } else if let target = profile.targetKilograms, target < lowest {
                limits.append(.targetTooLow)
            }
        } else if objective == .gain, let target = profile.targetKilograms, kilograms >= target {
            limits.append(.targetReached)
            objective = .maintain
        }

        var calories = maintenance
        switch objective {
        case .maintain: break
        case .gain:
            rate = min(rate, 0.5)
            calories += rate * Self.energyPerKilogram / 7
        case .lose:
            if rate > kilograms * 0.01 {
                rate = kilograms * 0.01
                limits.append(.rateTooFast)
            }
            var deficit = rate * Self.energyPerKilogram / 7
            if deficit > maintenance * Self.maximumDeficit {
                deficit = maintenance * Self.maximumDeficit
                limits.append(.deficitTooLarge)
            }
            calories -= deficit
            // Someone whose maintenance is already below the minimum is not told to eat more.
            let minimum = min(Self.minimumIntake(profile.sex), maintenance)
            if calories < minimum {
                calories = minimum
                limits.append(.minimumIntake)
            }
        }
        calories = (calories / 10).rounded() * 10

        self.basal = basal
        self.maintenance = maintenance
        self.objective = objective
        self.calories = calories
        self.limits = limits
        requestedRate = objective == .maintain ? 0 : max(profile.weeklyRate, 0)
        weeklyChange = objective == .maintain ? 0 : (calories - maintenance) * 7 / Self.energyPerKilogram
        goals = Self.goals(
            calories: calories, objective: objective, kilograms: kilograms, heightCm: profile.heightCm)
    }

    /// The fastest offered pace that needs no limit; nil when even the slowest does.
    public static func fastestUnlimitedRate(profile: BodyProfile, kilograms: Double, today: DayKey) -> Double? {
        profile.objective.weeklyRates.sorted(by: >).first { rate in
            var option = profile
            option.weeklyRate = rate
            return !EnergyPlan(profile: option, kilograms: kilograms, today: today).isPaceLimited
        }
    }

    /// Protein by body weight, 30% of energy from fat, carbohydrate for the rest.
    static func goals(
        calories: Double, objective: WeightObjective, kilograms: Double, heightCm: Double
    ) -> DailyGoals {
        // Protein needs follow lean mass, so weight above BMI 30 does not add to them.
        let reference = min(kilograms, BodyMass.kilograms(bmi: 30, heightCm: heightCm))
        let perKilogram = objective == .maintain ? 1.4 : 1.6
        let protein = min(reference * perKilogram, calories * 0.35 / 4).rounded()
        let fat = (calories * 0.3 / 9).rounded()
        let fiber = max(DailyGoals.adequateFiber, (calories * 14 / 1_000).rounded())
        let carbs = max((calories - protein * 4 - fat * 9 - fiber * 2) / 4, 0).rounded()
        return DailyGoals(calories: calories, protein: protein, carbs: carbs, fat: fat, fiber: fiber)
    }
}
