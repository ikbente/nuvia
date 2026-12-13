import NuviaCore
import SwiftData
import SwiftUI

struct RemindersView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.openURL) private var openURL
    @AppStorage(SettingsKey.mealReminder) private var remindsOfMeals = false
    @AppStorage(SettingsKey.mealReminderTime) private var mealTime = SettingsDefault.mealReminderTime
    @AppStorage(SettingsKey.weightReminder) private var remindsOfWeight = false
    @AppStorage(SettingsKey.weightReminderTime) private var weightTime = SettingsDefault.weightReminderTime
    @AppStorage(SettingsKey.weightReminderDay) private var weightDay = SettingsDefault.weightReminderDay
    @State private var isDenied = false

    var body: some View {
        Form {
            Section {
                Toggle("Log meals", isOn: permitted($remindsOfMeals))
                if remindsOfMeals { time("Every day at", $mealTime) }
            } footer: {
                Text("Only sent on days without any entry.")
            }
            Section {
                Toggle("Weigh in", isOn: permitted($remindsOfWeight))
                if remindsOfWeight {
                    Picker("Day", selection: $weightDay) {
                        ForEach(weekdays, id: \.self) { Text(name(of: $0)).tag($0) }
                    }
                    time("At", $weightTime)
                }
            } footer: {
                Text("Skipped when you already recorded your weight that day.")
            }
        }
        .animation(.default, value: [remindsOfMeals, remindsOfWeight])
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .navigationTitle("Reminders")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: [mealTime, weightTime, weightDay]) { Reminders.refresh(context) }
        .alert("Notifications are off for Nuvia", isPresented: $isDenied) {
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Allow them in the Settings app to use reminders.")
        }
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

    private func time(_ title: LocalizedStringKey, _ minutes: Binding<Int>) -> some View {
        DatePicker(
            title,
            selection: Binding {
                Calendar.current.date(
                    bySettingHour: minutes.wrappedValue / 60, minute: minutes.wrappedValue % 60, second: 0, of: .now) ?? .now
            } set: {
                let parts = Calendar.current.dateComponents([.hour, .minute], from: $0)
                minutes.wrappedValue = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }, displayedComponents: .hourAndMinute)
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
