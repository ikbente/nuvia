import NuviaCore
import SwiftData
import SwiftUI

struct DiaryView: View {
    let today: DayKey
    @Binding var day: DayKey

    @State private var addRequest: AddFoodRequest?
    @State private var picksDate = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                WeekStrip(day: $day, today: today)
                DiaryDayView(day: day, today: today) { addRequest = AddFoodRequest(day: day, meal: $0) }
                    .id(day)
            }
            .background(Color.page)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .reservesBottomBar()
            .toolbar {
                if day != today {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("Today") { withAnimation { day = today } }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) { AssistantButton() }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Choose Date", systemImage: "calendar") { picksDate = true }
                        .popover(isPresented: $picksDate) { datePicker }
                }
            }
        }
        .sheet(item: $addRequest) { AddFoodView(request: $0) }
    }

    private var title: Text {
        switch today.days(until: day) {
        case 0: Text("Today")
        case -1: Text("Yesterday")
        case 1: Text("Tomorrow")
        default: Text(day.noon(), format: .dateTime.weekday(.wide).day().month())
        }
    }

    private var datePicker: some View {
        DatePicker(
            "Date",
            selection: Binding(
                get: { min(day.noon(), today.lastMoment) },
                set: { day = min(DayKey($0), today); picksDate = false }),
            in: ...today.lastMoment, displayedComponents: .date
        )
        .datePickerStyle(.graphical)
        .frame(width: 320)
        .padding()
        .presentationCompactAdaptation(.popover)
    }
}

extension DayKey {
    /// For date pickers that end with this day.
    var lastMoment: Date {
        Calendar.current.startOfDay(for: adding(days: 1).noon()).addingTimeInterval(-1)
    }
}
