import NuviaCore
import SwiftData
import SwiftUI

/// Creates, orders and deletes habits, and sets how the diary shows them.
struct HabitsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.showsHabits) private var showsHabits = true
    @AppStorage(SettingsKey.showsStreaks) private var showsStreaks = true
    @Query(sort: \Habit.sortIndex) private var habits: [Habit]
    @State private var editing: Habit?
    @State private var template: HabitTemplate?
    @State private var deleting: Habit?
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(habits) { habit in
                        Button { editing = habit } label: { row(habit) }
                            .buttonStyle(.plain)
                    }
                    .onMove(perform: move)
                    .onDelete { deleting = $0.first.map { habits[$0] } }
                    Button("New Habit", systemImage: "plus") { template = .empty }
                } footer: {
                    if habits.isEmpty { Text("Habits are optional and separate from your calories.") }
                }
                let suggestions = HabitTemplate.suggestions.filter { suggestion in
                    !habits.contains { $0.name == suggestion.name || ($0.source == suggestion.source && suggestion.source != .manual) }
                }
                if !suggestions.isEmpty {
                    Section("Ideas") {
                        ForEach(suggestions) { suggestion in
                            Button { template = suggestion } label: { idea(suggestion) }
                                .buttonStyle(.plain)
                        }
                    }
                }
                Section("Diary") {
                    Toggle("Show habits", isOn: $showsHabits)
                    Toggle("Show streaks", isOn: $showsStreaks)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.page)
            .navigationTitle("Habits")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                if habits.count > 1 { ToolbarItem(placement: .topBarLeading) { EditButton() } }
            }
        }
        .sheet(item: $editing) { HabitForm(habit: $0) }
        .sheet(item: $template) { HabitForm(template: $0, sortIndex: (habits.last?.sortIndex ?? -1) + 1) }
        .confirmationDialog(
            "Delete \(deleting?.name ?? "")?",
            isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible,
            presenting: deleting
        ) { habit in
            Button("Delete Habit", role: .destructive) {
                do { try context.deleteHabit(habit) } catch { errorMessage = error.localizedDescription }
                Reminders.refresh(context)
            }
        } message: { habit in
            switch habit.source {
            case .manual: Text("Everything recorded for this habit is deleted too.")
            case .water: Text("The water you recorded is kept and appears again when you add a water habit.")
            case .protein: Text("Your diary does not change.")
            }
        }
        .errorAlert($errorMessage)
    }

    private func row(_ habit: Habit) -> some View {
        HStack(spacing: 12) {
            HabitRing(symbol: habit.symbol, progress: HabitProgress(value: 0, target: 1))
            VStack(alignment: .leading, spacing: 2) {
                Text(habit.name)
                if let detail = detail(habit) {
                    Text(detail).font(.footnote).foregroundStyle(.secondary)
                }
            }
            Spacer()
            if habit.reminder != nil {
                Image(systemName: "bell").foregroundStyle(.secondary).accessibilityLabel("Reminder on")
            }
        }
        .contentShape(.rect)
    }

    private func detail(_ habit: Habit) -> String? {
        switch habit.source {
        case .protein: String.app("Uses your protein goal")
        case .water, .manual:
            habit.isCheck ? nil : String.app("\(habit.target.upToTwoDecimals) \(habit.unitText) a day")
        }
    }

    private func idea(_ idea: HabitTemplate) -> some View {
        HStack(spacing: 12) {
            HabitRing(symbol: idea.symbol, progress: HabitProgress(value: 0, target: 1))
            Text(idea.name)
            Spacer()
            Image(systemName: "plus.circle.fill")
                .symbolRenderingMode(.hierarchical)
                .font(.title3)
                .foregroundStyle(.tint)
        }
        .contentShape(.rect)
    }

    private func move(_ source: IndexSet, _ destination: Int) {
        var order = habits
        order.move(fromOffsets: source, toOffset: destination)
        for (index, habit) in order.enumerated() { habit.sortIndex = index }
        do { try context.saveOrRollback() } catch { errorMessage = error.localizedDescription }
    }
}

/// The values a new habit starts with. All of them can be changed before saving.
struct HabitTemplate: Identifiable {
    var name: String
    var symbol: String
    var target = 1.0
    var unit = ""
    var step = 1.0
    var source = HabitSource.manual

    var id: String { symbol + name }

    static let empty = HabitTemplate(name: "", symbol: "star")

    @MainActor static var suggestions: [HabitTemplate] {
        [
            .init(name: .app("Drink water"), symbol: "drop", target: 2_000, unit: "ml", step: 250, source: .water),
            .init(name: .app("Walk"), symbol: "figure.walk", target: 30, unit: "min", step: 10),
            .init(name: .app("Steps"), symbol: "shoeprints.fill", target: 8_000, unit: .app("steps"), step: 1_000),
            .init(name: .app("Exercise"), symbol: "dumbbell"),
            .init(name: .app("Protein goal"), symbol: "fish", source: .protein),
            .init(name: .app("Sleep"), symbol: "bed.double", target: 8, unit: "h", step: 0.5),
            .init(name: .app("Read"), symbol: "book", target: 20, unit: .app("pages"), step: 5),
            .init(name: .app("Stretch"), symbol: "figure.flexibility", target: 10, unit: "min", step: 5),
        ]
    }
}
