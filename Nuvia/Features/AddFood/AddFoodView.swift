import NuviaCore
import SwiftData
import SwiftUI

/// What the add sheet was opened for.
struct AddFoodRequest: Identifiable {
    let id = UUID()
    var meal: Meal
    var day: DayKey

    /// Guesses the meal from the clock when none is given.
    init(day: DayKey, meal: Meal? = nil) {
        self.day = day
        self.meal = meal ?? .suggested(forHour: Calendar.current.component(.hour, from: .now))
    }
}

/// Finds a food and logs it. Tap a row to adjust the portion, or tap its plus to log the
/// shown portion straight away and stay here for the next food.
struct AddFoodView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(FoodCatalog.self) private var catalog
    @Query private var usages: [FoodUsage]
    @Query private var lately: [DiaryEntry]
    @Query(sort: \SavedMeal.name) private var meals: [SavedMeal]

    @State private var request: AddFoodRequest
    @State private var query = ""
    @State private var searchIsActive = false
    @State private var path: [Route] = []
    @State private var online = OnlineSearch.idle
    @State private var scans = false
    @State private var justAdded: [String: Int] = [:]
    @State private var loggingMeal: SavedMeal?
    @State private var errorMessage: String?
    private let startsScanning: Bool

    private enum Route: Hashable {
        case entry(EntryDraft)
        case product(Product)
        case category(BuiltInFood.Category)
    }

    private enum OnlineSearch: Equatable {
        case idle
        case loading(String)
        case results([Product], corrected: String?)
        case failed(String)
    }

    init(request: AddFoodRequest, startsScanning: Bool = false) {
        self.startsScanning = startsScanning
        _request = State(initialValue: request)
        let first = DayKey.today().adding(days: -42).rawValue
        _lately = Query(filter: #Predicate<DiaryEntry> { $0.dayKey >= first })
    }

    var body: some View {
        let usage = usages.byKey
        NavigationStack(path: $path) {
            List {
                if query.isEmpty {
                    suggestions(usage)
                } else {
                    results(usage)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.page)
            .scrollDismissesKeyboard(.immediately)
            .searchable(
                text: $query, isPresented: $searchIsActive,
                placement: .navigationBarDrawer(displayMode: .always), prompt: "Search foods")
            .autocorrectionDisabled()
            .navigationTitle(Text("Add to \(Text(request.meal.title))"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .tint(.primary)
                }
            }
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .entry(let draft):
                    EntryEditorView(draft: draft, mode: .add) { dismiss() }
                case .product(let product):
                    EntryEditorView(
                        draft: EntryDraft(product: product, meal: request.meal, day: request.day), mode: .add,
                        product: product
                    ) { dismiss() }
                case .category(let category): library(category)
                }
            }
            .onSubmit(of: .search) { startOnlineSearch() }
            .onChange(of: query) { online = .idle }
            .task(id: online) { await runOnlineSearch() }
        }
        .sheet(isPresented: $scans) {
            BarcodeScannerView { result in
                scans = false
                switch result {
                case .own(let item): path.append(.entry(draft(item, usages.byKey)))
                case .product(let product): path.append(.product(product))
                }
            }
        }
        .sheet(item: $loggingMeal) { LogMealView(meal: $0, request: request) { dismiss() } }
        .errorAlert($errorMessage)
        .sensoryFeedback(.success, trigger: justAdded)
        .onAppear {
            #if DEBUG
            if let text = DebugLaunch.onlineQuery {
                query = text
                Task { startOnlineSearch() }
                return
            }
            if let text = DebugLaunch.query { query = text }
            #endif
            if startsScanning { scans = true } else { searchIsActive = true }
        }
    }

    // MARK: Lists

    @ViewBuilder
    private func suggestions(_ usage: [String: FoodUsage]) -> some View {
        Section {
            // Repeated here because the active search field hides the title.
            Picker("Meal", selection: $request.meal) {
                ForEach(Meal.allCases) { Text($0.title).tag($0) }
            }
            Button("Scan Barcode", systemImage: "barcode.viewfinder") { scans = true }
            Button("Enter Manually", systemImage: "square.and.pencil") {
                path.append(.entry(EntryDraft(meal: request.meal, day: request.day)))
            }
        }
        mealSection(meals.filter { $0.meal == nil || $0.meal == request.meal })
        let recent = recentItems
        if !recent.isEmpty {
            Section("Recent") { ForEach(recent) { row($0, usage) } }
        }
        let favorites = usages.filter(\.isFavorite).compactMap { catalog.item($0.foodKey) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
        if !favorites.isEmpty {
            Section("Favorites") { ForEach(favorites) { row($0, usage) } }
        }
        if recent.isEmpty && favorites.isEmpty {
            Section("Ideas") {
                ForEach(request.meal.ideas.compactMap { catalog.item(FoodLibrary.idPrefix + $0) }) { row($0, usage) }
            }
        }
        Section("Browse dishes") { categories(BuiltInFood.Category.dishes) }
        Section("Browse basic foods") { categories(BuiltInFood.Category.ingredients) }
    }

    @ViewBuilder
    private func mealSection(_ meals: [SavedMeal]) -> some View {
        if !meals.isEmpty {
            Section("Your meals") {
                ForEach(meals) { meal in
                    Button { loggingMeal = meal } label: {
                        HStack(spacing: 12) {
                            FoodCollage(
                                foodKeys: meal.sortedItems.compactMap(\.foodKey), symbol: "takeoutbag.and.cup.and.straw")
                                .frame(width: 46, height: 46)
                                .clipShape(.rect(cornerRadius: 11, style: .continuous))
                                .accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(meal.name)
                                Text("\(meal.items.count) foods").font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer(minLength: 8)
                            Text("\(meal.facts.calories.wholeNumber) kcal").monospacedDigit()
                        }
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func categories(_ categories: [BuiltInFood.Category]) -> some View {
        ForEach(categories) { category in
            NavigationLink(value: Route.category(category)) {
                LabeledContent {
                    Text(FoodLibrary.foods.count { $0.category == category }, format: .number)
                } label: {
                    Text(category.title)
                }
            }
        }
    }

    private func library(_ category: BuiltInFood.Category) -> some View {
        let usage = usages.byKey
        return List {
            ForEach(
                FoodLibrary.foods.filter { $0.category == category }.map(\.item)
                    .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
            ) { row($0, usage) }
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .navigationTitle(category.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    /// Recently used foods, those eaten at this meal first, then recent one-off entries.
    private var recentItems: [FoodItem] {
        let atThisMeal = Set(lately.lazy.filter { $0.meal == request.meal }.compactMap(\.foodKey))
        let recent = usages.filter { $0.lastUsedAt != nil }.sorted { $0.lastUsedAt! > $1.lastUsedAt! }
        let used = (recent.filter { atThisMeal.contains($0.foodKey) } + recent.filter { !atThisMeal.contains($0.foodKey) })
            .lazy.compactMap { catalog.item($0.foodKey) }
            .prefix(15)
        return Array(used) + catalog.userItems.filter { $0.source == .logged }.prefix(5)
    }

    @ViewBuilder
    private func results(_ usage: [String: FoodUsage]) -> some View {
        let found = catalog.search(query, usage: usage)
        mealSection(meals.filter { $0.name.localizedStandardContains(query.trimmingCharacters(in: .whitespaces)) })
        Section {
            ForEach(found) { row($0, usage) }
            Button("Enter “\(query)” Manually", systemImage: "square.and.pencil") {
                path.append(
                    .entry(
                        EntryDraft(
                            name: query.trimmingCharacters(in: .whitespaces), meal: request.meal, day: request.day)))
            }
        } header: {
            if found.isEmpty { Text("No matching foods") }
        }
        packaged
    }

    /// Online results, only after an explicit request: the service forbids search-as-you-type.
    private var packaged: some View {
        Section {
            switch online {
            case .idle:
                Button("Search Open Food Facts", systemImage: "magnifyingglass") { startOnlineSearch() }
            case .loading:
                HStack(spacing: 12) {
                    ProgressView()
                    Text("Searching Open Food Facts…").foregroundStyle(.secondary)
                }
            case .results(let products, let corrected):
                if let corrected {
                    Text("Results for “\(corrected)”").font(.footnote).foregroundStyle(.secondary)
                }
                if products.isEmpty { Text("No packaged foods found").foregroundStyle(.secondary) }
                ForEach(products) { product in
                    Button { path.append(.product(product)) } label: { ProductRow(product: product) }
                        .buttonStyle(.plain)
                }
            case .failed(let message):
                Text(message).foregroundStyle(.secondary)
                Button("Try Again", systemImage: "arrow.clockwise") { startOnlineSearch() }
            }
        } header: {
            Text("More packaged foods")
        } footer: {
            Text("Product data: Open Food Facts contributors, ODbL.")
        }
    }

    private func startOnlineSearch() {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.count >= 2 { online = .loading(text) }
    }

    private func runOnlineSearch() async {
        guard case .loading(let text) = online else { return }
        do {
            let corrected = catalog.corrected(text)
            let results = try await ProductService.shared.search(corrected ?? text, language: L10n.language)
            if online == .loading(text) { online = .results(results, corrected: corrected) }
        } catch is CancellationError {
        } catch {
            if online == .loading(text) { online = .failed(error.localizedDescription) }
        }
    }

    private func row(_ item: FoodItem, _ usage: [String: FoodUsage]) -> some View {
        HStack(spacing: 4) {
            Button { path.append(route(item, usage)) } label: { FoodRow(item: item, usage: usage[item.id]) }
                .buttonStyle(.plain)
            Button { quickAdd(item, usage) } label: {
                Image(systemName: justAdded[item.id] == nil ? "plus.circle.fill" : "checkmark.circle.fill")
                    .symbolRenderingMode(.hierarchical)
                    .contentTransition(.symbolEffect(.replace))
                    .font(.title2)
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Add \(item.name) now")
        }
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 8))
    }

    // MARK: Actions

    private func draft(_ item: FoodItem, _ usage: [String: FoodUsage]) -> EntryDraft {
        EntryDraft(item: item, usage: usage[item.id], meal: request.meal, day: request.day)
    }

    private func route(_ item: FoodItem, _ usage: [String: FoodUsage]) -> Route {
        if let product = ProductLibrary.product(id: item.id, in: L10n.language) { return .product(product) }
        return .entry(draft(item, usage))
    }

    private func quickAdd(_ item: FoodItem, _ usage: [String: FoodUsage]) {
        do {
            var draft = draft(item, usage)
            if let product = ProductLibrary.product(id: item.id, in: L10n.language) {
                draft.foodKey = try context.keep(product).key
            }
            try context.log(draft)
            // A product is replaced in the list by the user's own copy, which keeps the checkmark.
            withAnimation { justAdded[draft.foodKey ?? item.id, default: 0] += 1 }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

extension Meal {
    /// Common foods offered before there is any history.
    fileprivate var ideas: [String] {
        switch self {
        case .breakfast:
            ["coffee", "croissant", "bread-crusty", "porridge", "yogurt", "egg-boiled", "menemen", "banana", "orange-juice"]
        case .lunch:
            ["sandwich-ham-butter", "caesar-salad", "mercimek-corbasi", "quiche-lorraine", "pasta-bolognese", "lahmacun", "greek-salad"]
        case .dinner:
            ["roast-chicken", "rice-cooked", "salmon-cooked", "pizza-margherita", "kofte-izgara", "ratatouille", "mashed-potatoes"]
        case .snacks:
            ["apple", "banana", "almond", "yogurt", "dark-chocolate", "cookie", "tea"]
        }
    }
}
