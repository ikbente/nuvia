import Foundation

/// What the assistant may know about the user: a plain copy of the diary, the targets and the
/// profile, read at the moment of a question. Nothing can be changed through it.
public struct DiarySnapshot: Sendable {
    public struct Entry: Hashable, Sendable {
        public var day: DayKey
        public var meal: Meal
        public var name: String
        public var foodKey: String?
        /// "1.5 × bowl", in the language of the app.
        public var amount: String
        public var facts: NutritionFacts

        public init(day: DayKey, meal: Meal, name: String, foodKey: String?, amount: String, facts: NutritionFacts) {
            self.day = day
            self.meal = meal
            self.name = name
            self.foodKey = foodKey
            self.amount = amount
            self.facts = facts
        }
    }

    /// Targets in force from a day on.
    public struct Target: Hashable, Sendable {
        public var from: DayKey
        public var goals: DailyGoals

        public init(from: DayKey, goals: DailyGoals) {
            self.from = from
            self.goals = goals
        }
    }

    /// How far back the diary is read. Long enough to compare 90 days with the 90 before.
    public static let reach = 180

    public var today: DayKey
    /// Hour of the day, 0 to 23.
    public var hour: Int
    /// In the order they were eaten.
    public var entries: [Entry]
    public var targets: [Target]
    public var profile: BodyProfile?
    public var kilograms: Double?
    /// Weigh-ins of the last weeks, oldest first, for a maintenance measured from the records.
    public var weights: [WeightPoint]

    public init(
        today: DayKey, hour: Int, entries: [Entry] = [], targets: [Target] = [], profile: BodyProfile? = nil,
        kilograms: Double? = nil, weights: [WeightPoint] = []
    ) {
        self.today = today
        self.hour = hour
        self.entries = entries
        self.targets = targets
        self.profile = profile
        self.kilograms = kilograms
        self.weights = weights
    }

    /// Nil before the first target was set.
    public func goals(on day: DayKey) -> DailyGoals? {
        targets.filter { $0.from <= day }.max { $0.from < $1.from }?.goals
    }

    public func entries(on day: DayKey) -> [Entry] { entries.filter { $0.day == day } }

    public var plan: EnergyPlan? {
        guard let profile, let kilograms else { return nil }
        return EnergyPlan(profile: profile, kilograms: kilograms, today: today)
    }
}

/// A food with an amount, as suggested or found. Carries its own values, like a diary entry, so an
/// old conversation keeps showing what was suggested then.
public struct PlannedFood: Codable, Hashable, Sendable {
    public var key: String?
    public var name: String
    public var basis: NutritionBasis
    /// Nutrition for `basis`.
    public var values: NutritionFacts
    public var servings: [PortionUnit]
    public var portion: Portion

    public init(
        key: String?, name: String, basis: NutritionBasis, values: NutritionFacts, servings: [PortionUnit], portion: Portion
    ) {
        self.key = key
        self.name = name
        self.basis = basis
        self.values = values
        self.servings = servings
        self.portion = portion
    }

    public init(_ item: FoodItem, portion: Portion? = nil) {
        self.init(
            key: item.source == .logged ? nil : item.id, name: item.name, basis: item.basis, values: item.facts,
            servings: item.servings, portion: portion ?? item.defaultPortion)
    }

    /// Nutrition for the amount.
    public var facts: NutritionFacts { portion.facts(for: values, basis: basis) }

    public func draft(meal: Meal, day: DayKey) -> EntryDraft {
        EntryDraft(
            name: name, foodKey: key, basis: basis, facts: values, servings: servings, portion: portion, meal: meal, day: day)
    }
}
