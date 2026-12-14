import Foundation

/// Finds the built-in food behind a name that a recognizer wrote. It prefers asking over guessing:
/// other names in the library are made for searching, where "saumon" may well offer smoked salmon.
public enum FoodMatcher {
    public enum Match: Hashable, Sendable {
        /// One food is meant without doubt.
        case matched(String)
        /// Foods that may be meant, the most likely first. The user has to choose.
        case check([String])
        case none
    }

    public static func match(_ name: String) -> Match {
        let written = SearchText.tokens(name).map(\.written).joined(separator: " ")
        guard !written.isEmpty else { return .none }
        let key = key(name)
        if let reviewed = reviewedAsWritten[written] ?? reviewed[key] {
            let ids = reviewed.map { FoodLibrary.idPrefix + $0 }
            return ids.count == 1 ? .matched(ids[0]) : .check(ids)
        }
        if let ids = mainNames[key], ids.count == 1, !isRaw(ids[0]) { return .matched(ids[0]) }
        let exact = (mainNames[key] ?? []) + (otherNames[key] ?? [])
        let found = exact + index.search(name, limit: 8).map(\.id)
        var seen = Set<String>()
        let candidates = found.filter { seen.insert($0).inserted }
        // A photo of a meal rarely shows raw meat or dry rice.
        let sorted = candidates.filter { !isRaw($0) } + candidates.filter(isRaw)
        return sorted.isEmpty ? .none : .check(Array(sorted.prefix(5)))
    }

    /// Whether a candidate may be shown as the proposal. A food whose names all say more than was
    /// recognized, like soy sauce for an unknown sauce, is only one of several to choose from.
    static func isProposal(_ id: String, for name: String) -> Bool {
        let written = SearchText.tokens(name).map(\.written).joined(separator: " ")
        let key = key(name)
        if (reviewedAsWritten[written] ?? reviewed[key])?.contains(where: { FoodLibrary.idPrefix + $0 == id }) == true { return true }
        guard let food = FoodLibrary.food(id: id) else { return false }
        let words = Set(key.split(separator: " "))
        let english = food.item(in: .english)
        return ([english.name, food.item(in: .french).name] + english.aliases).contains { name in
            // "Zucchini, cooked": what follows the comma only describes the food.
            let own = Set(Self.key(String(name.prefix { $0 != "," })).split(separator: " "))
            return !own.isEmpty && own.isSubset(of: words)
        }
    }

    /// Values for the raw or dry food, which are far from those of the cooked one.
    static func isRaw(_ id: String) -> Bool {
        guard let food = FoodLibrary.food(id: id) else { return false }
        return !SearchText.tokens(food.item(in: .english).name).allSatisfy { !["raw", "dry"].contains($0.plain) }
    }

    // MARK: Names

    /// Comparable form without accents, small words and plural endings.
    private static func key(_ name: String) -> String {
        SearchText.tokens(name)
            .filter { !SearchText.fillers.contains($0.folded) }
            .map { $0.plain.count > 3 && ($0.plain.hasSuffix("s") || $0.plain.hasSuffix("x")) ? String($0.plain.dropLast()) : $0.plain }
            .joined(separator: " ")
    }

    private static let index = FoodSearchIndex(FoodLibrary.items(in: .english))

    /// The displayed names in both languages.
    private static let mainNames = names { [$0.item(in: .english).name, $0.item(in: .french).name] }
    private static let otherNames = names { $0.item(in: .english).aliases }

    private static func names(_ of: (BuiltInFood) -> [String]) -> [String: [String]] {
        var result: [String: [String]] = [:]
        for food in FoodLibrary.foods {
            for key in Set(of(food).map(key)) { result[key, default: []].append(food.id) }
        }
        return result
    }

    private static let reviewedAsWritten = Dictionary(
        reviewedNames.flatMap { names, ids in names.map { (SearchText.tokens($0).map(\.written).joined(separator: " "), ids) } },
        uniquingKeysWith: { first, _ in first })

    private static let reviewed = Dictionary(
        // "pâtes", "pâte" and "pâté" differ only in what `key` removes.
        reviewedNames.flatMap { names, ids in names.map { (key($0), ids) } }.filter { $0.0 != "pate" },
        uniquingKeysWith: { first, _ in first })

    /// Everyday words for what is on a plate, in English and French. One food: it is meant, in its
    /// cooked form where that matters. Several foods: the word is too general to decide.
    static let reviewedNames: [(names: [String], ids: [String])] = [
        (["rice", "white rice", "cooked rice", "riz", "riz blanc", "riz cuit"], ["rice-cooked"]),
        (["brown rice", "riz complet"], ["rice-brown-cooked"]),
        (["basmati rice", "riz basmati"], ["rice-basmati-cooked"]),
        (["pasta", "spaghetti", "macaroni", "penne", "pâtes", "spaghettis"], ["pasta-cooked"]),
        (["noodles", "nouilles"], ["noodles-cooked", "pasta-cooked"]),
        (["bulgur", "boulgour"], ["bulgur-cooked"]),
        (["semoule"], ["couscous-cooked"]),
        (["couscous"], ["couscous-cooked", "couscous-meat"]),
        (["quinoa"], ["quinoa-cooked"]),
        (["lentils", "lentilles"], ["lentils-cooked"]),
        (["chickpeas", "pois chiches"], ["chickpeas-cooked"]),
        (["kidney beans", "red beans", "haricots rouges"], ["kidney-beans-cooked"]),
        (["black beans", "haricots noirs"], ["black-beans-cooked"]),
        (["white beans", "haricots blancs"], ["flageolets-cooked", "kuru-fasulye"]),
        (["green beans", "haricots verts"], ["green-beans-cooked"]),
        (["bread", "slice of bread", "pain", "tranche de pain"], ["bread-crusty", "bread-white", "baguette", "bread-whole-wheat"]),
        (["pita"], ["pita"]),
        (["chicken", "grilled chicken", "poulet", "poulet grillé"], ["chicken-breast-cooked", "roast-chicken"]),
        (["chicken breast", "blanc de poulet", "filet de poulet", "poitrine de poulet"], ["chicken-breast-cooked"]),
        (["turkey", "dinde"], ["turkey-cooked"]),
        (["meat", "beef", "viande", "bœuf"], ["steak-grilled", "roast-beef", "beef-mince-cooked"]),
        (["steak"], ["steak-grilled"]),
        (["minced meat", "ground meat", "ground beef", "minced beef", "viande hachée", "bœuf haché"], ["beef-mince-cooked", "kofte-izgara"]),
        (["steak haché", "beef patty"], ["beef-mince-cooked"]),
        (["pork", "porc"], ["pork-loin", "pork-chop"]),
        (["sausage", "saucisse"], ["sausage-pork", "merguez"]),
        (["ham", "jambon"], ["ham-cooked", "ham-cured"]),
        (["bacon", "lardons"], ["bacon"]),
        (["salmon", "grilled salmon", "salmon fillet", "saumon", "saumon grillé", "filet de saumon", "pavé de saumon"], ["salmon-cooked"]),
        (["cod", "cabillaud"], ["cod-cooked"]),
        (["trout", "truite"], ["trout-cooked"]),
        (["fish", "white fish", "poisson", "poisson blanc"], ["cod-cooked", "trout-cooked", "salmon-cooked"]),
        (["shrimp", "prawns", "crevettes"], ["shrimp-cooked"]),
        (["tuna", "thon"], ["tuna", "tuna-oil"]),
        (["egg", "œuf"], ["egg-boiled", "egg-fried"]),
        (["fried egg", "œuf au plat"], ["egg-fried"]),
        (["boiled egg", "œuf dur"], ["egg-boiled"]),
        (["potato", "pomme de terre", "patate"], ["potato-boiled", "fries", "mashed-potatoes"]),
        (["boiled potatoes", "pommes de terre bouillies"], ["potato-boiled"]),
        (["fries", "french fries", "frites", "pommes frites"], ["fries"]),
        (["mashed potatoes", "purée", "purée de pommes de terre"], ["mashed-potatoes"]),
        (["carrot", "carotte"], ["carrot", "carrot-cooked"]),
        (["spinach", "épinards"], ["spinach-cooked", "spinach"]),
        (["lettuce", "green salad", "laitue", "salade verte", "feuilles de salade"], ["lettuce"]),
        (["salad", "salade"], ["lettuce", "greek-salad", "nicoise-salad", "caesar-salad"]),
        (["cherry tomatoes", "tomates cerises"], ["tomato"]),
        (["red onion", "oignon rouge"], ["onion"]),
        (["pepper", "bell pepper", "poivron"], ["red-pepper", "green-pepper"]),
        (["corn", "sweetcorn", "maïs"], ["sweetcorn"]),
        (["olives"], ["black-olives", "green-olives"]),
        (["herbs", "fresh herbs", "herbes", "herbes fraîches"], ["parsley", "dill"]),
        (["cheese", "grated cheese", "fromage", "fromage râpé"], ["emmental", "mozzarella", "cheddar", "feta"]),
        (["mozzarella"], ["mozzarella-fresh", "mozzarella"]),
        (["yogurt", "yoghurt", "yaourt"], ["yogurt"]),
        (["yogurt sauce", "sauce au yaourt"], ["cacik", "yogurt"]),
        (["milk", "lait"], ["milk-2", "milk"]),
    ]
}
