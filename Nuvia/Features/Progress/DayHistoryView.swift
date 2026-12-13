import NuviaCore
import SwiftData
import SwiftUI

/// Every logged day with its totals, newest first. Also the readable table behind the charts.
struct DayHistoryView: View {
    let openDay: (DayKey) -> Void

    @Query private var entries: [DiaryEntry]
    @Query private var goalRecords: [GoalRecord]

    var body: some View {
        let totals = Statistics.dailyTotals(entries.map { (day: $0.day, facts: $0.facts) })
        let months = Dictionary(grouping: totals.keys, by: \.startOfMonth).sorted { $0.key > $1.key }
        List {
            ForEach(months, id: \.key) { month, days in
                Section {
                    ForEach(days.sorted(by: >), id: \.self) { day in
                        Button { openDay(day) } label: { row(day, totals[day] ?? .zero) }
                            .buttonStyle(.plain)
                    }
                } header: {
                    Text(month.noon(), format: .dateTime.month(.wide).year())
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .overlay {
            if totals.isEmpty { ContentUnavailableView("Nothing logged yet", systemImage: "book") }
        }
        .navigationTitle("All Days")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func row(_ day: DayKey, _ facts: NutritionFacts) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(day.noon(), format: .dateTime.weekday(.wide).day())
                Text("Protein \(facts.protein.wholeNumber) g · Carbs \(facts.carbs.wholeNumber) g · Fat \(facts.fat.wholeNumber) g")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(facts.calories.wholeNumber) kcal")
                    .fontWeight(.medium)
                if let goals = goalRecords.goals(on: day) {
                    Text("of \(goals.calories.wholeNumber)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .monospacedDigit()
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
    }
}
