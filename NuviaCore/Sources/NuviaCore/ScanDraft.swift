import Foundation

/// What a photo suggests about an amount. Never grams: a photo cannot show a weight.
public struct PortionHint: Hashable, Sendable {
    public enum Size: String, Sendable { case small, usual, large }

    /// Pieces that can be counted in the photo.
    public var count: Int?
    public var size: Size?

    public init(count: Int? = nil, size: Size? = nil) {
        self.count = count
        self.size = size
    }

    /// Servings that are one countable thing.
    private static let pieces: Set<String> = [
        "piece", "slice", "skewer", "sandwich", "wrap", "patty", "ball", "omelette", "fillet",
    ]

    /// The hint in servings that Nuvia knows for the food, or nil when it says nothing new. Half a
    /// serving for small and one and a half for large are assumptions, not measurements.
    public func portion(of food: FoodItem) -> Portion? {
        let category = FoodLibrary.food(id: food.id)?.category
        // "Medium" is one whole fruit or egg, but a cherry tomato is not a medium tomato.
        let isWhole = category == .fruit || category == .protein
        if let count, (1...20).contains(count),
            let piece = food.servings.first(where: { Self.pieces.contains($0.label) || isWhole && $0.label == "medium" })
        {
            return Portion(quantity: Double(count), unit: piece)
        }
        guard let size, let serving = food.servings.first else { return nil }
        let quantity = switch size {
        case .small: 0.5
        case .usual: 1.0
        case .large: 1.5
        }
        return Portion(quantity: quantity, unit: serving)
    }
}

/// A scanned meal under review. Nothing in it is stored until `entries` are logged.
public struct ScanDraft: Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        case ready
        /// The food is only a proposal and has to be confirmed or changed.
        case check
        case noFood
        case noAmount
    }

    public enum AmountSource: Hashable, Sendable { case usualServing, photo, user, recipe }

    public struct Item: Identifiable, Hashable, Sendable {
        public let id: UUID
        /// The name the recognizer gave it.
        public let seenName: String
        public fileprivate(set) var food: EntryDraft?
        public fileprivate(set) var isConfirmed: Bool
        /// Foods that may be meant.
        public fileprivate(set) var candidates: [FoodItem]
        public fileprivate(set) var amountSource = AmountSource.usualServing
        fileprivate var hint: PortionHint?

        public var name: String { food?.name ?? seenName }

        public var status: Status {
            guard let food else { return .noFood }
            if !isConfirmed { return .check }
            return food.isValid ? .ready : .noAmount
        }

        fileprivate init(
            id: UUID = UUID(), seenName: String, item: FoodItem?, isConfirmed: Bool, candidates: [FoodItem] = []
        ) {
            self.id = id
            self.seenName = seenName
            self.isConfirmed = isConfirmed
            self.candidates = candidates
            if let item { setFood(item) }
        }

        /// Starts with one usual serving, or with what the photo suggests.
        fileprivate mutating func setFood(_ item: FoodItem) {
            var draft = EntryDraft(item: item, meal: .snacks, day: DayKey(rawValue: 0), time: .distantPast)
            let estimated = hint?.portion(of: item)
            if let estimated { draft.portion = estimated }
            food = draft
            amountSource = estimated == nil ? .usualServing : .photo
        }
    }

    public struct Dish: Hashable, Sendable {
        public fileprivate(set) var item: Item
        public fileprivate(set) var doubt: MealScan.Doubt?
        /// Seen in the photo. Information only: the dish already includes them.
        public fileprivate(set) var visible: [Item]
        /// The ingredients that count instead of the dish, or nil when the dish counts as a whole.
        public fileprivate(set) var parts: [Item]?

        /// The typical recipe behind the dish, scaled to the portion. Not what was seen.
        public var typicalRecipe: [EntryDraft] {
            guard let food = item.food, let composition = food.foodKey.flatMap(FoodLibrary.food)?.composition,
                composition.cookedWeight > 0
            else { return [] }
            let share = food.portion.baseAmount / composition.cookedWeight
            // Grilled dishes are stored without the fat that drips off, so their ingredients are too.
            let fat = composition.parts.reduce(0) { $0 + (FoodLibrary.food(id: $1.foodID)?.item(in: language).facts.fat ?? 0) * $1.grams }
            let keptFat = fat > 0 ? food.facts.fat * composition.cookedWeight / fat : 1
            let lostFat = keptFat < 0.97 ? 1 - keptFat : 0
            return composition.parts.compactMap { part in
                // Names follow the language of the dish.
                guard let record = FoodLibrary.food(id: part.foodID) else { return nil }
                var draft = EntryDraft(
                    item: record.item(in: language), meal: .snacks, day: DayKey(rawValue: 0), time: .distantPast)
                draft.facts.calories -= draft.facts.fat * lostFat * 9
                draft.facts.fat *= 1 - lostFat
                let grams = part.grams * share
                draft.portion = Portion(
                    quantity: grams < 10 ? (grams * 10).rounded() / 10 : grams.rounded(), unit: draft.basis.standardUnits[0])
                return draft
            }
        }

        fileprivate let language: LibraryLanguage
    }

    public private(set) var dish: Dish?
    public private(set) var foods: [Item]
    private let language: LibraryLanguage

    /// `own`: the user's foods. One with the recognized name is offered first.
    public init(scan: MealScan, language: LibraryLanguage, own: [FoodItem] = []) {
        self.language = language

        func builtIn(_ id: String) -> FoodItem? { FoodLibrary.food(id: id)?.item(in: language) }

        func item(_ seen: ScannedFood) -> Item {
            let name = SearchText.words(seen.name)
            let same = own.filter { SearchText.words($0.name) == name }
            switch FoodMatcher.match(seen.name) {
            case .matched(let id):
                let candidates = same + [builtIn(id)].compactMap { $0 }
                return Item(
                    seenName: seen.name, item: candidates.first, isConfirmed: seen.isCertain && same.isEmpty,
                    candidates: candidates)
            case .check(let ids):
                let candidates = same + ids.compactMap(builtIn)
                let proposal = candidates.first.flatMap { first in
                    !same.isEmpty || FoodMatcher.isProposal(first.id, for: seen.name) ? first : nil
                }
                return Item(seenName: seen.name, item: proposal, isConfirmed: false, candidates: candidates)
            case .none:
                return Item(seenName: seen.name, item: same.first, isConfirmed: false, candidates: same)
            }
        }

        foods = scan.foods.map(item)
        dish = scan.dish.map { dish in
            var result: Item
            if let food = dish.foodID.flatMap(builtIn) {
                result = Item(seenName: dish.name, item: food, isConfirmed: dish.doubt == nil)
            } else {
                result = item(ScannedFood(dish.name))
                // Only one recognizer named it.
                result.isConfirmed = false
            }
            // Apple's own name can be a food that SigLIP 2 did not suggest.
            var named: [String] = []
            if case .otherDish(let other) = dish.doubt {
                switch FoodMatcher.match(other) {
                case .matched(let id): named = [id]
                case .check(let ids): named = Array(ids.prefix(2))
                case .none: break
                }
            }
            var seen = Set<String>()
            result.candidates = ([result.food?.foodKey].compactMap { $0 } + named + scan.suggestions.map(\.foodID))
                .compactMap(builtIn).filter { seen.insert($0.id).inserted }
            return Dish(
                item: result, doubt: dish.doubt, visible: dish.ingredients.map(item), parts: nil, language: language)
        }
    }

    // MARK: Result

    /// Everything that counts: the dish or its ingredients, never both, and the separate foods.
    public var counted: [Item] { (dish.map { $0.parts ?? [$0.item] } ?? []) + foods }
    public var countsIngredients: Bool { dish?.parts != nil }
    public var isEmpty: Bool { counted.isEmpty }
    /// Items the user still has to decide about.
    public var openCount: Int { counted.count { $0.status != .ready } }
    public var isReady: Bool { !isEmpty && openCount == 0 && dish?.parts?.isEmpty != true }
    /// Includes proposals that are not confirmed yet, but nothing without a food.
    public var total: NutritionFacts { counted.compactMap { $0.food?.total }.total() }

    /// The confirmed meal as diary entries. A dish is always one entry. Counted by ingredients, it
    /// keeps their sum as the values of one serving.
    public func entries(meal: Meal, day: DayKey, time: Date, unnamedDish: String) -> [EntryDraft] {
        guard isReady else { return [] }
        var drafts: [EntryDraft] = []
        if let dish {
            if let parts = dish.parts {
                let name = dish.item.name.trimmingCharacters(in: .whitespacesAndNewlines)
                drafts.append(
                    EntryDraft(
                        name: name.isEmpty ? unnamedDish : name, facts: parts.compactMap { $0.food?.total }.total(),
                        meal: meal, day: day))
            } else if let food = dish.item.food {
                drafts.append(food)
            }
        }
        drafts += foods.compactMap(\.food)
        return drafts.map { draft in
            var draft = draft
            draft.meal = meal
            draft.day = day
            draft.time = time
            return draft
        }
    }

    /// The item with this id, as long as it is part of the meal.
    public subscript(id: Item.ID) -> Item? {
        ((dish.map { [$0.item] + ($0.parts ?? []) } ?? []) + foods).first { $0.id == id }
    }

    // MARK: Portions

    /// What to ask about amounts: the dish and the separate foods.
    public var portionQuestions: [(id: Item.ID, name: String)] {
        ((dish.map { [$0.item] } ?? []) + foods).map { ($0.id, $0.name) }
    }

    /// Uses what the photo suggests, except where the user already set an amount.
    public mutating func apply(_ hints: [Item.ID: PortionHint], items: (String) -> FoodItem?) {
        for (id, hint) in hints {
            change(id) { item in
                item.hint = hint
                guard item.amountSource == .usualServing, let food = item.food?.foodKey.flatMap(items),
                    let portion = hint.portion(of: food)
                else { return }
                item.food?.portion = portion
                item.amountSource = .photo
            }
        }
    }

    // MARK: Corrections

    public mutating func confirm(_ id: Item.ID) {
        change(id) { $0.isConfirmed = $0.food != nil }
        if dish?.item.id == id { dish?.doubt = nil }
    }

    /// Another food, with its own usual serving.
    public mutating func choose(_ food: FoodItem, for id: Item.ID) {
        change(id) { item in
            item.setFood(food)
            item.isConfirmed = true
        }
        if dish?.item.id == id {
            dish?.doubt = nil
            dish?.parts = nil
        }
    }

    /// An amount or values set by the user.
    public mutating func setFood(_ food: EntryDraft, for id: Item.ID) {
        change(id) { item in
            if item.food?.portion != food.portion { item.amountSource = .user }
            item.food = food
        }
    }

    public mutating func remove(_ id: Item.ID) {
        if dish?.item.id == id, dish?.parts == nil {
            dish = nil
            return
        }
        dish?.parts?.removeAll { $0.id == id }
        dish?.visible.removeAll { $0.id == id }
        foods.removeAll { $0.id == id }
    }

    /// A food the photo did not show or the recognizers missed. Added to the dish when its
    /// ingredients count, if asked to.
    public mutating func add(_ food: EntryDraft, toDish: Bool = false) {
        var item = Item(seenName: food.name, item: nil, isConfirmed: true)
        item.food = food
        item.amountSource = .user
        if toDish, dish?.parts != nil { dish?.parts?.append(item) } else { foods.append(item) }
    }

    /// Counts the ingredients instead of the dish, or the dish again. Starts from the typical
    /// recipe. Without one, the amount of every visible ingredient has to be entered.
    public mutating func countIngredients(_ countsIngredients: Bool) {
        guard let current = dish, countsIngredients != self.countsIngredients else { return }
        guard countsIngredients else {
            dish?.parts = nil
            return
        }
        let recipe = current.typicalRecipe
        dish?.parts = recipe.isEmpty
            ? current.visible.map { visible in
                var item = visible
                if let basis = item.food?.basis { item.food?.portion = Portion(quantity: 0, unit: basis.standardUnits[0]) }
                return item
            }
            : recipe.map { food in
                var item = Item(seenName: food.name, item: nil, isConfirmed: true)
                item.food = food
                item.amountSource = .recipe
                return item
            }
    }

    /// Not one dish after all: what was seen in it becomes separate foods.
    public mutating func splitDish() {
        guard let dish else { return }
        foods = (dish.visible.isEmpty ? [dish.item] : dish.visible) + foods
        self.dish = nil
    }

    /// One dish after all: the separate foods are only its visible ingredients.
    public mutating func groupAsDish(_ food: FoodItem) {
        guard dish == nil else { return }
        dish = Dish(
            item: Item(seenName: food.name, item: food, isConfirmed: true), doubt: nil, visible: foods, parts: nil,
            language: language)
        foods = []
    }

    private mutating func change(_ id: Item.ID, _ change: (inout Item) -> Void) {
        if dish?.item.id == id { change(&dish!.item) }
        for index in dish?.parts?.indices ?? 0..<0 where dish!.parts![index].id == id { change(&dish!.parts![index]) }
        for index in foods.indices where foods[index].id == id { change(&foods[index]) }
    }
}

extension NutritionFacts {
    /// For the total of a scanned meal: calories to the nearest 10 and whole grams, because more
    /// digits would promise a precision that a photo cannot give.
    public var roundedAsEstimate: Self {
        Self(
            calories: (calories / 10).rounded() * 10, protein: protein.rounded(), carbs: carbs.rounded(),
            fat: fat.rounded(), fiber: fiber?.rounded())
    }
}
