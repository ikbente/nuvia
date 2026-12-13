import SwiftData
import SwiftUI

@main
struct NuviaApp: App {
    #if DEBUG
    init() { DebugLaunch.forgetLanguageChoice() }
    #endif

    var body: some Scene {
        WindowGroup { AppContent() }
    }
}

private struct AppContent: View {
    @State private var launch = LaunchState()
    @State private var tab = AppTab.diary
    @AppStorage(SettingsKey.appearance) private var appearance = Appearance.system

    var body: some View {
        Group {
            switch launch.result {
            case .success(let container):
                ProfileGate(tab: $tab).modelContainer(container)
            case .failure(let error):
                RecoveryView(error: error) { launch.retry() }
            }
        }
        // A new language rebuilds every screen; the tab is kept.
        .id(LanguageStore.shared.language)
        .environment(\.locale, L10n.locale)
        .tint(.brand)
        .preferredColorScheme(appearance.colorScheme)
    }
}

/// Holds the opened database, or the reason it could not be opened.
@MainActor
@Observable
final class LaunchState {
    private(set) var result: Result<ModelContainer, any Error>

    init() { result = Self.open() }

    func retry() { result = Self.open() }

    private static func open() -> Result<ModelContainer, any Error> {
        #if DEBUG
        if DebugLaunch.usesDemoData { return Result { try DebugLaunch.demoContainer() } }
        if DebugLaunch.startsEmpty { return Result { try Store.inMemory() } }
        #endif
        return Result {
            let container = try Store.open()
            // Tried again at the next launch if it fails, because the old settings are still there.
            try? WaterSettings.convert(in: container.mainContext)
            return container
        }
    }
}
