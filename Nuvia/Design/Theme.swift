import NuviaCore
import SwiftUI

extension Color {
    /// Page background behind grouped content.
    @MainActor static var page: Color { ThemeStore.shared.theme.page.color }
    /// Surface that holds content on top of `page`.
    static let surface = Color(light: 0xFFFFFF, dark: 0x191C1A)
    /// Unfilled part of rings and bars.
    static let track = Color(light: 0xE3E6E0, dark: 0x2A2F2C)
    @MainActor static var brand: Color { ThemeStore.shared.theme.brand.color }
    /// Text and symbols on a `brand` background.
    @MainActor static var onBrand: Color { ThemeStore.shared.theme.onBrand.color }
    /// Deeper brand shade, used where progress passes the target.
    @MainActor static var brandDeep: Color { ThemeStore.shared.theme.brandDeep.color }
    /// Fibre is not a macro, so it stays out of the macro colours.
    static let fiber = Color(light: 0x5B7F2B, dark: 0x9BC25F)

    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
        })
    }
}

extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat(hex >> 16 & 0xFF) / 255,
            green: CGFloat(hex >> 8 & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1)
    }
}

extension Macro {
    /// Checked for colour-blind separation and contrast on `surface` in both appearances.
    var color: Color {
        switch self {
        case .protein: Color(light: 0x3F66C8, dark: 0x5F8BEE)
        case .carbs: Color(light: 0xB97908, dark: 0xC88B1F)
        case .fat: Color(light: 0xB4487A, dark: 0xD95F94)
        }
    }

    var title: LocalizedStringKey {
        switch self {
        case .protein: "Protein"
        case .carbs: "Carbs"
        case .fat: "Fat"
        }
    }
}

extension Meal {
    var title: LocalizedStringKey {
        switch self {
        case .breakfast: "Breakfast"
        case .lunch: "Lunch"
        case .dinner: "Dinner"
        case .snacks: "Snacks"
        }
    }

    var symbol: String {
        switch self {
        case .breakfast: "sunrise"
        case .lunch: "sun.max"
        case .dinner: "moon.stars"
        case .snacks: "carrot"
        }
    }
}

enum Metrics {
    static let pagePadding: CGFloat = 16
    static let cornerRadius: CGFloat = 22
}

extension View {
    /// Rounded content surface. Use one per group of related content, not per item.
    func surface(padding: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.surface, in: .rect(cornerRadius: Metrics.cornerRadius, style: .continuous))
    }
}

extension Double {
    /// "1,240"
    var wholeNumber: String { formatted(.number.precision(.fractionLength(0)).locale(L10n.locale)) }
    /// "+250", "−550"
    var signedWholeNumber: String {
        formatted(.number.precision(.fractionLength(0)).sign(strategy: .always(includingZero: false)).locale(L10n.locale))
    }
    /// "12.5", "12"
    var upToOneDecimal: String { formatted(.number.precision(.fractionLength(0...1)).locale(L10n.locale)) }
    /// "0.75", for quantities
    var upToTwoDecimals: String { formatted(.number.precision(.fractionLength(0...2)).locale(L10n.locale)) }
    /// "81.4"
    var oneDecimal: String { formatted(.number.precision(.fractionLength(1)).locale(L10n.locale)) }
    /// "+0.4", "−1.2", "0.0"
    var signedOneDecimal: String {
        formatted(.number.precision(.fractionLength(1)).sign(strategy: .always(includingZero: false)).locale(L10n.locale))
    }
    /// "−0.35"
    var signedTwoDecimals: String {
        formatted(.number.precision(.fractionLength(2)).sign(strategy: .always(includingZero: false)).locale(L10n.locale))
    }
}
