import NuviaCore
import SwiftData
import SwiftUI

enum AppTab: String {
    case today, diary, foods, progress, settings
}

struct RootView: View {
    @Binding var tab: AppTab
    @State private var catalog = FoodCatalog()
    @State private var today = DayKey.today()
    @State private var diaryDay = DayKey.today()
    @State private var offersProfile = false
    @AppStorage(SettingsKey.profileOffered) private var profileOffered = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context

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
        .fullScreenCover(isPresented: $offersProfile) { ProfileFlow(showsWelcome: true) }
        .onAppear(perform: offerProfile)
        .modifier(CatalogSync(catalog: catalog))
        .selectsNumbersOnEdit()
    }

    /// Once, for new users and for people who used Nuvia before it had profiles.
    private func offerProfile() {
        #if DEBUG
        if DebugLaunch.usesDemoData || DebugLaunch.screen != nil { return }
        #endif
        guard !profileOffered, let profile = try? context.fetchCount(FetchDescriptor<Profile>()), profile == 0 else { return }
        profileOffered = true
        offersProfile = true
    }

    private func refreshDay() {
        let now = DayKey.today()
        guard now != today else { return }
        if diaryDay == today { diaryDay = now }
        today = now
    }
}
