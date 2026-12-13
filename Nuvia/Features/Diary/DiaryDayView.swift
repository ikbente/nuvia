import NuviaCore
import SwiftData
import SwiftUI

/// One day of the diary, grouped by meal.
struct DiaryDayView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [DiaryEntry]
    @Query private var entriesBefore: [DiaryEntry]
    @Query private var goalRecords: [GoalRecord]

    @State private var editing: DiaryEntry?
    @State private var deleted: EntryDraft?
    @State private var errorMessage: String?

    private let day: DayKey
    private let add: (Meal) -> Void

    init(day: DayKey, add: @escaping (Meal) -> Void) {
        self.day = day
        self.add = add
        let key = day.rawValue
        _entries = Query(filter: #Predicate<DiaryEntry> { $0.dayKey == key }, sort: \DiaryEntry.date)
        let before = day.adding(days: -1).rawValue
        _entriesBefore = Query(filter: #Predicate<DiaryEntry> { $0.dayKey == before }, sort: \DiaryEntry.date)
    }

    var body: some View {
        let total = entries.map(\.facts).total()
        let goals = goalRecords.goals(on: day)
        List {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    FactsHeadline(total: total, goals: goals)
                    MacroBars(facts: total, goals: goals)
                    FiberBar(
                        fiber: total.fiber, target: goals?.fiber, isIncomplete: entries.map(\.facts).hasUnknownFiber)
                }
                .padding(.vertical, 6)
            }
            ForEach(Meal.allCases) { meal in
                mealSection(meal)
            }
        }
        .scrollContentBackground(.hidden)
        .listSectionSpacing(18)
        .contentMargins(.top, 8, for: .scrollContent)
        .sheet(item: $editing) { entry in
            EditEntrySheet(entry: entry)
        }
        .overlay(alignment: .bottom) {
            if let deleted { undoBar(deleted) }
        }
        .sensoryFeedback(.success, trigger: entries.count) { $1 > $0 }
        .errorAlert($errorMessage)
    }

    private func mealSection(_ meal: Meal) -> some View {
        let logged = entries.filter { $0.meal == meal }
        return Section {
            ForEach(logged) { entry in
                Button { editing = entry } label: { EntryRow(entry: entry) }
                    .buttonStyle(.plain)
                    .swipeActions(edge: .trailing) {
                        Button("Delete", systemImage: "trash", role: .destructive) { delete(entry) }
                    }
                    .contextMenu { menu(for: entry) }
            }
            Button("Add Food", systemImage: "plus") { add(meal) }
                .font(.subheadline.weight(.medium))
            let before = entriesBefore.filter { $0.meal == meal }
            if logged.isEmpty && !before.isEmpty {
                Button {
                    perform { context.copy(before, to: day) }
                } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Copy from the Day Before")
                                .font(.subheadline.weight(.medium))
                            Text(before.map(\.name).formatted(.list(type: .and, width: .narrow).locale(L10n.locale)))
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    } icon: {
                        Image(systemName: "doc.on.doc")
                    }
                }
            }
        } header: {
            HStack {
                Label(meal.title, systemImage: meal.symbol)
                Spacer()
                if !logged.isEmpty {
                    Text("\(logged.map(\.facts).total().calories.wholeNumber) kcal")
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.primary)
            .textCase(nil)
        }
    }

    @ViewBuilder
    private func menu(for entry: DiaryEntry) -> some View {
        Button("Edit", systemImage: "pencil") { editing = entry }
        Button("Duplicate", systemImage: "plus.square.on.square") {
            perform { context.insert(DiaryEntry(draft: EntryDraft(entry: entry))) }
        }
        Menu("Move to", systemImage: "arrow.right") {
            ForEach(Meal.allCases.filter { $0 != entry.meal }) { meal in
                Button(meal.title, systemImage: meal.symbol) { perform { entry.meal = meal } }
            }
        }
        Button("Delete", systemImage: "trash", role: .destructive) { delete(entry) }
    }

    private func undoBar(_ draft: EntryDraft) -> some View {
        HStack(spacing: 16) {
            Text("Deleted \(draft.name)")
                .lineLimit(1)
            Button("Undo") {
                perform { context.insert(DiaryEntry(draft: draft)) }
                deleted = nil
            }
            .fontWeight(.semibold)
        }
        .font(.subheadline)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .glassEffect(.regular.interactive())
        .padding(.horizontal, 80)
        .padding(.bottom, 16)
        .transition(.move(edge: .bottom).combined(with: .opacity))
        .task(id: draft) {
            do {
                try await Task.sleep(for: .seconds(5))
                withAnimation { deleted = nil }
            } catch {}
        }
    }

    private func delete(_ entry: DiaryEntry) {
        let draft = EntryDraft(entry: entry)
        perform {
            context.delete(entry)
            deleted = draft
        }
    }

    private func perform(_ change: () -> Void) {
        withAnimation {
            change()
            do { try context.saveOrRollback() } catch {
                deleted = nil
                errorMessage = error.localizedDescription
            }
        }
    }
}

private struct FactsHeadline: View {
    let total: NutritionFacts
    let goals: DailyGoals?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let progress = GoalProgress(consumed: total.calories, target: goals?.calories ?? 0)
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 4))
            : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 5))
        layout {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text(total.calories.wholeNumber)
                    .font(.system(.title, design: .rounded, weight: .semibold))
                    .contentTransition(.numericText(value: total.calories))
                Group {
                    if let goals { Text("of \(goals.calories.wholeNumber) kcal") } else { Text("kcal") }
                }
                .foregroundStyle(.secondary)
            }
            if !isLarge { Spacer() }
            if goals != nil {
                Text(progress.isOver
                    ? "\(abs(progress.remaining).wholeNumber) over"
                    : "\(abs(progress.remaining).wholeNumber) left")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.tint)
            }
        }
        .monospacedDigit()
        .lineLimit(1)
        .minimumScaleFactor(0.7)
    }
}

private struct EntryRow: View {
    let entry: DiaryEntry

    var body: some View {
        HStack(spacing: 12) {
            FoodThumbnail(key: entry.foodKey)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.name)
                    .lineLimit(2)
                Text(entry.portion.text)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 12)
            Text(entry.facts.calories.wholeNumber)
                .font(.body.weight(.medium))
                .monospacedDigit()
                .accessibilityLabel("\(entry.facts.calories.wholeNumber) kcal")
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}

private struct EditEntrySheet: View {
    let entry: DiaryEntry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            EntryEditorView(draft: EntryDraft(entry: entry), mode: .edit(entry)) { dismiss() }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark") { dismiss() }.tint(.primary)
                    }
                }
        }
    }
}
