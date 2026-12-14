import NuviaCore
import SwiftUI

struct TrendsView: View {
    let today: DayKey
    let openDay: (DayKey) -> Void

    @State private var range = TrendRange.week

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    TargetAdviceCard(today: today)
                    WeekCard(today: today)
                    Picker("Period", selection: $range) {
                        ForEach(TrendRange.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    NutritionTrend(range: range, today: today)
                    WeightTrend(range: range, today: today)
                    NavigationLink {
                        DayHistoryView(openDay: openDay)
                    } label: {
                        HStack {
                            Label("All days", systemImage: "list.bullet")
                            Spacer()
                            Image(systemName: "chevron.forward")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.tertiary)
                        }
                        .surface()
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.vertical, 12)
            }
            .background(Color.page)
            .navigationTitle("Progress")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { AssistantButton() } }
            .reservesBottomBar()
        }
    }
}

extension TrendRange {
    var title: LocalizedStringKey {
        switch self {
        case .week: "Week"
        case .month: "Month"
        case .quarter: "3 Months"
        case .year: "Year"
        }
    }

    /// Dates covered by a chart, from the first period's start to the last one's end.
    func dates(endingOn today: DayKey) -> ClosedRange<Date> {
        let first = start(endingOn: today).periodStart(grouping)
        let last = today.periodStart(grouping).periodEnd(grouping)
        return startDate(first)...startDate(last)
    }

    func startDate(_ day: DayKey) -> Date { Calendar.current.startOfDay(for: day.noon()) }
}

extension TrendRange.Grouping {
    var calendarUnit: Calendar.Component {
        switch self {
        case .day: .day
        case .week: .weekOfYear
        case .month: .month
        }
    }
}
