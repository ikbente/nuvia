import NuviaCore
import SwiftData
import SwiftUI

struct RemindersView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.mealReminder) private var remindsOfMeals = false
    @AppStorage(SettingsKey.mealReminderTime) private var mealTime = SettingsDefault.mealReminderTime
    @AppStorage(SettingsKey.weightReminder) private var remindsOfWeight = false
    @AppStorage(SettingsKey.weightReminderTime) private var weightTime = SettingsDefault.weightReminderTime
    @AppStorage(SettingsKey.weightReminderDay) private var weightDay = SettingsDefault.weightReminderDay
    @Query(sort: \Habit.sortIndex) private var habits: [Habit]
    @State private var isDenied = false
    @State private var editsHabits = false

    var body: some View {
        Form {
            Section {
                Toggle("Log meals", isOn: permitted($remindsOfMeals))
                if remindsOfMeals { TimeOfDayPicker(title: "Every day at", minutes: $mealTime) }
            } footer: {
                Text("Only sent on days without any entry.")
            }
            Section {
                Toggle("Weigh in", isOn: permitted($remindsOfWeight))
                if remindsOfWeight {
                    Picker("Day", selection: $weightDay) {
                        ForEach(weekdays, id: \.self) { Text(name(of: $0)).tag($0) }
                    }
                    TimeOfDayPicker(title: "At", minutes: $weightTime)
                }
            } footer: {
                Text("Skipped when you already recorded your weight that day.")
            }
            Section {
                ForEach(habits.filter { $0.reminder != nil }) { habit in
                    LabeledContent(habit.name) { Text(time(habit.reminder ?? 0)) }
                }
                Button("Edit Habits") { editsHabits = true }
            } header: {
                Text("Habits")
            } footer: {
                Text("Each habit has its own reminder, set when you edit it.")
            }
        }
        .animation(.default, value: [remindsOfMeals, remindsOfWeight])
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .navigationTitle("Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: [mealTime, weightTime, weightDay]) { Reminders.refresh(context) }
        .notificationsAreOffAlert(isPresented: $isDenied)
        .sheet(isPresented: $editsHabits) { HabitsView() }
    }

    /// Asks for permission the first time a reminder is switched on.
    private func permitted(_ setting: Binding<Bool>) -> Binding<Bool> {
        Binding(get: { setting.wrappedValue }) { isOn in
            setting.wrappedValue = isOn
            Task {
                if isOn, await !Reminders.requestPermission() {
                    setting.wrappedValue = false
                    isDenied = true
                }
                Reminders.refresh(context)
            }
        }
    }

    private func time(_ minutes: Int) -> String {
        TimeOfDayPicker.date(minutes).formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: L10n.locale))
    }

    /// In the order of the user's calendar.
    private var weekdays: [Int] { (0..<7).map { (Calendar.current.firstWeekday - 1 + $0) % 7 + 1 } }

    private func name(of weekday: Int) -> String {
        // 1 January 2023 was a Sunday.
        DayKey(rawValue: 20_230_101).adding(days: weekday - 1).noon()
            .formatted(Date.FormatStyle(locale: L10n.locale).weekday(.wide))
            .capitalized(with: L10n.locale)
    }
}

/// A clock time stored as minutes after midnight.
struct TimeOfDayPicker: View {
    let title: LocalizedStringKey
    @Binding var minutes: Int

    var body: some View {
        DatePicker(
            title,
            selection: Binding {
                Self.date(minutes)
            } set: {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                minutes = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }, displayedComponents: .hourAndMinute)
    }

    static func date(_ minutes: Int) -> Date {
        Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now
    }
}

extension View {
    /// Explains that iOS blocks the reminder that was just switched on.
    func notificationsAreOffAlert(isPresented: Binding<Bool>) -> some View {
        modifier(NotificationsAreOffAlert(isPresented: isPresented))
    }
}

private struct NotificationsAreOffAlert: ViewModifier {
    @Binding var isPresented: Bool
    @Environment(\.openURL) private var openURL

    func body(content: Content) -> some View {
        content.alert("Notifications are off for Nuvia", isPresented: $isPresented) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow them in the Settings app to use reminders.")
        }
    }
}
