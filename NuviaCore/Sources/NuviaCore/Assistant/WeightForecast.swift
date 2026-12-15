import Foundation

/// A rough estimate of how body weight could change at a daily intake, calculated by Nuvia and
/// never by a language model.
///
/// It is a range, not a prediction. Maintenance is only known roughly, the body uses a little less
/// energy as it gets lighter, and in the first weeks water and stored carbohydrate move the scale
/// by more than fat does. The 7,700 kcal per kilogram rule only turns the energy difference into
/// an order of magnitude.
public struct WeightForecast: Codable, Hashable, Sendable {
    /// Where the maintenance estimate comes from.
    public enum Basis: String, Codable, Sendable {
        /// Measured from the diary and the weigh-ins of the last weeks, see `AdaptiveEnergy`.
        case measured
        /// From age, height, weight, sex and activity in the profile, with any accepted correction.
        case profile
    }

    /// The intake the question is about.
    public enum Intake: Hashable, Sendable {
        /// "1560 kcal a day"
        case daily(Double)
        /// "500 kcal less a day": negative for less than maintenance.
        case difference(Double)
        /// Nothing named: the current daily target.
        case target
    }

    public enum Concern: String, Codable, Sendable {
        /// Below the lowest intake Nuvia suggests for this person.
        case belowMinimum
        /// More than 1% of body weight a week.
        case fast
    }

    /// Why Nuvia gives no estimate.
    public enum Gap: Hashable, Sendable {
        case noWeight
        case noProfile
        /// No calories in the question and no daily target.
        case noIntake
        /// Under 18: weight change needs professional guidance.
        case minor
        /// Underweight and asking about eating less than maintenance.
        case underweight
        /// So little that it needs medical supervision.
        case tooLittle
    }

    public enum Outcome: Hashable, Sendable {
        case estimate(WeightForecast)
        case unavailable(Gap)
    }

    public var days: Int
    /// Kilocalories a day.
    public var intake: Double
    public var intakeIsTarget: Bool
    public var startKilograms: Double
    /// Maintenance at the start, kcal per day.
    public var maintenance: Double
    public var basis: Basis
    /// Change in kilograms after `days`, negative when losing. `likely` uses `maintenance`; `low`
    /// and `high` use it with the uncertainty of the basis.
    public var likely: Double
    public var low: Double
    public var high: Double
    /// Lowest intake suggested for this person, when `concerns` contains `belowMinimum`.
    public var minimum: Double
    public var concerns: [Concern]

    /// Days assumed when the question names no period.
    public static let usualDays = 30
    public static let longestDays = 365
    /// A smaller daily difference is within the error of any estimate.
    public static let steadyWithin = 100.0

    /// How far maintenance may be off: formulas miss by about a tenth for most people, a month of
    /// good records by less.
    static func uncertainty(_ basis: Basis) -> Double { basis == .measured ? 0.05 : 0.1 }

    /// Intake minus maintenance, kcal per day.
    public var difference: Double { intake - maintenance }
    public var isSteady: Bool { abs(difference) < Self.steadyWithin }

    // MARK: Calculation

    /// `snapshot` gives the profile, the current weight, the targets and the records for a
    /// measured maintenance.
    public static func make(for text: String, snapshot: DiarySnapshot) -> Outcome {
        guard let profile = snapshot.profile else { return .unavailable(.noProfile) }
        guard let kilograms = snapshot.kilograms else { return .unavailable(.noWeight) }
        let today = snapshot.today
        if profile.age(on: today) < BodyMass.adultAge { return .unavailable(.minor) }

        let plan = EnergyPlan(profile: profile, kilograms: kilograms, today: today)
        let status = AdaptiveEnergy.evaluate(
            totals: Statistics.dailyTotals(snapshot.entries.map { (day: $0.day, facts: $0.facts) }),
            weights: snapshot.weights, basal: plan.basal, today: today)
        var maintenance = plan.maintenance, basis = Basis.profile
        if case .ready(let measured) = status {
            maintenance = measured.maintenance
            basis = .measured
        }
        maintenance = (maintenance / 10).rounded() * 10

        let intake: Double
        let intakeIsTarget: Bool
        switch Self.intake(in: text) {
        case .daily(let calories):
            intake = calories
            intakeIsTarget = false
        case .difference(let calories):
            intake = maintenance + calories
            intakeIsTarget = false
        case .target:
            guard let goals = snapshot.goals(on: today) else { return .unavailable(.noIntake) }
            intake = goals.calories.rounded()
            intakeIsTarget = true
        }
        if intake < EnergyPlan.supervisedIntake { return .unavailable(.tooLittle) }
        if intake < maintenance, kilograms < EnergyPlan.minimumTarget(heightCm: profile.heightCm) {
            return .unavailable(.underweight)
        }

        let days = Self.days(in: text) ?? usualDays
        // Expenditure falls with weight as the formula does: 10 kcal per kilogram, times activity.
        let perKilogram = 10 * profile.activity.factor
        func change(_ maintenance: Double) -> Double {
            var weight = kilograms
            for _ in 0..<days {
                weight += (intake - maintenance - perKilogram * (weight - kilograms)) / EnergyPlan.energyPerKilogram
            }
            return weight - kilograms
        }
        let margin = maintenance * uncertainty(basis)
        let ends = [change(maintenance - margin), change(maintenance + margin)]

        var concerns: [Concern] = []
        if intake < plan.minimum { concerns.append(.belowMinimum) }
        if (maintenance - intake) * 7 / EnergyPlan.energyPerKilogram > kilograms * 0.01 { concerns.append(.fast) }

        return .estimate(
            WeightForecast(
                days: days, intake: intake, intakeIsTarget: intakeIsTarget, startKilograms: kilograms, maintenance: maintenance,
                basis: basis, likely: change(maintenance), low: ends.min()!, high: ends.max()!, minimum: plan.minimum,
                concerns: concerns))
    }

    // MARK: Reading the question

    /// Whether a question asks how weight would change, as opposed to how it did.
    public static func isAsked(in text: String) -> Bool {
        let words = SearchText.tokens(text).map(\.plain)
        let joined = " " + words.joined(separator: " ") + " "
        func has(_ any: [String]) -> Bool { any.contains { joined.contains(" \($0) ") } }
        func starts(_ any: [String]) -> Bool { any.contains { joined.contains(" \($0)") } }

        // "1.6 g of protein per kg" is not about the scale.
        let units = joined.replacingOccurrences(
            of: #" (per|par|a|the|le|du|each|chaque) (kg|kilo|kilogram|kilogramme|lb|pound) "#, with: " ", options: .regularExpression)
        let aboutWeight = has(["weight", "weigh", "poids", "lose", "loose", "slim", "gain"])
            || starts(["perd", "maigri", "grossi"])
            || ["kg", "kilo", "kilos", "lb", "lbs", "pound", "pounds", "livres"].contains { units.contains(" \($0) ") }
        guard aboutWeight else { return false }

        // Looking back belongs to the diary and the weight history.
        let past = [
            "last", "past", "since", "did", "i lost", "i gained", "have i lost", "have i gained", "i have lost", "i ve lost",
            "dernier", "derniers", "derniere", "dernieres", "passe", "passee", "depuis", "ai perdu", "ai pris", "ai maigri", "ai grossi",
            "ai je perdu", "ai je pris",
        ]
        if has(past) { return false }

        let hasCalories = Figure.scan(text).contains { $0.unit == .kilocalories }
        // "What should I eat to lose weight?" asks for food, not for a figure.
        return hasCalories || days(in: text) != nil
            || has(["how much", "how many", "combien"]) && has(["target", "objectif", "deficit", "surplus"])
    }

    /// The intake named in a question.
    static func intake(in text: String) -> Intake {
        guard let figure = Figure.scan(text).first(where: { $0.unit == .kilocalories && (50...6_000).contains($0.value) }) else {
            return .target
        }
        // Only next to the figure: "500 kcal less", "500 kcal de moins", "a deficit of 500 kcal".
        let plain = " " + SearchText.tokens(text).map(\.plain).joined(separator: " ") + " "
        let number = String(Int(figure.value.rounded()))
        let digits = plain.replacingOccurrences(of: #"(\d) (\d{3}) "#, with: "$1$2 ", options: .regularExpression)
        func near(_ words: [String], after: Bool) -> Bool {
            let unit = "(?:kcal|kilocalories?|calories?|cal)"
            let pattern = after
                ? " \(number) \(unit) (?:de |d )?(?:\(words.joined(separator: "|"))) "
                : " (?:\(words.joined(separator: "|"))) (?:of |de |d )?\(number) \(unit) "
            return digits.range(of: pattern, options: .regularExpression) != nil
        }
        let less = ["less", "fewer", "below", "under", "moins", "deficit", "en dessous"]
        let more = ["more", "extra", "above", "over", "plus", "surplus", "en plus"]
        if near(less, after: true) || near(["deficit"], after: false) { return .difference(-figure.value) }
        if near(more, after: true) || near(["surplus"], after: false) { return .difference(figure.value) }
        return .daily(figure.value)
    }

    /// "in 30 days", "dans 6 semaines", "in a month"; nil when no period is named.
    static func days(in text: String) -> Int? {
        let words = SearchText.tokens(text).map(\.plain)
        if let days = TimeFrame.days(in: words) { return min(max(days, 1), longestDays) }
        let one: [String: Int] = [
            "week": 7, "semaine": 7, "month": 30, "mois": 30, "year": 365, "an": 365, "annee": 365, "fortnight": 14, "quinzaine": 14,
        ]
        for (index, word) in words.enumerated() where index > 0 {
            guard let days = one[word], ["a", "one", "un", "une"].contains(words[index - 1]) else { continue }
            return days
        }
        return nil
    }
}
