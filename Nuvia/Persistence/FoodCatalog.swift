import Foundation
import NuviaCore
import SwiftData
import SwiftUI

/// Every food that can be picked: the user's foods and past one-off entries, the built-in
/// library, and bundled products. Kept in memory and shared, so search never touches the database.
@MainActor
@Observable
final class FoodCatalog {
    private(set) var userItems: [FoodItem] = []
    private var userByID: [String: FoodItem] = [:]
    /// Products the user already has as their own food, with any corrections.
    private var ownProducts: Set<String> = []
    /// Keys of foods with a photo of the user's own, with a number that changes with the photo.
    var ownPhotos: [String: Int] = [:]
    /// Package pictures of the user's foods.
    private(set) var productPictures: [String: URL] = [:]
    private var userIndex = FoodSearchIndex([])
    /// Thousands of foods, so it is built once, in the background. Nil until then.
    private var libraryIndex: FoodSearchIndex?

    private static var libraryIndexes: [LibraryLanguage: Task<FoodSearchIndex, Never>] = [:]

    /// Called once the catalog is on screen. Searching works before it finishes, with the user's
    /// own foods only, and updates by itself afterwards.
    func loadLibrary() async {
        let language = L10n.language
        let task = Self.libraryIndexes[language] ?? Task.detached(priority: .userInitiated) {
            FoodSearchIndex(FoodLibrary.items(in: language) + ProductLibrary.items(in: language))
        }
        Self.libraryIndexes[language] = task
        libraryIndex = await task.value
    }

    func updateProducts(_ foods: [Food]) {
        let products = foods.filter { $0.barcode != nil }
        ownProducts = Set(products.map { Product.idPrefix + $0.barcode! })
        productPictures = Dictionary(
            products.compactMap { food in
                // Foods saved before pictures existed may still be in the bundled selection.
                let url = food.imageURL.flatMap(URL.init(string:))
                    ?? ProductLibrary.product(barcode: food.barcode!, in: .english)?.imageURL
                return url.map { (food.key, $0) }
            }, uniquingKeysWith: { first, _ in first })
    }

    func update(_ items: [FoodItem]) {
        guard items != userItems else { return }
        userItems = items
        userByID = Dictionary(items.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        userIndex = FoodSearchIndex(items)
    }

    func item(_ id: String) -> FoodItem? {
        userByID[id] ?? FoodLibrary.food(id: id)?.item ?? ProductLibrary.product(id: id, in: L10n.language)?.item
    }

    func search(_ query: String, usage: [String: FoodUsage]) -> [FoodItem] {
        FoodSearchIndex.search(query, in: [userIndex] + (libraryIndex.map { [$0] } ?? [])) { id in
            guard let used = usage[id] else { return 0 }
            return (used.isFavorite ? 12 : 0) + Double(min(used.useCount, 8))
        }
        .filter { !ownProducts.contains($0.id) }
    }

    /// `query` with misspelled words replaced by known ones, if there are any.
    func corrected(_ query: String) -> String? { libraryIndex?.corrected(query) }
}

extension BuiltInFood {
    /// The food in the language of the app.
    var item: FoodItem { item(in: L10n.language) }
}

extension Product {
    var item: FoodItem { item(popularity: 0) }
}

/// Keeps the catalog in step with the database. Attached once, at the root.
struct CatalogSync: ViewModifier {
    let catalog: FoodCatalog
    @Query(sort: \Food.name) private var foods: [Food]
    @Query(sort: \Recipe.name) private var recipes: [Recipe]
    @Query private var oneOffEntries: [DiaryEntry]
    @Query private var photos: [FoodPhoto]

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

    private var photoVersions: [String: Int] {
        Dictionary(
            photos.map { ($0.foodKey, Int($0.changedAt.timeIntervalSinceReferenceDate * 1_000)) },
            uniquingKeysWith: { first, _ in first })
    }

    func body(content: Content) -> some View {
        content
            .environment(catalog)
            .task { await catalog.loadLibrary() }
            .onChange(of: items, initial: true) { _, items in catalog.update(items) }
            .onChange(of: foods.map { [$0.key, $0.barcode, $0.imageURL] }, initial: true) {
                catalog.updateProducts(foods)
            }
            .onChange(of: photoVersions, initial: true) { _, versions in catalog.ownPhotos = versions }
    }
}

extension Food {
    var item: FoodItem {
        FoodItem(
            id: key, source: .custom, name: name, detail: brand, aliases: brand.isEmpty ? [] : [brand], basis: basis,
            facts: basisFacts, servings: servings)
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
