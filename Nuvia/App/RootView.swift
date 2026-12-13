import NuviaCore
import SwiftUI

enum AppTab: String {
    case today, diary, foods, progress, settings
}

struct RootView: View {
    @State private var tab = AppTab.today
    @State private var catalog = FoodCatalog()
    @State private var today = DayKey.today()
    @State private var diaryDay = DayKey.today()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $tab) {
            Tab("Today", systemImage: "circle.dashed.inset.filled", value: .today) {
                TodayView(day: today) {
                    diaryDay = today
                    tab = .diary
                }
            }
            Tab("Diary", systemImage: "book", value: .diary) { DiaryView(today: today, day: $diaryDay) }
            Tab("Foods", systemImage: "fork.knife", value: .foods) { FoodsView() }
            Tab("Progress", systemImage: "chart.bar.xaxis", value: .progress) {
                TrendsView(today: today) {
                    diaryDay = $0
                    tab = .diary
                }
            }
            Tab("Settings", systemImage: "gearshape", value: .settings) { SettingsView() }
        }
        // The app can stay in memory for days, so the current day has to be refreshed.
        .onChange(of: scenePhase) { refreshDay() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refreshDay()
        }
        #if DEBUG
        .onAppear { if let initial = DebugLaunch.tab { tab = initial } }
        .sheet(isPresented: .constant(DebugLaunch.sheet != nil)) { DebugLaunch.sheet }
        #endif
        .modifier(CatalogSync(catalog: catalog))
        .selectsNumbersOnEdit()
    }

    private func refreshDay() {
        let now = DayKey.today()
        guard now != today else { return }
        if diaryDay == today { diaryDay = now }
        today = now
    }
}
