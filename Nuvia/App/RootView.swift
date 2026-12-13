import NuviaCore
import SwiftData
import SwiftUI

enum AppTab: String, CaseIterable {
    case diary, progress, recipes, profile
}

struct RootView: View {
    @Binding var tab: AppTab
    @State private var catalog = FoodCatalog()
    @State private var today = DayKey.today()
    @State private var diaryDay = DayKey.today()
    @State private var offersProfile = false
    @State private var showsAddMenu = false
    /// Chosen in the Add menu; opens once the menu is gone.
    @State private var chosen: AddAction?
    @State private var adding: AddSheet?
    @State private var keyboardIsShown = false
    /// Changes when the selected tab is tapped again, which returns it to its first screen.
    @State private var visits: [AppTab: Int] = [:]
    @AppStorage(SettingsKey.profileOffered) private var profileOffered = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.modelContext) private var context

    /// An action together with the day it was chosen for.
    private struct AddSheet: Identifiable {
        let action: AddAction
        let day: DayKey
        var id: String { action.rawValue }
    }

    var body: some View {
        TabView(selection: $tab) {
            screen(.diary) { DiaryView(today: today, day: $diaryDay) }
            screen(.progress) {
                TrendsView(today: today) {
                    diaryDay = $0
                    tab = .diary
                }
            }
            screen(.recipes) { RecipesView() }
            screen(.profile) { ProfileView() }
        }
        .overlay(alignment: .bottom) {
            if !keyboardIsShown {
                BottomBar(tab: tab, select: select) { showsAddMenu = true }
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardIsShown = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardIsShown = false
        }
        .sheet(isPresented: $showsAddMenu, onDismiss: openChosen) {
            AddMenu(day: dayForAdding, today: today) {
                chosen = $0
                showsAddMenu = false
            }
        }
        .sheet(item: $adding) { $0.action.view(day: $0.day) }
        // The app can stay in memory for days, so the current day has to be refreshed.
        .onChange(of: scenePhase) {
            refreshDay()
            // On leaving, so a reminder is dropped once its meal or weight was recorded.
            if scenePhase != .inactive, !Self.isDemo { Reminders.refresh(context) }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            refreshDay()
        }
        #if DEBUG
        .onAppear { if let initial = DebugLaunch.tab { tab = initial } }
        .sheet(isPresented: .constant(DebugLaunch.sheet != nil)) { DebugLaunch.sheet }
        .task { await DebugLaunch.scrollToEnd() }
        #endif
        .fullScreenCover(isPresented: $offersProfile) { ProfileFlow(showsWelcome: true) }
        .onAppear(perform: offerProfile)
        .modifier(CatalogSync(catalog: catalog))
        .selectsNumbersOnEdit()
    }

    private func screen(_ value: AppTab, @ViewBuilder content: () -> some View) -> some TabContent<AppTab> {
        Tab(value: value) {
            content()
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Color.clear.frame(height: keyboardIsShown ? 0 : BottomBar.reservedHeight)
                }
                .toolbarVisibility(.hidden, for: .tabBar)
                .id(visits[value, default: 0])
        }
    }

    private func select(_ new: AppTab) {
        if new != tab {
            tab = new
        } else if new == .diary {
            withAnimation { diaryDay = today }
        } else {
            visits[new, default: 0] += 1
        }
    }

    /// The day on screen in the diary, otherwise today.
    private var dayForAdding: DayKey { tab == .diary && diaryDay.isLoggable(today: today) ? diaryDay : today }

    private func openChosen() {
        guard let chosen else { return }
        adding = AddSheet(action: chosen, day: dayForAdding)
        self.chosen = nil
    }

    /// Once, for new users and for people who used Nuvia before it had profiles.
    private func offerProfile() {
        guard !Self.isDemo, !profileOffered, let profile = try? context.fetchCount(FetchDescriptor<Profile>()), profile == 0 else { return }
        profileOffered = true
        offersProfile = true
    }

    private static var isDemo: Bool {
        #if DEBUG
        DebugLaunch.usesDemoData || DebugLaunch.screen != nil
        #else
        false
        #endif
    }

    private func refreshDay() {
        let now = DayKey.today()
        guard now != today else { return }
        if diaryDay == today { diaryDay = now }
        today = now
    }
}
