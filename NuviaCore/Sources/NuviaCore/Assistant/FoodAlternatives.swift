import Foundation

/// Foods to have instead of another one, and lighter versions of dishes whose recipe is known.
public enum FoodAlternatives {
    /// Foods that can take each other's place on a plate. A food may be in several groups; the
    /// first group counts most.
    static let groups: [[String]] = [
        "rice-cooked rice-brown-cooked rice-basmati-cooked bulgur-cooked quinoa-cooked couscous-cooked lentils-cooked potato-boiled cauliflower",
        "pasta-cooked pasta-whole-cooked noodles-cooked rice-noodles-cooked zucchini lentils-cooked",
        "bulgur-pilavi pirinc-pilavi pirinc-pilavi-sehriyeli bulgur-cooked rice-cooked rice-basmati-cooked quinoa-cooked fried-rice",
        "fries hash-browns potato-boiled mashed-potatoes potato-gratin sweet-potato potato-salad onion-rings",
        "bread-white bread-crusty baguette bread-whole-wheat bread-rye pita bagel tortilla-wheat tortilla-corn",
        "croissant pain-au-chocolat brioche bread-whole-wheat crepe pancakes waffle donut donut-jam muffin-blueberry",
        "cornflakes muesli puffed-rice porridge",
        "milk milk-2 milk-skimmed soy-drink almond-drink oat-drink kefir",
        "yogurt strained-yogurt yogurt-fruit fromage-blanc fromage-blanc-0 petit-suisse cottage-cheese kefir",
        "cream creme-fraiche coconut-milk yogurt fromage-blanc fromage-blanc-0 strained-yogurt",
        "cream-cheese ricotta cottage-cheese fromage-blanc",
        "white-cheese feta kasar mozzarella mozzarella-fresh camembert brie emmental reblochon gruyere goat-cheese roquefort cheddar raclette cottage-cheese",
        "beef-mince-cooked steak-grilled roast-beef chicken-breast-cooked turkey-cooked kofte-izgara lentils-cooked",
        "pork-chop pork-loin steak-grilled chicken-breast-cooked turkey-cooked duck-breast",
        "chicken-breast-cooked turkey-cooked roast-chicken fried-chicken chicken-nuggets cordon-bleu tofu",
        "ham-cooked ham-cured ham-turkey bacon salami dry-sausage rillettes foie-gras turkey-cooked",
        "sausage-pork merguez chicken-breast-cooked turkey-cooked",
        "salmon-cooked trout-cooked cod-cooked shrimp-cooked fish-breaded salmon-smoked mackerel-smoked",
        "tuna-oil tuna sardines-oil mackerel-smoked",
        "egg-fried egg-boiled scrambled-eggs omelette-herbs omelette-cheese egg-white",
        "doner-et doner-tavuk sis-kebap-tavuk sis-kebap-kuzu adana-kebap kofte-izgara",
        "doner-et-durum doner-tavuk-durum doner-ekmek-arasi kebab-pita iskender sis-kebap-tavuk doner-tavuk burrito",
        "yaprak-sarma-zeytinyagli yaprak-sarma-etli lahana-sarma-etli lahana-sarma-zeytinyagli biber-dolmasi-etli biber-dolmasi-zeytinyagli patlican-dolmasi-etli kabak-dolmasi-etli",
        "karniyarik imam-bayildi moussaka patlican-dolmasi-etli ratatouille stuffed-tomatoes",
        "kuru-fasulye kuru-fasulye-etli chili-con-carne lentils-cooked",
        "lahmacun pide-kiymali pide-peynirli pide-kusbasili pizza-margherita pizza-ham pizza-pepperoni pizza-chicken",
        "pizza-margherita pizza-ham pizza-pepperoni pizza-chicken lahmacun quiche-lorraine",
        "borek-peynirli borek-kiymali borek-ispanakli borek-patatesli sigara-boregi su-boregi samosa nem spring-roll",
        "manti-yogurtlu manti-sade ravioli dumplings gnocchi",
        "lasagna pasta-bolognese pasta-carbonara mac-and-cheese ravioli gnocchi risotto pasta-whole-cooked",
        "hamburger cheeseburger hot-dog doner-tavuk-durum sandwich-chicken",
        "sandwich-ham-butter sandwich-ham-cheese sandwich-chicken sandwich-tuna sandwich-salmon club-sandwich panini croque-monsieur croque-madame grilled-cheese",
        "beef-burgundy beef-carrots blanquette coq-au-vin basque-chicken chicken-curry",
        "shepherds-pie duck-parmentier moussaka lasagna potato-gratin tartiflette",
        "caesar-salad nicoise-salad greek-salad tabbouleh coleslaw potato-salad",
        "cacik haydari hummus guacamole",
        "butter margarine olive-oil rapeseed-oil sunflower-oil coconut-oil avocado",
        "mayonnaise mustard yogurt ketchup barbecue-sauce caesar-dressing",
        "crisps popcorn pretzels crackers prawn-crackers rice-cake mixed-nuts",
        "cereal-bar cereal-bar-fruit granola-bar apple banana yogurt",
        "milk-chocolate white-chocolate dark-chocolate hazelnut-spread",
        "sugar honey maple-syrup jam syrup",
        "cola orange-soda ginger-ale iced-tea energy-drink fruit-nectar water tea coconut-water",
        "orange-juice apple-juice fruit-nectar orange apple water",
        "coffee-milk hot-chocolate milkshake coffee espresso tea",
        "beer beer-light beer-alcohol-free cider wine-red wine-white",
        "ice-cream sorbet yogurt-fruit fromage-blanc strawberry",
        "baklava-fistikli baklava-cevizli kadayif kunefe revani sutlac lokum-sade",
        "chocolate-mousse creme-brulee creme-caramel rice-pudding sutlac tiramisu floating-island fromage-blanc",
        "cheesecake apple-pie pumpkin-pie pecan-pie chocolate-fondant brownie fruit-cake apple-compote",
        "cookie shortbread brownie dark-chocolate apple",
        "apple-compote apple-compote-light apple pear",
    ].map { $0.split(separator: " ").map(String.init) }

    /// Alternatives for a built-in food, the best first. `wish` nil means fewer calories.
    public static func find(
        for id: String, wish: FoodWish?, preferences: FoodPreferences, language: LibraryLanguage, count: Int = 4
    ) -> [PlannedFood] {
        guard let food = FoodLibrary.food(id: id) else { return [] }
        let short = String(id.dropFirst(FoodLibrary.idPrefix.count))
        var others: [String] = []
        for group in groups where group.contains(short) {
            for other in group where other != short && !others.contains(other) { others.append(other) }
        }
        if others.isEmpty {
            others = FoodLibrary.foods.filter { $0.category == food.category && $0.id != id && !FoodMatcher.isRaw($0.id) }
                .map { String($0.id.dropFirst(FoodLibrary.idPrefix.count)) }
        }
        let original = PlannedFood(food.item(in: language)).facts
        return others
            .compactMap { other -> (PlannedFood, Double)? in
                let key = FoodLibrary.idPrefix + other
                guard let item = FoodLibrary.food(id: key)?.item(in: language), preferences.allows(builtIn: key) else { return nil }
                let planned = PlannedFood(item)
                return gain(planned.facts, over: original, wish ?? .fewerCalories).map { (planned, $0) }
            }
            .sorted { ($1.1, $0.0.name) < ($0.1, $1.0.name) }
            .prefix(count).map(\.0)
    }

    /// How much better a usual serving is, or nil when it is not clearly better.
    private static func gain(_ new: NutritionFacts, over old: NutritionFacts, _ wish: FoodWish) -> Double? {
        func less(_ value: KeyPath<NutritionFacts, Double>) -> Double? {
            let before = old[keyPath: value], after = new[keyPath: value]
            return before > 0 && after <= before * 0.85 ? 1 - after / before : nil
        }
        switch wish {
        case .fewerCalories: return less(\.calories)
        case .lessFat: return less(\.fat)
        case .lessCarbs: return less(\.carbs)
        case .moreProtein:
            // More protein for the same energy, and not merely a tiny serving of it.
            let before = old.protein / max(old.calories, 1), after = new.protein / max(new.calories, 1)
            return new.protein >= 5 && new.protein >= old.protein * 0.9 && after >= before * 1.2 ? after / max(before, 0.005) : nil
        case .moreFiber:
            guard let after = new.fiber, after >= 2, after >= (old.fiber ?? 0) * 1.3 else { return nil }
            return after - (old.fiber ?? 0)
        }
    }

    // MARK: Lighter versions

    /// A dish with one ingredient halved, per usual serving.
    public struct Lighter: Hashable, Sendable {
        public let ingredient: String
        public let gramsBefore: Double
        public let gramsAfter: Double
        public let before: NutritionFacts
        public let after: NutritionFacts
    }

    public struct Contributor: Hashable, Sendable {
        public let name: String
        public let grams: Double
        public let calories: Double
    }

    /// What the energy of one usual serving comes from, the largest part first.
    public static func contributors(to id: String, language: LibraryLanguage, count: Int = 3) -> [Contributor] {
        parts(of: id).map { part in
            Contributor(
                name: part.food.item(in: language).name, grams: part.grams, calories: part.facts.calories)
        }
        .sorted { $0.calories > $1.calories }
        .prefix(count).map(\.self)
    }

    /// Halves the ingredient that can be reduced most easily: fat first, then sugar, cheese or nuts.
    public static func lighter(_ id: String, language: LibraryLanguage) -> Lighter? {
        let parts = parts(of: id)
        let before = parts.map(\.facts).total()
        func largest(_ categories: [BuiltInFood.Category]) -> Int? {
            parts.indices.filter { categories.contains(parts[$0].food.category) }.max { parts[$0].facts.calories < parts[$1].facts.calories }
        }
        for categories in [[BuiltInFood.Category.fat], [.sweet], [.dairy], [.nut, .sauce]] {
            guard let index = largest(categories) else { continue }
            let part = parts[index]
            let after = before + part.facts.scaled(by: -0.5)
            // Not worth mentioning below 5%.
            guard before.calories - after.calories >= max(before.calories * 0.05, 10) else { continue }
            return Lighter(
                ingredient: part.food.item(in: language).name, gramsBefore: part.grams, gramsAfter: part.grams / 2,
                before: before, after: after)
        }
        return nil
    }

    private struct Part {
        let food: BuiltInFood
        let grams: Double
        let facts: NutritionFacts
    }

    /// The recipe scaled to one usual serving.
    private static func parts(of id: String) -> [Part] {
        guard let dish = FoodLibrary.food(id: id), let composition = dish.composition, composition.cookedWeight > 0 else { return [] }
        let share = dish.item(in: .english).defaultPortion.baseAmount / composition.cookedWeight
        return composition.parts.compactMap { part in
            guard let food = FoodLibrary.food(id: part.foodID) else { return nil }
            let grams = part.grams * share
            return Part(food: food, grams: grams, facts: food.item(in: .english).facts.scaled(by: grams / 100))
        }
    }
}

/// Finds the stored food someone wrote about.
public enum FoodLookup {
    /// `found`: what the app's own search returns for the name, best first. The user's own foods come
    /// first, then the reviewed everyday names. Empty when nothing really has that name.
    public static func candidates(_ name: String, found: [FoodItem], language: LibraryLanguage) -> [FoodItem] {
        let words = Set(SearchText.tokens(name).filter { !SearchText.fillers.contains($0.folded) }.map(\.folded))
        guard !words.isEmpty else { return [] }
        func has(_ item: FoodItem) -> Bool {
            ([item.name, "\(item.name) \(item.detail)"] + item.aliases).contains {
                words.isSubset(of: Set(SearchText.words($0)))
            }
        }
        let own = found.filter { [.custom, .recipe, .logged].contains($0.source) && has($0) }
        let known: [String] = switch FoodMatcher.match(name) {
        case .matched(let id): [id]
        case .check(let ids): ids.filter { FoodMatcher.isProposal($0, for: name) }
        case .none: []
        }
        let library = known.compactMap { FoodLibrary.food(id: $0)?.item(in: language) }
        let others = found.filter { [.builtIn, .product].contains($0.source) && has($0) && !known.contains($0.id) }
        return Array((own.prefix(2) + library + (library.isEmpty ? others : [])).prefix(4))
    }
}
