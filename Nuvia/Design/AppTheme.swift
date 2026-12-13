import SwiftUI

/// A coherent set of accent and page colours. Text colours on every accent meet a contrast of
/// 4.5:1 in both appearances; `tools/check_contrast.py` verifies it.
enum AppTheme: String, CaseIterable, Identifiable {
    case forest, ocean, plum, terracotta, graphite

    struct Pair {
        let light: UInt32
        let dark: UInt32
        var color: Color { Color(light: light, dark: dark) }
    }

    var id: String { rawValue }

    var brand: Pair {
        switch self {
        case .forest: Pair(light: 0x1E7355, dark: 0x58C79C)
        case .ocean: Pair(light: 0x1F65A6, dark: 0x6DB3F0)
        case .plum: Pair(light: 0x7A4199, dark: 0xC79AE3)
        case .terracotta: Pair(light: 0xA84A24, dark: 0xF0A07A)
        case .graphite: Pair(light: 0x3F474D, dark: 0xC3CCD2)
        }
    }

    /// Text and symbols on `brand`.
    var onBrand: Pair {
        switch self {
        case .forest: Pair(light: 0xFFFFFF, dark: 0x06281C)
        case .ocean: Pair(light: 0xFFFFFF, dark: 0x06213A)
        case .plum: Pair(light: 0xFFFFFF, dark: 0x2B1038)
        case .terracotta: Pair(light: 0xFFFFFF, dark: 0x3A1506)
        case .graphite: Pair(light: 0xFFFFFF, dark: 0x171B1E)
        }
    }

    /// Marks progress past the target.
    var brandDeep: Pair {
        switch self {
        case .forest: Pair(light: 0x0F4534, dark: 0xA6EBCF)
        case .ocean: Pair(light: 0x123D66, dark: 0xB9DCFA)
        case .plum: Pair(light: 0x4A235F, dark: 0xE5CDF3)
        case .terracotta: Pair(light: 0x682A11, dark: 0xF9CDB8)
        case .graphite: Pair(light: 0x1F2427, dark: 0xE8EDF0)
        }
    }

    /// Background behind content: the neutral page with a trace of the accent.
    var page: Pair {
        switch self {
        case .forest: Pair(light: 0xF4F5F2, dark: 0x0D0F0E)
        case .ocean: Pair(light: 0xF2F5F8, dark: 0x0C0F12)
        case .plum: Pair(light: 0xF6F4F7, dark: 0x100D11)
        case .terracotta: Pair(light: 0xF7F4F1, dark: 0x110E0C)
        case .graphite: Pair(light: 0xF4F4F5, dark: 0x0E0E0F)
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .forest: "Forest"
        case .ocean: "Ocean"
        case .plum: "Plum"
        case .terracotta: "Terracotta"
        case .graphite: "Graphite"
        }
    }
}

/// Holds the chosen theme. Views that use `Color.brand` update on their own when it changes.
@MainActor
@Observable
final class ThemeStore {
    static let shared = ThemeStore()

    var theme: AppTheme {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: SettingsKey.theme) }
    }

    private init() {
        theme = UserDefaults.standard.string(forKey: SettingsKey.theme).flatMap(AppTheme.init(rawValue:)) ?? .forest
    }
}
