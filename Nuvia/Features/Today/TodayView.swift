import NuviaCore
import SwiftData
import SwiftUI

struct TodayView: View {
    @Query private var entries: [DiaryEntry]
    @Query private var goalRecords: [GoalRecord]

    private let day: DayKey

    init(day: DayKey) {
        self.day = day
        let key = day.rawValue
        _entries = Query(filter: #Predicate<DiaryEntry> { $0.dayKey == key }, sort: \DiaryEntry.date)
    }

    var body: some View {
        let eaten = entries.map(\.facts).total()
        let goals = goalRecords.goals(on: day)

        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    CalorieRing(progress: GoalProgress(consumed: eaten.calories, target: goals.calories))
                        .frame(maxWidth: 260)
                    MacroBars(facts: eaten, goals: goals)
                        .surface()
                }
                .padding(.horizontal, Metrics.pagePadding)
                .padding(.vertical, 12)
            }
            .background(Color.page)
            .navigationTitle("Today")
            .navigationSubtitle(Text(day.noon(), format: .dateTime.weekday(.wide).day().month(.wide)))
        }
    }
}
