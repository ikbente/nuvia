import Foundation
import NuviaCore
import Synchronization

/// The interface language: the system's, unless chosen in Settings.
///
/// The choice is stored where iOS keeps its own per-app language, so it also shows up under
/// Settings > Nuvia and covers system-provided screens from the next launch on. Until then
/// `L10n` switches everything the app draws itself.
enum AppLanguage: String, CaseIterable, Identifiable {
    case system, english = "en", french = "fr"

    var id: String { rawValue }

    private static let key = "AppleLanguages"

    static var selected: AppLanguage {
        get {
            let own = Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain(forName:))
            guard let first = (own?[key] as? [String])?.first else { return .system }
            return first.hasPrefix("fr") ? .french : .english
        }
        set {
            if newValue == .system {
                UserDefaults.standard.removeObject(forKey: key)
            } else {
                UserDefaults.standard.set([newValue.rawValue], forKey: key)
            }
            L10n.update()
        }
    }

    /// Language actually shown.
    fileprivate static func resolve() -> LibraryLanguage {
        switch selected {
        case .english: return .english
        case .french: return .french
        case .system:
            let preferred = UserDefaults.standard.stringArray(forKey: key) ?? Locale.preferredLanguages
            let match = Bundle.preferredLocalizations(
                from: LibraryLanguage.allCases.map(\.rawValue), forPreferences: preferred).first
            return match.flatMap(LibraryLanguage.init(rawValue:)) ?? .english
        }
    }
}

/// Current language, readable from anywhere. Views are rebuilt when it changes.
enum L10n {
    private struct State {
        var language: LibraryLanguage
        var locale: Locale
        var bundle: Bundle
    }

    private static let state = Mutex(make())

    static var language: LibraryLanguage { state.withLock { $0.language } }
    /// The shown language with the user's own region, so dates and numbers follow both.
    static var locale: Locale { state.withLock { $0.locale } }
    static var bundle: Bundle { state.withLock { $0.bundle } }

    static func update() {
        let new = make()
        state.withLock { $0 = new }
    }

    private static func make() -> State {
        let language = AppLanguage.resolve()
        var locale = Locale.current
        if locale.language.languageCode?.identifier != language.rawValue {
            var parts = Locale.Components(locale: locale)
            parts.languageComponents = Locale.Language.Components(identifier: language.rawValue)
            locale = Locale(components: parts)
        }
        let bundle = Bundle.main.path(forResource: language.rawValue, ofType: "lproj").flatMap(Bundle.init(path:))
        return State(language: language, locale: locale, bundle: bundle ?? .main)
    }
}

/// Lets the root view rebuild the interface when the language is changed.
@MainActor
@Observable
final class LanguageStore {
    static let shared = LanguageStore()

    private(set) var language = L10n.language
    private(set) var selected = AppLanguage.selected

    func select(_ choice: AppLanguage) {
        AppLanguage.selected = choice
        selected = choice
        language = L10n.language
    }
}

extension String {
    /// Text outside SwiftUI views, in the language chosen in the app.
    static func app(_ key: LocalizationValue) -> String {
        String(localized: key, bundle: L10n.bundle, locale: L10n.locale)
    }
}
