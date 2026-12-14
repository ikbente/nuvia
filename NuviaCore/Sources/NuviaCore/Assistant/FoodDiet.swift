import Foundation

/// What a food contains, as far as a diet cares.
public struct FoodContent: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let meat = Self(rawValue: 1)
    public static let pork = Self(rawValue: 2)
    public static let fish = Self(rawValue: 4)
    public static let egg = Self(rawValue: 8)
    public static let dairy = Self(rawValue: 16)
    public static let honey = Self(rawValue: 32)
    public static let alcohol = Self(rawValue: 64)

    /// Contents of a built-in food. Dishes with a recipe are derived from their ingredients. Where
    /// recipes differ, as with the meat in lasagne, everything usual is included.
    public static func of(_ id: String) -> FoodContent {
        let parts = FoodLibrary.food(id: id)?.composition?.parts ?? []
        return parts.reduce(into: table[id] ?? []) { $0.formUnion(of($1.foodID)) }
    }

    private static let table: [String: FoodContent] = {
        var result: [String: FoodContent] = [:]
        for (content, ids) in lists {
            for id in ids.split(separator: " ") { result[FoodLibrary.idPrefix + id] = content }
        }
        return result
    }()

    /// Checked food by food. Everything that is not listed is of plant origin.
    static let lists: [(FoodContent, String)] = [
        // The gravy of a poutine is not part of its recipe here.
        (.meat, "poutine beef-mince beef-mince-lean beef-cubes lamb-mince lamb-leg chicken-breast chicken-thigh beef-mince-cooked chicken-breast-cooked steak-grilled roast-beef turkey-cooked duck-breast ham-turkey merguez foie-gras roast-chicken chicken-curry couscous-meat chili-con-carne samosa"),
        // Marshmallows are made with gelatine.
        ([.meat, .pork], "pork-chop pork-loin ham-cooked ham-cured bacon sausage-pork salami dry-sausage rillettes marshmallows chop-suey pulled-pork hot-dog dumplings"),
        (.fish, "salmon-cooked salmon sea-bass tuna cod-cooked trout-cooked shrimp-cooked salmon-smoked tuna-oil sardines-oil mackerel-smoked prawn-crackers soup-miso"),
        ([.fish, .egg], "surimi fish-breaded sushi sandwich-tuna"),
        ([.fish, .egg, .dairy], "caesar-dressing"),
        ([.fish, .dairy], "sandwich-salmon"),
        ([.fish, .alcohol], "mussels-wine"),
        (.egg, "egg egg-boiled egg-fried egg-white mayonnaise noodles-cooked coleslaw potato-salad"),
        (.dairy, "milk milk-2 yogurt strained-yogurt white-cheese kasar mozzarella cream-cheese cream milk-skimmed yogurt-fruit fromage-blanc fromage-blanc-0 petit-suisse cottage-cheese ricotta creme-fraiche kefir feta camembert brie emmental reblochon gruyere parmesan goat-cheese roquefort cheddar raclette mozzarella-fresh butter milk-chocolate white-chocolate hazelnut-spread caramels pesto curry-sauce coffee-milk hot-chocolate milkshake protein-powder cereal-bar mac-and-cheese quesadilla pizza-margherita mashed-potatoes potato-gratin soup-pumpkin soup-mushroom shortbread"),
        (.honey, "honey"),
        ([.honey, .dairy], "granola-bar cereal-bar-fruit"),
        (.alcohol, "beer beer-light wine-red wine-white cider whisky vodka pastis"),
        ([.dairy, .egg], "gnocchi omelette-herbs omelette-cheese scrambled-eggs cheese-souffle onion-rings chocolate-mousse creme-brulee creme-caramel apple-pie pumpkin-pie pecan-pie chocolate-fondant brownie cookie donut donut-jam muffin-blueberry cheesecake ice-cream eclair profiteroles rice-pudding floating-island croissant pain-au-chocolat brioche waffle pancakes"),
        ([.dairy, .egg, .alcohol], "tiramisu fruit-cake"),
        ([.dairy, .alcohol], "risotto fondue"),
        ([.meat, .dairy], "shepherds-pie duck-parmentier fajitas burrito pizza-chicken"),
        ([.meat, .egg], "chicken-nuggets hamburger sandwich-chicken soup-chicken"),
        ([.meat, .dairy, .egg], "moussaka fried-chicken cheeseburger kebab-pita"),
        ([.meat, .dairy, .egg, .alcohol], "blanquette"),
        ([.meat, .alcohol], "beef-carrots"),
        ([.meat, .dairy, .alcohol], "soup-onion"),
        ([.meat, .pork, .alcohol], "beef-burgundy coq-au-vin choucroute basque-chicken"),
        ([.meat, .pork, .egg], "stuffed-tomatoes"),
        ([.meat, .pork, .dairy], "pasta-bolognese pizza-ham pizza-pepperoni sandwich-ham-butter sandwich-ham-cheese panini"),
        ([.meat, .pork, .dairy, .alcohol], "tartiflette"),
        ([.meat, .pork, .dairy, .egg], "lasagna pasta-carbonara ravioli cordon-bleu croque-madame quiche-lorraine crepe-ham-cheese savoury-cake"),
        ([.meat, .pork, .fish], "spring-roll"),
        ([.meat, .pork, .fish, .egg], "nem fried-rice"),
        ([], "falafel sorbet hash-browns fries tabbouleh hummus soup-tomato soup-vegetable gazpacho"),
    ]
}

/// What someone eats and does not eat, as told to the assistant.
public struct FoodPreferences: Codable, Hashable, Sendable {
    public enum Diet: String, Codable, CaseIterable, Identifiable, Sendable {
        case everything, pescatarian, vegetarian, vegan

        public var id: String { rawValue }

        var excluded: FoodContent {
            switch self {
            case .everything: []
            case .pescatarian: [.meat, .pork]
            case .vegetarian: [.meat, .pork, .fish]
            case .vegan: [.meat, .pork, .fish, .egg, .dairy, .honey]
            }
        }
    }

    public var diet: Diet
    public var avoidsPork: Bool
    public var avoidsAlcohol: Bool
    /// Foods to avoid as typed, separated by commas or lines.
    public var avoided: String

    public init(diet: Diet = .everything, avoidsPork: Bool = false, avoidsAlcohol: Bool = false, avoided: String = "") {
        self.diet = diet
        self.avoidsPork = avoidsPork
        self.avoidsAlcohol = avoidsAlcohol
        self.avoided = avoided
    }

    public var excluded: FoodContent {
        var result = diet.excluded
        if avoidsPork { result.insert(.pork) }
        if avoidsAlcohol { result.insert(.alcohol) }
        for food in avoidedFoods { result.formUnion(Self.groups[Self.words(food)] ?? []) }
        return result
    }

    /// Words for a whole group, which no food has in its name.
    private static let groups: [Set<String>: FoodContent] = {
        var result: [Set<String>: FoodContent] = [:]
        for (content, names) in [
            (FoodContent.meat, ["meat", "viande"]), (.pork, ["pork", "porc", "cochon"]),
            (.fish, ["fish", "seafood", "poisson", "fruits de mer"]), (.egg, ["egg", "œuf"]),
            (.dairy, ["dairy", "milk", "lactose", "lait", "laitages", "produits laitiers"]),
            (.alcohol, ["alcohol", "alcool"]),
        ] {
            for name in names { result[words(name)] = content }
        }
        return result
    }()

    public var avoidedFoods: [String] {
        avoided.split { ",;\n".contains($0) }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    /// Whether a built-in food fits. Its ingredients count too, so avoiding eggplant rules out karnıyarık.
    public func allows(builtIn id: String) -> Bool {
        guard FoodContent.of(id).isDisjoint(with: excluded) else { return false }
        let parts = FoodLibrary.food(id: id)?.composition?.parts.map(\.foodID) ?? []
        return ([id] + parts).allSatisfy { part in
            guard let food = FoodLibrary.food(id: part) else { return true }
            return allows(names: [food.item(in: .english).name, food.item(in: .french).name])
        }
    }

    /// Whether none of these names contains a food to avoid.
    public func allows(names: [String]) -> Bool {
        let avoided = avoidedFoods.map(Self.words).filter { !$0.isEmpty }
        guard !avoided.isEmpty else { return true }
        return names.allSatisfy { name in
            let words = Self.words(name)
            return !avoided.contains { $0.isSubset(of: words) }
        }
    }

    private static func words(_ text: String) -> Set<String> {
        Set(SearchText.tokens(text).filter { !SearchText.fillers.contains($0.folded) }.map(\.folded))
    }
}
