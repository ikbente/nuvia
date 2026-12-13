import NuviaCore
import SwiftData
import SwiftUI

/// The habits of a day in the diary. Optional, and folded away with one tap.
struct HabitsSection: View {
    let day: DayKey
    let today: DayKey
    let protein: Double
    let goals: DailyGoals?

    @AppStorage(SettingsKey.habitsAreCollapsed) private var isCollapsed = false
    @AppStorage(SettingsKey.showsStreaks) private var showsStreaks = true
    @AppStorage(SettingsKey.waterGoal) private var waterGoal = SettingsDefault.waterGoal
    @Query(sort: \Habit.sortIndex) private var habits: [Habit]
    @Query private var records: [HabitDay]
    @Query private var water: [WaterDay]
    @State private var manages = false

    /// A habit counts from the day it was created, and on earlier days it was recorded for.
    private var shown: [Habit] {
        habits.filter { habit in
            day >= DayKey(habit.createdAt) || records.contains { $0.habitID == habit.id && $0.dayKey == day.rawValue }
        }
    }

    private var values: HabitValues {
        HabitValues(
            days: records, water: water.first { $0.dayKey == day.rawValue }?.milliliters ?? 0, waterGoal: waterGoal,
            protein: protein, proteinGoal: goals?.protein)
    }

    var body: some View {
        let shown = shown, values = values
        let progress = shown.map { values.progress(of: $0, on: day) }
        Section {
            if habits.isEmpty {
                Button { manages = true } label: {
                    Label {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Add a Habit").font(.subheadline.weight(.medium))
                            Text("Water, steps, sleep or anything you want to do daily")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                        }
                    } icon: {
                        Image(systemName: "checklist")
                    }
                }
            } else if !isCollapsed {
                ForEach(Array(zip(shown, progress)), id: \.0.id) { habit, progress in
                    HabitRow(habit: habit, progress: progress, streak: showsStreaks ? streak(habit) : 0, day: day)
                }
            }
        } header: {
            header(progress)
                .sheet(isPresented: $manages) { HabitsView() }
        }
    }

    private func header(_ progress: [HabitProgress]) -> some View {
        HStack(spacing: 8) {
            Button { withAnimation(.snappy) { isCollapsed.toggle() } } label: {
                HStack(spacing: 8) {
                    Label("Habits", systemImage: "checklist")
                    if !progress.isEmpty {
                        Text("\(progress.count(where: \.isDone)) of \(progress.count)")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                        Text(progress.completion, format: .percent.precision(.fractionLength(0)))
                            .foregroundStyle(.tint)
                            .monospacedDigit()
                            .contentTransition(.numericText(value: progress.completion))
                        Image(systemName: "chevron.down")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(.secondary)
                            .rotationEffect(.degrees(isCollapsed ? -90 : 0))
                    }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .disabled(progress.isEmpty)
            .accessibilityHint(isCollapsed ? "Shows your habits" : "Hides your habits")
            Spacer()
            if !habits.isEmpty {
                Button("Edit Habits", systemImage: "slider.horizontal.3") { manages = true }
                    .labelStyle(.iconOnly)
            }
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(.primary)
        .textCase(nil)
    }

    /// Days in a row up to the day shown. Protein is left out: it would need the whole diary.
    private func streak(_ habit: Habit) -> Int {
        let done: Set<DayKey> = switch habit.source {
        case .manual: Set(records.filter { $0.habitID == habit.id && $0.progress.isDone }.map(\.day))
        case .water: Set(water.filter { $0.milliliters >= waterGoal }.map { DayKey(rawValue: $0.dayKey) })
        case .protein: []
        }
        return done.streak(endingOn: day)
    }
}

/// One habit: a ring that fills up, and one tap to record more.
private struct HabitRow: View {
    let habit: Habit
    let progress: HabitProgress
    let streak: Int
    let day: DayKey

    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.waterServing) private var waterServing = SettingsDefault.waterServing
    @AppStorage(SettingsKey.showsWater) private var showsWater = false
    @State private var setsAmount = false
    @State private var amount = ""
    @State private var edits = false
    @State private var errorMessage: String?

    var body: some View {
        HStack(spacing: 12) {
            HabitRing(symbol: habit.symbol, progress: progress)
            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name)
                    .font(.body.weight(.medium))
                    .lineLimit(2)
                HStack(spacing: 8) {
                    if !habit.isCheck { Text(amountText) }
                    if streak > 1 {
                        Label("\(streak) days", systemImage: "flame")
                            .labelIconToTitleSpacing(3)
                            .accessibilityLabel("\(streak) days in a row")
                    }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            // Otherwise the line starts at the streak, the last label in the row.
            .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
            .accessibilityElement(children: .combine)
            action
        }
        .contentShape(.rect)
        .contextMenu { menu }
        .sensoryFeedback(.impact(weight: .light), trigger: progress.value)
        .sensoryFeedback(.success, trigger: progress.isDone) { !$0 && $1 }
        .sheet(isPresented: $edits) { HabitForm(habit: habit) }
        .alert("Set Amount", isPresented: $setsAmount) {
            TextField("Amount", text: $amount).keyboardType(.decimalPad)
            Button("Save") { if let value = DecimalField.parse(amount) { set(value) } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(habit.name) (\(habit.unit))")
        }
        .errorAlert($errorMessage)
    }

    private var amountText: String {
        switch habit.source {
        case .water:
            String.app("\((progress.value / 1_000).upToTwoDecimals) of \((progress.target / 1_000).upToTwoDecimals) L")
        case .protein: String.app("\(progress.value.wholeNumber) of \(progress.target.wholeNumber) g, from your diary")
        case .manual:
            String.app("\(progress.value.upToTwoDecimals) of \(progress.target.upToTwoDecimals) \(habit.unit)")
        }
    }

    @ViewBuilder
    private var action: some View {
        switch habit.source {
        case .protein: EmptyView()
        case .water: button("Add \(waterServing.wholeNumber) ml", "plus.circle.fill") { addWater(waterServing) }
        case .manual where habit.isCheck:
            button(
                progress.isDone ? "Mark \(habit.name) as Not Done" : "Mark \(habit.name) as Done",
                progress.isDone ? "checkmark.circle.fill" : "circle"
            ) { set(progress.isDone ? 0 : 1) }
        case .manual:
            button(
                "Add \(habit.step.upToTwoDecimals) \(habit.unit) to \(habit.name)", "plus.circle.fill"
            ) { set(progress.value + habit.step) }
        }
    }

    private func button(_ title: LocalizedStringKey, _ symbol: String, perform: @escaping () -> Void) -> some View {
        Button { withAnimation(.snappy) { perform() } } label: {
            Image(systemName: symbol)
                .symbolRenderingMode(.hierarchical)
                .contentTransition(.symbolEffect(.replace))
                .font(.title2)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(title))
    }

    @ViewBuilder
    private var menu: some View {
        if habit.source == .manual, !habit.isCheck {
            Button("Set Amount", systemImage: "number") {
                amount = progress.value > 0 ? progress.value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(L10n.locale)) : ""
                setsAmount = true
            }
            if progress.value > 0 {
                Button("Remove \(min(habit.step, progress.value).upToTwoDecimals) \(habit.unit)", systemImage: "minus") {
                    set(progress.value - habit.step)
                }
            }
        }
        if habit.source == .water, progress.value > 0 {
            Button("Remove \(waterServing.wholeNumber) ml", systemImage: "minus") { addWater(-waterServing) }
        }
        Button("Edit Habit", systemImage: "pencil") { edits = true }
    }

    private func set(_ value: Double) {
        do { try context.setHabit(habit, to: max(value, 0), on: day) } catch { errorMessage = error.localizedDescription }
    }

    private func addWater(_ milliliters: Double) {
        do { try context.addWater(milliliters, on: day) } catch { errorMessage = error.localizedDescription }
    }
}

/// The symbol of a habit inside its progress. Fills with colour once the target is reached.
struct HabitRing: View {
    let symbol: String
    let progress: HabitProgress

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            Circle().fill(progress.isDone ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.clear))
            Circle().stroke(Color.track, lineWidth: 3).opacity(progress.isDone ? 0 : 1)
            Circle()
                .trim(from: 0, to: progress.fraction)
                .stroke(Color.brand, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .opacity(progress.fraction > 0 ? 1 : 0)
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(progress.isDone ? AnyShapeStyle(Color.onBrand) : AnyShapeStyle(Color.brand))
                .symbolEffect(.bounce, options: .nonRepeating, value: reduceMotion ? false : progress.isDone)
        }
        .frame(width: 40, height: 40)
        .animation(reduceMotion ? nil : .smooth, value: progress)
        .accessibilityHidden(true)
    }
}
