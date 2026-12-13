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

    @State private var request: AddFoodRequest
    @State private var query = ""
    @State private var searchIsActive = false
    @State private var path: [EntryDraft] = []
    @State private var justAdded: [String: Int] = [:]
    @State private var errorMessage: String?

    init(request: AddFoodRequest) { _request = State(initialValue: request) }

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
            .toolbarTitleMenu {
                Picker("Meal", selection: $request.meal) {
                    ForEach(Meal.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close", systemImage: "xmark") { dismiss() }
                        .tint(.primary)
                }
            }
            .navigationDestination(for: EntryDraft.self) { draft in
                EntryEditorView(draft: draft, mode: .add) { dismiss() }
            }
        }
        .errorAlert($errorMessage)
        .sensoryFeedback(.success, trigger: justAdded)
        .onAppear { searchIsActive = true }
    }

    // MARK: Lists

    @ViewBuilder
    private func suggestions(_ usage: [String: FoodUsage]) -> some View {
        Section {
            Button { path.append(EntryDraft(meal: request.meal, day: request.day)) } label: {
                Label("Enter Manually", systemImage: "square.and.pencil")
            }
        }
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
            Section("Turkish kitchen") {
                ForEach(FoodLibrary.foods.filter { $0.kind == .dish }.prefix(12)) { row($0.item, usage) }
            }
        }
    }

    /// Recently used foods, then recent one-off entries.
    private var recentItems: [FoodItem] {
        let used = usages.filter { $0.lastUsedAt != nil }
            .sorted { $0.lastUsedAt! > $1.lastUsedAt! }
            .lazy.compactMap { catalog.item($0.foodKey) }
            .prefix(15)
        return Array(used) + catalog.userItems.filter { $0.source == .logged }.prefix(5)
    }

    @ViewBuilder
    private func results(_ usage: [String: FoodUsage]) -> some View {
        let found = catalog.search(query, usage: usage)
        Section { ForEach(found) { row($0, usage) } }
        Section {
            Button {
                path.append(
                    EntryDraft(name: query.trimmingCharacters(in: .whitespaces), meal: request.meal, day: request.day))
            } label: {
                Label("Enter “\(query)” Manually", systemImage: "square.and.pencil")
            }
        } header: {
            if found.isEmpty { Text("No matching foods") }
        }
    }

    private func row(_ item: FoodItem, _ usage: [String: FoodUsage]) -> some View {
        HStack(spacing: 4) {
            Button { path.append(draft(item, usage)) } label: { FoodRow(item: item, usage: usage[item.id]) }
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

    private func quickAdd(_ item: FoodItem, _ usage: [String: FoodUsage]) {
        do {
            try context.log(draft(item, usage))
            withAnimation { justAdded[item.id, default: 0] += 1 }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
