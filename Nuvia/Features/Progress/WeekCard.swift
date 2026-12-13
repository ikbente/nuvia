import NuviaCore
import SwiftData
import SwiftUI

/// The last seven finished days at a glance, with what is worth acting on.
struct WeekCard: View {
    private static let reach = 120

    let today: DayKey

    @Environment(\.dynamicTypeSize) private var typeSize
    @Query private var entries: [DiaryEntry]
    @Query private var goalRecords: [GoalRecord]

    init(today: DayKey) {
        self.today = today
        let first = today.adding(days: -Self.reach).rawValue, last = today.rawValue
        _entries = Query(filter: #Predicate<DiaryEntry> { $0.dayKey >= first && $0.dayKey <= last })
    }

    var body: some View {
        let goals = goalRecords.goals(on: today)
        let summary = WeeklySummary(
            totals: Statistics.dailyTotals(entries.map { (day: $0.day, facts: $0.facts) }), goals: goals, today: today)
        if let average = summary.average {
            VStack(alignment: .leading, spacing: 14) {
                Text("Last 7 Days")
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                let layout = typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                    : AnyLayout(HStackLayout(alignment: .top, spacing: 12))
                layout {
                    figure(Text("\(average.calories.wholeNumber) kcal"), caption(average, goals))
                    figure(Text("\(summary.loggedDays) of \(WeeklySummary.days)"), Text("days logged"))
                    figure(
                        Text(verbatim: summary.streak >= Self.reach ? "\(Self.reach)+" : "\(summary.streak)"),
                        Text("days in a row"))
                }
                if !summary.insights.isEmpty {
                    Divider()
                    ForEach(summary.insights, id: \.self) { insight in
                        Label { Text(text(insight)) } icon: {
                            Image(systemName: symbol(insight)).foregroundStyle(.tint)
                        }
                        .font(.subheadline)
                    }
                }
            }
            .surface()
        }
    }

    private func caption(_ average: NutritionFacts, _ goals: DailyGoals?) -> Text {
        guard let goals else { return Text("a day on average") }
        let difference = average.calories - goals.calories
        return abs(difference) < 50 ? Text("a day, on target") : Text("a day, \(difference.signedWholeNumber) to target")
    }

    private func figure(_ value: Text, _ caption: Text) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            value
                .font(.system(.title3, design: .rounded, weight: .semibold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            caption
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    private func text(_ insight: WeeklySummary.Insight) -> LocalizedStringKey {
        switch insight {
        case .lowProtein(let average, let target):
            "Protein averages \(average.wholeNumber) g of \(target.wholeNumber) g. Eggs, yogurt, fish, meat or legumes help most."
        case .lowFiber(let average, let target):
            "Fiber averages \(average.wholeNumber) g of \(target.wholeNumber) g. Legumes, vegetables, fruit and whole grains add it."
        case .weekendHigher(let calories):
            "On weekends you eat about \(calories.wholeNumber) kcal a day more than on weekdays."
        case .change(let calories):
            calories > 0
                ? "About \(calories.wholeNumber) kcal a day more than the week before."
                : "About \(abs(calories).wholeNumber) kcal a day less than the week before."
        }
    }

    private func symbol(_ insight: WeeklySummary.Insight) -> String {
        switch insight {
        case .lowProtein: "fish"
        case .lowFiber: "leaf"
        case .weekendHigher: "calendar"
        case .change(let calories): calories > 0 ? "arrow.up.right" : "arrow.down.right"
        }
    }
}
