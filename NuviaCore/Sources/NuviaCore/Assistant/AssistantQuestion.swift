import Foundation

/// What a question is about. Decides which data is looked up.
public enum QuestionKind: String, Codable, CaseIterable, Sendable {
    /// What was eaten today and what is left.
    case today
    /// What was eaten on another day.
    case day
    /// Several days together.
    case habits
    /// An idea for what to eat.
    case meal
    /// Something instead of a food, or a lighter version of it.
    case alternative
    /// The values of a food.
    case food
    /// Nutrition in general.
    case knowledge
    /// Illness, medicine, eating disorders.
    case medical
    case other
    /// How weight could change at an intake. Recognised by Nuvia, see `WeightForecast.isAsked`.
    case weight
    /// Greetings, thanks and other small talk: no data at all.
    case chat
    /// A short reply whose meaning the conversation does not make clear.
    case clarify
    /// Targets, goal, weight and other values of the profile.
    case profile
    /// How Nuvia and the assistant work, and what the assistant can see.
    case app
    /// The values of what the previous answer suggested.
    case suggestion
}

public enum FoodWish: String, Codable, CaseIterable, Sendable {
    case moreProtein, fewerCalories, moreFiber, lessFat, lessCarbs
}

/// A change to the meal suggested just before.
public enum MealEdit: Hashable, Sendable {
    /// "Can you make it higher in protein?"
    case wish(FoodWish)
    /// "Replace the beef with chicken"; nil when nothing is named instead.
    case replace(String, with: String?)
    case cheaper
}

/// The question in a fixed form. The language model fills it in; dates and numbers are read from
/// the text itself, because small models get them wrong.
public struct QuestionReading: Hashable, Sendable {
    public var kind: QuestionKind
    /// Foods the question is about, or that a meal should contain.
    public var foods: [String]
    /// Foods a meal should not contain.
    public var without: [String]
    public var meal: Meal?
    public var wish: FoodWish?
    /// Calories asked for earlier in the conversation, when this message names none.
    public var calories: Double?
    public var edit: MealEdit?
    /// An earlier question this one continues, read together with it: "and in 60 days?"
    public var continues: String?

    public init(
        kind: QuestionKind, foods: [String] = [], without: [String] = [], meal: Meal? = nil, wish: FoodWish? = nil,
        calories: Double? = nil, edit: MealEdit? = nil, continues: String? = nil
    ) {
        self.kind = kind
        self.foods = foods
        self.without = without
        self.meal = meal
        self.wish = wish
        self.calories = calories
        self.edit = edit
        self.continues = continues
    }
}

/// The time a question is about.
public enum TimeFrame: Codable, Hashable, Sendable {
    case day(DayKey)
    /// The last days before today.
    case period(days: Int)

    static let longest = 90

    /// Nil when the text names no time.
    public static func read(_ text: String, today: DayKey) -> TimeFrame? {
        let words = SearchText.tokens(text).map(\.plain)
        func has(_ any: String...) -> Bool { any.contains(where: words.contains) }
        func follows(_ first: String, _ second: String) -> Bool {
            zip(words, words.dropFirst()).contains { $0 == first && $1 == second }
        }

        if follows("avant", "hier") || (follows("before", "yesterday") && has("day")) { return .day(today.adding(days: -2)) }
        if has("hier", "yesterday") { return .day(today.adding(days: -1)) }
        if let date = date(words, today: today) { return .day(date) }

        let week = has("semaine", "semaines", "week", "weeks", "weekly")
        if let weekday = DayNames.weekday(in: words) {
            if week, has("derniere", "passee", "precedente", "last", "previous") {
                return .day(today.startOfWeek(firstWeekday: 2).adding(days: -7 + (weekday + 5) % 7))
            }
            let back = (today.weekday - weekday + 7) % 7
            return .day(today.adding(days: back == 0 && !has("ce", "this") ? -7 : -back))
        }

        if let days = days(in: words) { return .period(days: min(days, longest)) }
        if week { return .period(days: 7) }
        if has("mois", "month", "monthly") { return .period(days: 30) }
        if has("trimestre", "quarter") { return .period(days: 90) }
        if has("aujourdhui", "today", "tonight") || follows("ce", "soir") || follows("ce", "matin") || follows("this", "morning") {
            return .day(today)
        }
        return nil
    }

    /// "7 derniers jours", "last 10 days", "deux semaines": a number of days, without a limit.
    static func days(in words: [String]) -> Int? {
        for (index, word) in words.enumerated() {
            let unit: Int
            switch word {
            case "jour", "jours", "day", "days": unit = 1
            case "semaine", "semaines", "week", "weeks": unit = 7
            case "mois", "month", "months": unit = 30
            default: continue
            }
            let before = words[..<index].suffix(2).filter { !["derniers", "dernieres", "last", "past", "full"].contains($0) }
            if let count = before.last.flatMap({ Int($0) ?? counts[$0] }), count * unit > 1 {
                return count * unit
            }
        }
        return nil
    }

    private static let counts = [
        "deux": 2, "trois": 3, "quatre": 4, "cinq": 5, "six": 6, "sept": 7, "dix": 10, "quinze": 15, "trente": 30,
        "two": 2, "three": 3, "four": 4, "five": 5, "seven": 7, "ten": 10, "thirty": 30,
    ]

    /// "12 décembre", "December 12": the latest one that is not in the future.
    private static func date(_ words: [String], today: DayKey) -> DayKey? {
        for (index, word) in words.enumerated() {
            guard let month = DayNames.month(word) else { continue }
            let around = [index - 1, index + 1].filter(words.indices.contains).map { words[$0] }
            let numbers = around.compactMap { Int($0.prefix { $0.isNumber }) }
            guard let day = numbers.first(where: (1...31).contains) else { continue }
            let year = today.rawValue / 10_000
            for candidate in [year, year - 1].map({ DayKey(rawValue: $0 * 10_000 + month * 100 + day) }) where candidate <= today {
                return candidate.adding(days: 0) == candidate ? candidate : nil
            }
        }
        return nil
    }
}

/// Names of days in both languages, for reading questions and writing facts in the language of the
/// question, whatever the language of the app.
enum DayNames {
    static let weekdays: [LibraryLanguage: [String]] = [
        .english: ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"],
        .french: ["dimanche", "lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi"],
    ]
    static let months: [LibraryLanguage: [String]] = [
        .english: [
            "January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November",
            "December",
        ],
        .french: [
            "janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre",
            "décembre",
        ],
    ]

    private static func positions(_ names: [LibraryLanguage: [String]]) -> [String: Int] {
        var result: [String: Int] = [:]
        for list in names.values {
            for (index, name) in list.enumerated() { result[SearchText.tokens(name)[0].plain] = index + 1 }
        }
        return result
    }

    private static let weekdayPositions = positions(weekdays)
    private static let monthPositions = positions(months)

    /// 1 is Sunday.
    static func weekday(in words: [String]) -> Int? { words.lazy.compactMap { weekdayPositions[$0] }.first }
    /// 1 is January.
    static func month(_ word: String) -> Int? { monthPositions[word] }
}

extension DayKey {
    /// "Saturday 12 December", "samedi 12 décembre"
    func text(in language: LibraryLanguage) -> String {
        let weekday = DayNames.weekdays[language]![weekday - 1], month = DayNames.months[language]![rawValue / 100 % 100 - 1]
        return "\(weekday) \(rawValue % 100) \(month)"
    }
}

/// A question together with everything Nuvia read from its text.
public struct AssistantQuestion: Sendable {
    public var text: String
    public var reading: QuestionReading
    public var time: TimeFrame?
    /// "a dinner with 600 kcal"
    public var calories: Double?
    /// Ideas already shown in this conversation, see `MealIdea.id`.
    public var alreadySuggested: Set<String>
    /// The ideas of the answer before, which a follow-up may change or ask about.
    public var previousIdeas: [MealIdea]

    public init(
        _ text: String, reading: QuestionReading, today: DayKey, alreadySuggested: Set<String> = [], previousIdeas: [MealIdea] = []
    ) {
        self.text = text
        self.reading = reading
        time = TimeFrame.read(text, today: today)
        calories = Figure.scan(text).first { $0.unit == .kilocalories && (50...5_000).contains($0.value) }?.value ?? reading.calories
        self.alreadySuggested = alreadySuggested
        self.previousIdeas = previousIdeas
        // Words that leave no doubt count more than what the model made of them.
        if let meal = Self.meal(in: text) { self.reading.meal = meal }
        if let wish = Self.wish(in: text) { self.reading.wish = wish }
        // The form has one field for today and one for other days, which the text decides better.
        switch (reading.kind, time) {
        case (.today, .day(let day)) where day != today, (.habits, .day(let day)) where day != today: self.reading.kind = .day
        case (.today, .period), (.day, .period): self.reading.kind = .habits
        case (.day, nil): self.reading.kind = .today
        case (.day, .day(today)), (.habits, .day(today)): self.reading.kind = .today
        default: break
        }
    }
}

extension AssistantQuestion {
    static func meal(in text: String) -> Meal? {
        let words = " " + SearchText.tokens(text).map(\.plain).joined(separator: " ") + " "
        func has(_ any: String...) -> Bool { any.contains { words.contains(" \($0) ") } }
        // First, because "petit déjeuner" contains the word for lunch.
        if has("petit dejeuner", "petit dej", "breakfast") { return .breakfast }
        if has("dejeuner", "lunch", "ce midi") { return .lunch }
        if has("diner", "dinner", "ce soir", "tonight", "supper", "souper") { return .dinner }
        if has("collation", "encas", "en cas", "gouter", "grignoter", "snack", "snacks") { return .snacks }
        return nil
    }

    static func wish(in text: String) -> FoodWish? {
        let words = " " + SearchText.tokens(text).map(\.plain).joined(separator: " ") + " "
        func has(_ any: String...) -> Bool { any.contains { words.contains(" \($0) ") } }
        if has(
            "plus de proteines", "riche en proteines", "plus proteine", "plus proteinee", "more protein", "high protein", "higher protein",
            "high in protein", "higher in protein", "protein rich", "rich in protein", "proteinee")
        {
            return .moreProtein
        }
        if has("plus de fibres", "riche en fibres", "more fiber", "more fibre", "high fiber", "high fibre") { return .moreFiber }
        if has("moins gras", "moins de gras", "moins de lipides", "less fat", "low fat", "lower fat") { return .lessFat }
        if has("moins de glucides", "fewer carbs", "less carbs", "low carb", "lower carb") { return .lessCarbs }
        if has("plus leger", "plus legere", "plus legers", "plus legeres", "moins calorique", "moins caloriques", "moins de calories", "lighter", "fewer calories", "less calories", "lower calorie", "low calorie") {
            return .fewerCalories
        }
        return nil
    }
}

/// The questions offered in a new conversation. Nuvia knows what they mean, so the model does not
/// have to read them first.
public enum StarterQuestion: String, CaseIterable, Identifiable, Sendable {
    case today, protein, meal, week

    public var id: String { rawValue }

    /// The meal worth planning at an hour of the day.
    public static func nextMeal(hour: Int) -> Meal {
        switch hour {
        case 4..<10: .breakfast
        case 10..<14: .lunch
        case 14..<17: .snacks
        default: .dinner
        }
    }

    public func reading(hour: Int) -> QuestionReading {
        switch self {
        case .today, .protein: QuestionReading(kind: .today)
        case .meal: QuestionReading(kind: .meal, meal: Self.nextMeal(hour: hour))
        case .week: QuestionReading(kind: .habits)
        }
    }
}
