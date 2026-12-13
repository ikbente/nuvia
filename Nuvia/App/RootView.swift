import NuviaCore
import SwiftUI

enum AppTab: String {
    case today, diary, foods, progress, settings
}

struct RootView: View {
    @State private var tab = AppTab.today
    @State private var today = DayKey.today()
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        TabView(selection: $tab) {
            Tab("Today", systemImage: "circle.dashed.inset.filled", value: .today) { TodayView(day: today) }
            Tab("Diary", systemImage: "book", value: .diary) { DiaryView() }
            Tab("Foods", systemImage: "fork.knife", value: .foods) { FoodsView() }
            Tab("Progress", systemImage: "chart.bar.xaxis", value: .progress) { TrendsView() }
            Tab("Settings", systemImage: "gearshape", value: .settings) { SettingsView() }
        }
        // The app can stay in memory for days, so the current day has to be refreshed.
        .onChange(of: scenePhase) { today = .today() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            today = .today()
        }
        #if DEBUG
        .onAppear { if let initial = DebugLaunch.tab { tab = initial } }
        #endif
    }
}
