import Charts
import NuviaCore
import SwiftData
import SwiftUI

/// One measure at a time, so the chart never needs two scales.
enum TrendMetric: Hashable, CaseIterable, Identifiable {
    case calories
    case macro(Macro)
    case fiber

    static let allCases: [TrendMetric] = [.calories] + Macro.allCases.map(TrendMetric.macro) + [.fiber]

    var id: Self { self }

    var title: LocalizedStringKey {
        switch self {
        case .calories: "Calories"
        case .macro(let macro): macro.title
        case .fiber: "Fiber"
        }
    }

    var unit: String { self == .calories ? "kcal" : "g" }

    @MainActor var color: Color {
        switch self {
        case .calories: .brand
        case .macro(let macro): macro.color
        case .fiber: .fiber
        }
    }

    /// Nil when nothing is known, which is not the same as zero.
    func value(in facts: NutritionFacts) -> Double? {
        switch self {
        case .calories: facts.calories
        case .macro(let macro): macro.grams(in: facts)
        case .fiber: facts.fiber
        }
    }
}

struct NutritionTrend: View {
    let range: TrendRange
    let today: DayKey

    @State private var metric = TrendMetric.calories
    @Query private var entries: [DiaryEntry]
    @Query private var goalRecords: [GoalRecord]

    init(range: TrendRange, today: DayKey) {
        self.range = range
        self.today = today
        let first = range.start(endingOn: today).rawValue, last = today.rawValue
        _entries = Query(filter: #Predicate<DiaryEntry> { $0.dayKey >= first && $0.dayKey <= last })
    }

    var body: some View {
        let totals = Statistics.dailyTotals(entries.map { (day: $0.day, facts: $0.facts) })
        let average = Statistics.average(totals, today: today)
        let goals = goalRecords.goals(on: today)

        VStack(alignment: .leading, spacing: 16) {
            if totals.isEmpty {
                ContentUnavailableView(
                    "Nothing logged in this period", systemImage: "chart.bar",
                    description: Text("Your intake appears here as soon as you log a meal."))
            } else {
                IntakeChart(
                    points: Statistics.points(
                        totals, grouping: range.grouping, today: today,
                        firstWeekday: Calendar.current.firstWeekday),
                    average: average.facts, goals: goals, range: range, today: today, metric: $metric)
                Divider()
                VStack(alignment: .leading, spacing: 12) {
                    Text("Average macros")
                        .font(.subheadline.weight(.semibold))
                    MacroBars(facts: average.facts, goals: goals)
                    FiberBar(fiber: average.facts.fiber, target: goals?.fiber)
                }
                Text("Averages cover \(average.days) logged days. Days without entries are left out, and so is today until it is over.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .surface()
    }
}

/// Bars per day, week or month. Touching a bar replaces the headline with its value.
private struct IntakeChart: View {
    let points: [TrendPoint]
    let average: NutritionFacts
    let goals: DailyGoals?
    let range: TrendRange
    let today: DayKey
    @Binding var metric: TrendMetric

    @State private var touchedDate: Date?
    @Environment(\.dynamicTypeSize) private var typeSize

    private var selected: TrendPoint? {
        guard let touchedDate else { return nil }
        let start = DayKey(touchedDate).periodStart(range.grouping)
        return points.first { $0.day == start }
    }

    private var barWidth: MarkDimension {
        switch range {
        case .week: .fixed(22)
        case .month: .ratio(0.7)
        case .quarter: .fixed(14)
        case .year: .fixed(16)
        }
    }

    var body: some View {
        let target = goals.flatMap { metric.value(in: $0.facts) } ?? 0
        VStack(alignment: .leading, spacing: 14) {
            header
            Chart {
                ForEach(points) { point in
                    if let value = metric.value(in: point.average) {
                        BarMark(
                            x: .value("Date", point.day.noon(), unit: range.grouping.calendarUnit),
                            y: .value("Intake", value),
                            width: barWidth
                        )
                        .cornerRadius(4)
                        .foregroundStyle(metric.color)
                        .opacity(selected == nil || selected == point ? 1 : 0.35)
                    }
                }
                if target > 0 {
                    RuleMark(y: .value("Goal", target))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                        .foregroundStyle(Color.secondary)
                        .annotation(position: .top, alignment: .leading, spacing: 2) {
                            Text("Goal \(target.wholeNumber)")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                                .background(Color.surface.opacity(0.85), in: .capsule)
                        }
                }
            }
            .chartXScale(domain: range.dates(endingOn: today))
            .trendAxis(range, today: today)
            .chartYAxis {
                AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                    AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                    AxisValueLabel()
                }
            }
            .chartXSelection(value: $touchedDate)
            .sensoryFeedback(.selection, trigger: selected)
            .frame(height: 190)
        }
    }

    private var header: some View {
        let isLarge = typeSize.isAccessibilitySize
        let layout = isLarge
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .top))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                caption
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    headline
                        .font(.system(.title, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                    Text(metric.unit)
                        .foregroundStyle(.secondary)
                }
            }
            if !isLarge { Spacer() }
            Picker("Measure", selection: $metric) {
                ForEach(TrendMetric.allCases) { Text($0.title).tag($0) }
            }
            .labelsHidden()
        }
    }

    private var headline: Text {
        guard let value = metric.value(in: selected?.average ?? average) else {
            return Text(verbatim: "–").accessibilityLabel(Text("Unknown"))
        }
        return Text(value.wholeNumber)
    }

    private var caption: Text {
        guard let selected else { return Text("Daily average") }
        let date = selected.day.noon()
        switch range.grouping {
        case .day: return Text(date, format: .dateTime.weekday().day().month())
        case .week: return Text("Daily average, week of \(date, format: .dateTime.day().month())")
        case .month: return Text("Daily average, \(date, format: .dateTime.month(.wide).year())")
        }
    }
}

extension View {
    /// Date axis shared by the progress charts. Labels stop growing where they would collide;
    /// the headline above each chart repeats the values at full size.
    func trendAxis(_ range: TrendRange, today: DayKey) -> some View {
        chartXAxis {
            switch range {
            case .week:
                AxisMarks(values: .stride(by: .day)) { _ in
                    AxisValueLabel(format: .dateTime.weekday(.abbreviated), centered: true)
                }
            case .month:
                // Four labels; a fifth would not fit before the edge.
                let first = range.start(endingOn: today)
                AxisMarks(values: [0, 7, 14, 21].map { range.startDate(first.adding(days: $0)) }) { _ in
                    AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                }
            case .quarter:
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated))
                }
            case .year:
                AxisMarks(values: .stride(by: .month, count: 2)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated))
                }
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xLarge)
    }
}
