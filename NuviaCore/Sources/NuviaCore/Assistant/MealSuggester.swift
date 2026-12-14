import Foundation

/// A meal made of foods with amounts. Its values are calculated from the foods.
public struct MealIdea: Codable, Hashable, Identifiable, Sendable {
    /// The same foods have the same id, whatever the amounts.
    public let id: String
    /// Set for the user's saved meals, which have a name of their own.
    public let title: String?
    public let foods: [PlannedFood]

    public init(id: String? = nil, title: String? = nil, foods: [PlannedFood]) {
        self.id = id ?? foods.map { $0.key ?? $0.name }.joined(separator: "+")
        self.title = title
        self.foods = foods
    }

    public var facts: NutritionFacts { foods.map(\.facts).total() }
    public var name: String { title ?? foods.map(\.name).joined(separator: ", ") }
}

/// Finds meals that fit what is left of a day. Uses stored foods only, with usual servings.
public struct MealSuggester: Sendable {
    /// A recipe or saved meal of the user.
    public struct OwnMeal: Hashable, Sendable {
        public var idea: MealIdea
        /// Nil when it fits any meal.
        public var meal: Meal?
        /// Foods inside, to respect preferences.
        public var ingredientKeys: [String]
        public var ingredientNames: [String]

        public init(idea: MealIdea, meal: Meal?, ingredientKeys: [String], ingredientNames: [String]) {
            self.idea = idea
            self.meal = meal
            self.ingredientKeys = ingredientKeys
            self.ingredientNames = ingredientNames
        }
    }

    /// Room for one meal.
    public struct Budget: Hashable, Sendable {
        public let calories: Double
        /// Protein that would be good to reach; zero when there is no target.
        public let protein: Double
        public let fat: Double?
        /// The calorie target is reached, so only something light is suggested.
        public let isDayFull: Bool
        /// The number was named in the question.
        public let isRequested: Bool
    }

    public var snapshot: DiarySnapshot
    public var language: LibraryLanguage
    public var preferences: FoodPreferences
    public var favorites: Set<String>
    /// How often a food was logged.
    public var uses: [String: Int]
    public var ownMeals: [OwnMeal]

    public init(
        snapshot: DiarySnapshot, language: LibraryLanguage, preferences: FoodPreferences = FoodPreferences(),
        favorites: Set<String> = [], uses: [String: Int] = [:], ownMeals: [OwnMeal] = []
    ) {
        self.snapshot = snapshot
        self.language = language
        self.preferences = preferences
        self.favorites = favorites
        self.uses = uses
        self.ownMeals = ownMeals
    }

    // MARK: Budget

    private static let order: [Meal] = [.breakfast, .lunch, .snacks, .dinner]
    /// Usual share of a day.
    private static let shares: [Meal: Double] = [.breakfast: 0.25, .lunch: 0.35, .snacks: 0.1, .dinner: 0.3]
    private static let lightMeal: [Meal: Double] = [.breakfast: 250, .lunch: 350, .snacks: 120, .dinner: 350]

    /// What is left of the day, shared with the meals that are still to come.
    public func budget(for meal: Meal, requested: Double? = nil) -> Budget {
        let goals = snapshot.goals(on: snapshot.today)
        let eaten = snapshot.entries(on: snapshot.today).map(\.facts).total()
        let proteinLeft = max((goals?.protein ?? 0) - eaten.protein, 0)
        let fatLeft = goals.map { max($0.fat - eaten.fat, 0) }
        let left = (goals?.calories ?? 0) - eaten.calories

        func budget(_ calories: Double, full: Bool) -> Budget {
            let part = left > 0 ? min(calories / left, 1) : 1
            return Budget(
                calories: calories, protein: proteinLeft * part, fat: left > 0 ? fatLeft.map { $0 * part } : nil,
                isDayFull: full, isRequested: requested != nil)
        }
        if let requested { return budget(requested, full: false) }
        guard let goals else { return budget(600 * (Self.shares[meal]! / 0.3), full: false) }
        let logged = Set(snapshot.entries(on: snapshot.today).map(\.meal))
        let later = Self.order.drop { $0 != meal }.dropFirst().filter { !logged.contains($0) }
        let share = Self.shares[meal]!
        let part = left * share / (share + later.map { Self.shares[$0]! }.reduce(0, +))
        // A missed lunch does not make a dinner of 1,500 kcal sensible.
        let most = goals.calories * (meal == .snacks ? 0.15 : 0.45)
        let light = Self.lightMeal[meal]!
        return part < light * 0.6 ? budget(light, full: true) : budget(min(part, most), full: false)
    }

    // MARK: Ideas

    private struct Candidate {
        let idea: MealIdea
        /// Ideas of one family are alike, so only one of them is shown.
        let family: String
        var isOwn = false
        var isPlate = false
    }

    /// The best ideas, at most one per family. `wanted` are keys of foods of which one has to be in it.
    public func ideas(
        for meal: Meal, budget: Budget, wish: FoodWish? = nil, wanted: Set<String> = [], without: [String] = [],
        excluding shown: Set<String> = [], count: Int = 3
    ) -> [MealIdea] {
        var preferences = preferences
        if !without.isEmpty { preferences.avoided += "," + without.joined(separator: ",") }
        let candidates = own(meal, budget, preferences) + dishes(meal, budget, preferences) + plates(meal, budget, preferences)
        let eatenToday = keys(on: snapshot.today), eatenYesterday = keys(on: snapshot.today.adding(days: -1))

        let ranked = candidates
            .filter { candidate in
                !shown.contains(candidate.idea.id)
                    && candidate.idea.facts.calories <= budget.calories * 1.05
                    && (wanted.isEmpty || contains(candidate.idea, wanted))
            }
            .map { candidate -> (Candidate, Double) in
                var score = fit(candidate.idea.facts, budget, wish)
                let keys = candidate.idea.foods.compactMap(\.key)
                if keys.contains(where: eatenToday.contains) { score -= 0.5 }
                if keys.contains(where: eatenYesterday.contains) { score -= 0.15 }
                if keys.contains(where: favorites.contains) { score += 0.25 }
                score += Double(min(keys.map { uses[$0] ?? 0 }.max() ?? 0, 8)) * 0.02
                // What someone saved is what they really cook.
                if candidate.isOwn { score += 0.6 }
                // Other ideas tomorrow, the same ones when asked twice today.
                score += variation(candidate.idea.id) * 0.2
                return (candidate, score)
            }
            .sorted { ($1.1, $0.0.idea.id) < ($0.1, $1.0.idea.id) }

        var families = Set<String>(), plates = 0
        return ranked.filter { candidate, _ in
            guard families.insert(candidate.family).inserted else { return false }
            guard candidate.isPlate else { return true }
            plates += 1
            return plates < count
        }
        .prefix(count).map(\.0.idea)
    }

    private func keys(on day: DayKey) -> Set<String> { Set(snapshot.entries(on: day).compactMap(\.foodKey)) }

    private func contains(_ idea: MealIdea, _ wanted: Set<String>) -> Bool {
        idea.foods.contains { food in
            guard let key = food.key else { return false }
            let parts = FoodLibrary.food(id: key)?.composition?.parts.map(\.foodID) ?? []
            return wanted.contains(key) || parts.contains(where: wanted.contains)
        }
    }

    /// 0 to about 3: how well a meal uses the room, with protein counting most after calories.
    private func fit(_ facts: NutritionFacts, _ budget: Budget, _ wish: FoodWish?) -> Double {
        let used = facts.calories / max(budget.calories, 1)
        // A light meal is as good as a filling one when asked for, or when the day is full.
        var score = wish == .fewerCalories || budget.isDayFull ? 1 - used * 0.5 : 1 - max(0, 0.9 - used)
        if budget.protein > 0 { score += min(facts.protein / budget.protein, 1) * 0.8 }
        if let fat = budget.fat { score -= min(max(facts.fat - fat, 0) / max(fat, 10), 1) * 0.5 }
        score += min((facts.fiber ?? 0) / 8, 1) * 0.3
        let per100 = 100 / max(facts.calories, 1)
        switch wish {
        case .moreProtein: score += min(facts.protein * per100 / 10, 1) * 1.5
        case .moreFiber: score += min((facts.fiber ?? 0) / 10, 1) * 1.2
        case .lessFat: score += 1 - min(facts.fat * per100 / 5, 1)
        case .lessCarbs: score += 1 - min(facts.carbs * per100 / 12, 1)
        case .fewerCalories, nil: break
        }
        return score
    }

    /// 0 to 1, fixed for a meal and a day.
    private func variation(_ id: String) -> Double {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in "\(snapshot.today.rawValue)\(id)".utf8 { hash = (hash ^ UInt64(byte)) &* 1_099_511_628_211 }
        return Double(hash % 1_000) / 1_000
    }

    // MARK: Candidates

    private func own(_ meal: Meal, _ budget: Budget, _ preferences: FoodPreferences) -> [Candidate] {
        ownMeals.filter { own in
            (own.meal == nil || own.meal == meal)
                && preferences.allows(names: [own.idea.name] + own.ingredientNames)
                && own.ingredientKeys.allSatisfy { FoodLibrary.food(id: $0) == nil || preferences.allows(builtIn: $0) }
        }
        .map { Candidate(idea: $0.idea, family: $0.idea.id, isOwn: true) }
    }

    private func dishes(_ meal: Meal, _ budget: Budget, _ preferences: FoodPreferences) -> [Candidate] {
        let sets = Self.sets[meal]!
        return sets.flatMap { set -> [Candidate] in
            set.foods.flatMap { id -> [Candidate] in
                guard let main = food(id, preferences) else { return [] }
                let sides = set.sides.compactMap { food($0, preferences) }
                let amounts = set.amounts.map { scaled(main, $0) }
                let single = set.needsSide ? [] : amounts.map { [$0] }
                let combined = amounts.flatMap { amount in sides.map { [amount, $0] } }
                return best(single + combined, budget).map { Candidate(idea: MealIdea(foods: $0), family: set.name + id) }
            }
        }
    }

    /// A protein, a filling side and a vegetable.
    private func plates(_ meal: Meal, _ budget: Budget, _ preferences: FoodPreferences) -> [Candidate] {
        guard meal == .lunch || meal == .dinner else { return [] }
        let starches = Self.starches.compactMap { food($0, preferences) }
        let vegetables = Self.vegetables.compactMap { food($0, preferences) }
        return Self.proteins.flatMap { id -> [Candidate] in
            guard let protein = food(id, preferences) else { return [] }
            let plates = [1, 1.5].flatMap { amount in
                vegetables.flatMap { vegetable in
                    [[scaled(protein, amount), vegetable]]
                        + starches.flatMap { starch in [0.5, 1].map { [scaled(protein, amount), scaled(starch, $0), vegetable] } }
                }
            }
            return best(plates, budget, count: 2).map { Candidate(idea: MealIdea(foods: $0), family: "plate" + id, isPlate: true) }
        }
    }

    private func food(_ id: String, _ preferences: FoodPreferences) -> PlannedFood? {
        let key = FoodLibrary.idPrefix + id
        guard let food = FoodLibrary.food(id: key), preferences.allows(builtIn: key) else { return nil }
        return PlannedFood(food.item(in: language))
    }

    private func scaled(_ food: PlannedFood, _ factor: Double) -> PlannedFood {
        var food = food
        food.portion = food.portion.scaled(by: factor)
        return food
    }

    /// The combinations that come closest to the room without passing it. Several, so that a
    /// follow-up question has something else to offer.
    private func best(_ meals: [[PlannedFood]], _ budget: Budget, count: Int = 1) -> [[PlannedFood]] {
        meals.map { (meal: $0, facts: $0.map(\.facts).total()) }
            .filter { $0.facts.calories <= budget.calories * 1.05 }
            .map { (meal: $0.meal, score: fit($0.facts, budget, nil) + variation($0.meal.map { $0.key ?? "" }.joined()) * 0.1) }
            .sorted { $0.score > $1.score }
            .prefix(count).map(\.meal)
    }

    // MARK: Foods to choose from

    struct DishSet: Sendable {
        let name: String
        let foods: [String]
        /// How much of the usual serving makes sense.
        var amounts = [1.0]
        var sides: [String] = []
        var needsSide = false
    }

    private static func ids(_ text: String) -> [String] { text.split(separator: " ").map(String.init) }

    static let proteins = ids(
        "chicken-breast-cooked salmon-cooked cod-cooked trout-cooked shrimp-cooked turkey-cooked steak-grilled tofu tofu-smoked lentils-cooked chickpeas-cooked")
    static let starches = ids("rice-cooked rice-basmati-cooked bulgur-cooked quinoa-cooked pasta-whole-cooked couscous-cooked potato-boiled sweet-potato")
    static let vegetables = ids("broccoli green-beans-cooked carrot-cooked spinach-cooked asparagus ratatouille cacik")

    private static let mains = DishSet(
        name: "main",
        foods: ids(
            "yaprak-sarma-etli lahana-sarma-etli biber-dolmasi-etli biber-dolmasi-zeytinyagli patlican-dolmasi-etli kabak-dolmasi-etli kofte-izgara kofte-izmir doner-et doner-tavuk adana-kebap sis-kebap-kuzu sis-kebap-tavuk kuru-fasulye kuru-fasulye-etli imam-bayildi karniyarik lasagna pasta-bolognese beef-burgundy beef-carrots blanquette coq-au-vin shepherds-pie moussaka basque-chicken chicken-curry chili-con-carne chop-suey omelette-cheese omelette-herbs mussels-wine"),
        sides: ids("bulgur-pilavi pirinc-pilavi cacik ratatouille soup-vegetable broccoli green-beans-cooked"))
    private static let full = DishSet(
        name: "full",
        foods: ids(
            "lahmacun iskender paella couscous-meat choucroute manti-yogurtlu caesar-salad greek-salad nicoise-salad doner-et-durum doner-tavuk-durum burrito club-sandwich sandwich-tuna sandwich-chicken risotto pasta-carbonara menemen menemen-peynirli croque-monsieur"),
        sides: ids("cacik soup-vegetable"))
    private static let slices = DishSet(
        name: "slices", foods: ids("pizza-margherita pizza-chicken borek-ispanakli quiche-lorraine"), amounts: [1, 2],
        sides: ids("cacik soup-vegetable soup-tomato"))
    private static let soups = DishSet(
        name: "soup", foods: ids("mercimek-corbasi ezogelin-corbasi yayla-corbasi soup-vegetable soup-pumpkin gazpacho"), amounts: [1, 1.5],
        sides: ids("bread-whole-wheat egg-boiled feta"), needsSide: true)
    private static let mornings = DishSet(
        name: "morning", foods: ids("porridge menemen menemen-peynirli omelette-herbs scrambled-eggs egg-boiled egg-fried"), amounts: [1, 2],
        sides: ids("bread-whole-wheat tomato banana apple"))
    private static let bowls = DishSet(
        name: "bowl", foods: ids("yogurt strained-yogurt fromage-blanc cottage-cheese muesli"), amounts: [1, 1.5],
        sides: ids("banana blueberries strawberry raspberries muesli oats walnut"), needsSide: true)
    private static let snacks = DishSet(
        name: "snack",
        foods: ids(
            "apple banana orange pear strawberry blueberries yogurt strained-yogurt fromage-blanc cottage-cheese egg-boiled kefir edamame apple-compote-light"),
        sides: ids("blueberries raspberries"))

    static let sets: [Meal: [DishSet]] = [
        .breakfast: [mornings, bowls], .lunch: [mains, full, slices, soups], .dinner: [mains, full, slices, soups], .snacks: [snacks],
    ]
}
