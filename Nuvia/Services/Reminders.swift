import Foundation
import NuviaCore
import SwiftData
import UserNotifications

/// Local reminders, planned two weeks ahead. Nothing is sent anywhere.
@MainActor
enum Reminders {
    static func plan(habits: [ReminderPlan.Habit]) -> ReminderPlan {
        let defaults = UserDefaults.standard
        func time(_ isOn: String, _ key: String, _ standard: Int) -> Int? {
            defaults.bool(forKey: isOn) ? defaults.object(forKey: key) as? Int ?? standard : nil
        }
        return ReminderPlan(
            meals: time(SettingsKey.mealReminder, SettingsKey.mealReminderTime, SettingsDefault.mealReminderTime),
            weight: time(SettingsKey.weightReminder, SettingsKey.weightReminderTime, SettingsDefault.weightReminderTime),
            weightWeekday: defaults.object(forKey: SettingsKey.weightReminderDay) as? Int
                ?? SettingsDefault.weightReminderDay,
            habits: habits)
    }

    /// False when the user declined, now or earlier.
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Replaces all planned reminders, leaving out what is already done today.
    static func refresh(_ context: ModelContext) {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        let habits = (try? context.fetch(FetchDescriptor<Habit>())) ?? []
        let values = habits.isEmpty ? nil : try? HabitValues(context: context, day: .today())
        let plan = plan(
            habits: habits.compactMap { habit in
                habit.reminder.map {
                    .init(
                        id: habit.id, minutes: $0,
                        isDoneToday: values?.progress(of: habit, on: .today()).isDone ?? false)
                }
            })
        guard !plan.isEmpty else { return }

        let now = Calendar.current.dateComponents([.hour, .minute], from: .now)
        let today = DayKey.today(), key = today.rawValue
        let meals = (try? context.fetchCount(FetchDescriptor<DiaryEntry>(predicate: #Predicate { $0.dayKey == key }))) ?? 0
        let weights = (try? context.fetchCount(FetchDescriptor<WeightEntry>(predicate: #Predicate { $0.dayKey == key }))) ?? 0
        let reminders = plan.reminders(
            today: today, minutesNow: (now.hour ?? 0) * 60 + (now.minute ?? 0), mealsDone: meals > 0,
            weightDone: weights > 0)

        for reminder in reminders {
            let content = UNMutableNotificationContent()
            content.sound = .default
            switch reminder.kind {
            case .meals:
                content.title = String.app("What did you eat today?")
                content.body = String.app("Logging your meals takes a minute.")
            case .weight:
                content.title = String.app("Time to weigh in")
                content.body = String.app("The same time of day gives the clearest trend.")
            case .habit(let id):
                guard let habit = habits.first(where: { $0.id == id }) else { continue }
                content.title = habit.name
                content.body = String.app("A small step for today.")
            }
            var moment = Calendar.current.dateComponents([.year, .month, .day], from: reminder.day.noon())
            moment.hour = reminder.minutes / 60
            moment.minute = reminder.minutes % 60
            center.add(
                UNNotificationRequest(
                    identifier: reminder.id, content: content,
                    trigger: UNCalendarNotificationTrigger(dateMatching: moment, repeats: false)))
        }
    }
}
