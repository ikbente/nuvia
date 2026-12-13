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
            && weeklyRate.isFinite && (0...CustomPace.rates.upperBound).contains(weeklyRate) && maintenanceOffset.isFinite
            && [targetKilograms, startKilograms].compactMap(\.self).allSatisfy(WeightUnit.validKilograms.contains)
    }
}

/// A daily target worked out from a profile. A starting point, not a prescription.
///
/// `calories` is always the plain result for the chosen pace. Whether that is a good idea is a
/// separate question, answered by `zone` and `concerns`, which never change the result.
public struct EnergyPlan: Hashable, Sendable {
    /// Why the plan differs from the chosen objective, or what is wrong with the target weight.
    public enum Limit: String, CaseIterable, Sendable {
        /// Under 18: weight change needs professional guidance.
        case minor
        /// BMI is below 18.5, so no deficit is suggested.
        case underweight
        /// The target would mean a BMI below 18.5.
        case targetTooLow
        case targetReached
    }

    /// Why the chosen pace is not recommended for this person.
    public enum Concern: String, CaseIterable, Sendable {
        /// The deficit is as large as everything this person uses in a day.
        case unreachable
        /// So little food that it needs medical supervision.
        case medicalSupervision
        /// Below the lowest intake suggested for this person.
        case belowMinimum
        /// More than 1% of their body weight a week.
        case fastForBodyWeight
    }

    /// The fastest pace that still covers this person's minimum, and is neither aggressive nor
    /// more than 1% of their weight a week.
    public struct Alternative: Hashable, Sendable {
        public let calories: Double
        /// Kilograms per week, positive.
        public let weeklyRate: Double
    }

    /// Basal metabolic rate, kcal per day.
    public let basal: Double
    /// Estimated daily expenditure, including anything learned from the diary.
    public let maintenance: Double
    /// Objective after the limits.
    public let objective: WeightObjective
    /// The chosen pace in kilograms per week, always positive. Zero when maintaining.
    public let rate: Double
    /// Maintenance plus or minus the energy of the chosen pace. Not capped, so an extreme pace can
    /// lead to zero or less; `concerns` then contains `unreachable`.
    public let calories: Double
    /// The lowest intake suggested for this person: the guideline for their sex, or their
    /// maintenance where that is lower already.
    public let minimum: Double
    /// Only when `calories` is below what is suggested for this person.
    public let alternative: Alternative?
    /// Nutrients for `recommendedCalories`.
    public let goals: DailyGoals
    public let limits: [Limit]
    public let concerns: [Concern]

    /// What the diary is offered as a target: the result for the chosen pace, unless that is too
    /// little for this person.
    public var recommendedCalories: Double { alternative?.calories ?? calories }

    /// How demanding the chosen pace is. Nil when not losing weight.
    public var zone: PaceZone? { objective == .lose ? PaceZone(rate: rate) : nil }

    /// Maintenance as shown and calculated with. An estimate is not known to the calorie.
    public var roundedMaintenance: Double { Self.rounded(maintenance) }

    /// Energy of the chosen pace, kcal per day; negative when losing.
    public var adjustment: Double { calories - roundedMaintenance }

    public static let energyPerKilogram = 7_700.0
    /// Below this, diets are only used under medical supervision.
    static let supervisedIntake = 800.0

    /// Lower end of the intake that guidelines suggest for adults who lose weight.
    public static func minimumIntake(_ sex: Sex) -> Double { sex == .male ? 1_500 : 1_200 }

    /// Mifflin-St Jeor (1990), kcal per day.
    public static func basalRate(kilograms: Double, heightCm: Double, age: Int, sex: Sex) -> Double {
        10 * kilograms + 6.25 * heightCm - 5 * Double(age) + (sex == .male ? 5 : -161)
    }

    /// Lowest target weight offered for a height.
    public static func minimumTarget(heightCm: Double) -> Double {
        BodyMass.kilograms(bmi: 18.5, heightCm: heightCm)
    }

    private static func rounded(_ calories: Double) -> Double { (calories / 10).rounded() * 10 }

    public init(profile: BodyProfile, kilograms: Double, today: DayKey) {
        let age = profile.age(on: today)
        let basal = Self.basalRate(
            kilograms: kilograms, heightCm: profile.heightCm, age: age, sex: profile.sex)
        let exact = max(basal * profile.activity.factor + profile.maintenanceOffset, basal)
        let maintenance = Self.rounded(exact)
        var limits: [Limit] = []
        var objective = profile.objective

        if age < BodyMass.adultAge {
            limits.append(.minor)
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

        let rate = objective == .maintain ? 0 : max(profile.weeklyRate, 0)
        let energy = (rate * Self.energyPerKilogram / 7).rounded()
        let calories = objective == .lose ? maintenance - energy : maintenance + energy

        var concerns: [Concern] = []
        var alternative: Alternative?
        let minimum = min(Self.minimumIntake(profile.sex), maintenance)
        if objective == .lose {
            if calories < minimum {
                concerns.append(
                    calories <= 0 ? .unreachable : calories < Self.supervisedIntake ? .medicalSupervision : .belowMinimum)
                let slower = min(1, kilograms * 0.01) * Self.energyPerKilogram / 7
                let safer = max(minimum, maintenance - (slower / 5).rounded() * 5)
                alternative = Alternative(
                    calories: safer, weeklyRate: (maintenance - safer) * 7 / Self.energyPerKilogram)
            }
            if rate > kilograms * 0.01 { concerns.append(.fastForBodyWeight) }
        }

        self.basal = basal
        self.maintenance = exact
        self.objective = objective
        self.rate = rate
        self.calories = calories
        self.minimum = minimum
        self.alternative = alternative
        self.limits = limits
        self.concerns = concerns
        goals = Self.goals(
            calories: alternative?.calories ?? calories, objective: objective, kilograms: kilograms,
            heightCm: profile.heightCm)
    }

    /// The fastest of the offered paces that is moderate and raises no concern for this person, as
    /// a suggestion beside a more aggressive choice. Nil when even the slowest raises one.
    public static func moderateRate(profile: BodyProfile, kilograms: Double, today: DayKey) -> Double? {
        WeightObjective.lose.weeklyRates.sorted(by: >).first { rate in
            var option = profile
            option.weeklyRate = rate
            let plan = EnergyPlan(profile: option, kilograms: kilograms, today: today)
            return plan.zone == .moderate && plan.concerns.isEmpty
        }
    }

    /// What versions before 1.3 recommended. They capped the pace without saying so, which is only
    /// needed to recognise a target that still comes from them.
    static func cappedCalories(profile: BodyProfile, kilograms: Double, today: DayKey) -> Double? {
        let plan = EnergyPlan(profile: profile, kilograms: kilograms, today: today)
        guard plan.objective == .lose else { return nil }
        let deficit = min(
            min(plan.rate, 1, kilograms * 0.01) * energyPerKilogram / 7, plan.maintenance * 0.25)
        return rounded(max(plan.maintenance - deficit, plan.minimum))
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
