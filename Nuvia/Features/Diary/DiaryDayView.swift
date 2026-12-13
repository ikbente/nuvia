import NuviaCore
import SwiftData
import SwiftUI

/// One day: calories and nutrients, the meals, water and habits.
struct DiaryDayView: View {
    @Environment(\.modelContext) private var context
    @Query private var entries: [DiaryEntry]
    @Query private var entriesBefore: [DiaryEntry]
    @Query private var goalRecords: [GoalRecord]
    @Query private var profiles: [Profile]
    @AppStorage(SettingsKey.showsWater) private var showsWater = false
    @AppStorage(SettingsKey.showsHabits) private var showsHabits = true

    @State private var editing: DiaryEntry?
    @State private var deleted: EntryDraft?
    @State private var newMeal: MealDraft?
    @State private var setsUpProfile = false
    @State private var errorMessage: String?

    private let day: DayKey
    private let today: DayKey
    private let add: (Meal) -> Void

    init(day: DayKey, today: DayKey, add: @escaping (Meal) -> Void) {
        self.day = day
        self.today = today
        self.add = add
        let key = day.rawValue
        _entries = Query(filter: #Predicate<DiaryEntry> { $0.dayKey == key }, sort: \DiaryEntry.date)
        let before = day.adding(days: -1).rawValue
        _entriesBefore = Query(filter: #Predicate<DiaryEntry> { $0.dayKey == before }, sort: \DiaryEntry.date)
    }

    /// Entries may exist on later days from before this was prevented. They can be moved or
    /// deleted, but nothing can be added.
    private var isOpen: Bool { day.isLoggable(today: today) }

    var body: some View {
        let total = entries.map(\.facts).total()
        let goals = goalRecords.goals(on: day)
        List {
            if day == today {
                Group {
                    if profiles.isEmpty { profilePrompt(hasGoals: goals != nil) }
                    TargetAdviceCard(today: today)
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }
            Section {
                VStack(spacing: 18) {
                    DaySummary(total: total, goals: goals)
                    MacroBars(facts: total, goals: goals)
                    FiberBar(
                        fiber: total.fiber, target: goals?.fiber, isIncomplete: entries.map(\.facts).hasUnknownFiber)
                }
                .padding(.vertical, 6)
            }
            ForEach(Meal.allCases) { meal in
                mealSection(meal)
            }
            if isOpen {
                if showsWater {
                    Section {
                        WaterRow(day: day)
                            .listRowInsets(EdgeInsets())
                    }
                }
                if showsHabits { HabitsSection(day: day, today: today, protein: total.protein, goals: goals) }
            }
        }
        .scrollContentBackground(.hidden)
        .listSectionSpacing(18)
        .contentMargins(.top, 8, for: .scrollContent)
        .sheet(item: $editing) { entry in
            EditEntrySheet(entry: entry)
        }
        .sheet(item: $newMeal) { MealEditorView(draft: $0, saved: nil) }
        .sheet(isPresented: $setsUpProfile) { ProfileFlow() }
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
            if isOpen {
                Button("Add Food", systemImage: "plus") { add(meal) }
                    .font(.subheadline.weight(.medium))
            }
            let before = entriesBefore.filter { $0.meal == meal }
            if isOpen && logged.isEmpty && !before.isEmpty {
                Button {
                    perform { try context.copy(before, to: day) }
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
                    Menu {
                        Button("Save as Meal", systemImage: "square.and.arrow.down") {
                            newMeal = MealDraft(entries: logged, meal: meal)
                        }
                    } label: {
                        Image(systemName: "ellipsis")
                            .frame(width: 36, height: 28)
                            .contentShape(.rect)
                    }
                    .accessibilityLabel("More for \(Text(meal.title))")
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
            perform { try context.copy([entry], to: entry.day) }
        }
        .disabled(!isOpen)
        Menu("Move to", systemImage: "arrow.right") {
            ForEach(Meal.allCases.filter { $0 != entry.meal }) { meal in
                Button(meal.title, systemImage: meal.symbol) { perform { entry.meal = meal } }
            }
        }
        Button("Delete", systemImage: "trash", role: .destructive) { delete(entry) }
    }

    private func profilePrompt(hasGoals: Bool) -> some View {
        Button { setsUpProfile = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "target")
                    .font(.title2)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(hasGoals ? "Check your calorie target" : "Get your calorie target")
                        .font(.body.weight(.semibold))
                    Text("Based on your body, activity and goal")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Image(systemName: "chevron.forward")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .surface(padding: 16)
        }
        .buttonStyle(.plain)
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

    private func perform(_ change: () throws -> Void) {
        withAnimation {
            do {
                try change()
                try context.saveOrRollback()
            } catch {
                deleted = nil
                errorMessage = error.localizedDescription
            }
        }
    }
}

/// The calorie ring between what was eaten and the target.
private struct DaySummary: View {
    let total: NutritionFacts
    let goals: DailyGoals?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let ring = CalorieRing(progress: GoalProgress(consumed: total.calories, target: goals?.calories ?? 0))
        if let goals, !typeSize.isAccessibilitySize {
            HStack(spacing: 8) {
                number(total.calories, "Eaten")
                ring.frame(width: 178)
                number(goals.calories, "Target")
            }
        } else {
            VStack(spacing: 10) {
                ring.frame(maxWidth: 220)
                if let goals {
                    Text("\(Text(total.calories.wholeNumber).foregroundStyle(.primary).fontWeight(.semibold)) eaten of \(goals.calories.wholeNumber) kcal")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// The ring already says both numbers to VoiceOver.
    private func number(_ value: Double, _ title: LocalizedStringKey) -> some View {
        VStack(spacing: 2) {
            Text(value.wholeNumber)
                .font(.system(.title3, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .contentTransition(.numericText(value: value))
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity)
        .accessibilityHidden(true)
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
