import NuviaCore
import SwiftData
import SwiftUI

/// Swipeable weeks. Each day shows how much of its calorie target was eaten.
struct WeekStrip: View {
    @Binding var day: DayKey
    let today: DayKey

    @State private var visibleWeek: DayKey?

    /// About two years back and one week ahead; older days are reachable with the date picker.
    private var weeks: [DayKey] {
        let current = today.startOfWeek()
        let first = min(day.startOfWeek(), current.adding(days: -7 * 104))
        let last = max(day.startOfWeek(), current.adding(days: 7))
        return stride(from: 0, through: first.days(until: last), by: 7).map { first.adding(days: $0) }
    }

    var body: some View {
        ScrollView(.horizontal) {
            LazyHStack(spacing: 0) {
                ForEach(weeks, id: \.self) { week in
                    WeekRow(week: week, selection: $day, today: today)
                        .containerRelativeFrame(.horizontal)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $visibleWeek)
        .scrollIndicators(.hidden)
        .frame(height: 76)
        .onAppear { visibleWeek = day.startOfWeek() }
        .onChange(of: day) { _, newDay in
            withAnimation(.snappy) { visibleWeek = newDay.startOfWeek() }
        }
    }
}

private struct WeekRow: View {
    let days: [DayKey]
    let today: DayKey
    @Binding var selection: DayKey
    @Query private var entries: [DiaryEntry]
    @Query private var goalRecords: [GoalRecord]

    init(week: DayKey, selection: Binding<DayKey>, today: DayKey) {
        days = (0..<7).map { week.adding(days: $0) }
        self.today = today
        _selection = selection
        let first = days[0].rawValue, last = days[6].rawValue
        _entries = Query(filter: #Predicate<DiaryEntry> { $0.dayKey >= first && $0.dayKey <= last })
    }

    var body: some View {
        let calories = Dictionary(grouping: entries, by: \.dayKey)
            .mapValues { $0.map(\.facts).total().calories }
        HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                let progress = GoalProgress(
                    consumed: calories[day.rawValue] ?? 0, target: goalRecords.goals(on: day).calories)
                Button { withAnimation(.snappy) { selection = day } } label: {
                    cell(day, progress: progress)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(Text(day.noon(), format: .dateTime.weekday(.wide).day().month(.wide)))
                .accessibilityValue("\(progress.consumed.wholeNumber) kcal")
                .accessibilityAddTraits(day == selection ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        // Seven columns cannot grow further without clipping; the title repeats the date in full.
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }

    private func cell(_ day: DayKey, progress: GoalProgress) -> some View {
        let isSelected = day == selection
        return VStack(spacing: 6) {
            Text(day.noon(), format: .dateTime.weekday(.narrow))
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
            ZStack {
                Circle().stroke(Color.track, lineWidth: 3)
                Circle()
                    .trim(from: 0, to: min(progress.fraction, 1))
                    .stroke(Color.brand, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .opacity(progress.consumed > 0 ? 1 : 0)
                if isSelected { Circle().fill(Color.brand).padding(4) }
                Text(day.noon(), format: .dateTime.day())
                    .font(.subheadline.weight(day == today || isSelected ? .bold : .regular))
                    .foregroundStyle(
                        isSelected ? AnyShapeStyle(Color.surface)
                            : day == today ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.primary))
            }
            .frame(width: 38, height: 38)
        }
        .contentShape(.rect)
    }
}

extension DayKey {
    /// First day of this week, following the phone's regional setting.
    func startOfWeek(calendar: Calendar = .current) -> DayKey {
        let weekday = calendar.component(.weekday, from: noon(calendar: calendar))
        return adding(days: -((weekday - calendar.firstWeekday + 7) % 7), calendar: calendar)
    }
}
