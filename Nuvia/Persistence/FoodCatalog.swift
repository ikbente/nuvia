import Foundation
import NuviaCore
import SwiftData
import SwiftUI

/// Every food that can be picked: bundled library, the user's foods, and past one-off entries.
/// Kept in memory and shared, so search never touches the database.
@MainActor
@Observable
final class FoodCatalog {
    private(set) var userItems: [FoodItem] = []
    private var userByID: [String: FoodItem] = [:]
    private var index = FoodCatalog.libraryIndex

    private static let libraryIndex = FoodSearchIndex(FoodLibrary.foods.map(\.item))

    func update(_ items: [FoodItem]) {
        guard items != userItems else { return }
        userItems = items
        userByID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        index = FoodSearchIndex(items + FoodLibrary.foods.map(\.item))
    }

    func item(_ id: String) -> FoodItem? { userByID[id] ?? FoodLibrary.food(id: id)?.item }

    func search(_ query: String, usage: [String: FoodUsage]) -> [FoodItem] {
        index.search(query) { id in
            guard let used = usage[id] else { return 0 }
            return (used.isFavorite ? 12 : 0) + Double(min(used.useCount, 8))
        }
    }
}

/// Keeps the catalog in step with the database. Attached once, at the root.
struct CatalogSync: ViewModifier {
    let catalog: FoodCatalog
    @Query(sort: \Food.name) private var foods: [Food]
    @Query(sort: \Recipe.name) private var recipes: [Recipe]
    @Query private var oneOffEntries: [DiaryEntry]

    init(catalog: FoodCatalog) {
        self.catalog = catalog
        var recent = FetchDescriptor<DiaryEntry>(
            predicate: #Predicate { $0.foodKey == nil }, sortBy: [SortDescriptor(\.date, order: .reverse)])
        recent.fetchLimit = 100
        _oneOffEntries = Query(recent)
    }

    private var items: [FoodItem] {
        let saved = recipes.map(\.item) + foods.map(\.item)
        var seen = Set(saved.map { $0.name.lowercased() })
        let logged = oneOffEntries.filter { seen.insert($0.name.lowercased()).inserted }.map(\.item)
        return saved + logged
    }

    func body(content: Content) -> some View {
        content
            .environment(catalog)
            .onChange(of: items, initial: true) { _, items in catalog.update(items) }
    }
}

extension Food {
    var item: FoodItem {
        FoodItem(
            id: key, source: .custom, name: name, detail: brand, basis: basis, facts: basisFacts,
            servings: servings)
    }
}

extension DiaryEntry {
    /// This entry as something that can be logged again.
    var item: FoodItem {
        FoodItem(
            id: "entry:\(id.uuidString)", source: .logged, name: name, basis: basis, facts: basisFacts,
            servings: servings)
    }
}

extension Sequence where Element == FoodUsage {
    var byKey: [String: FoodUsage] {
        Dictionary(map { ($0.foodKey, $0) }, uniquingKeysWith: { first, _ in first })
    }
}

extension EntryDraft {
    /// A draft with the portion that was logged last time.
    init(item: FoodItem, usage: FoodUsage?, meal: Meal, day: DayKey) {
        self.init(
            item: item, lastQuantity: usage?.lastQuantity, lastUnit: usage?.lastUnitLabel,
            meal: meal, day: day)
    }
}
