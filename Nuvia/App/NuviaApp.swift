import SwiftData
import SwiftUI

@main
struct NuviaApp: App {
    @State private var launch = LaunchState()
    @AppStorage(SettingsKey.appearance) private var appearance = Appearance.system

    var body: some Scene {
        WindowGroup {
            Group {
                switch launch.result {
                case .success(let container):
                    RootView().modelContainer(container)
                case .failure(let error):
                    RecoveryView(error: error) { launch.retry() }
                }
            }
            .tint(.brand)
            .preferredColorScheme(appearance.colorScheme)
        }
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
        #endif
        return Result { try Store.open() }
    }
}
