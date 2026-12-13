import Foundation

/// How a water habit counts. Water is always stored in millilitres.
public enum WaterUnit: String, CaseIterable, Identifiable, Sendable {
    case milliliters = "ml"
    case liters = "L"
    case glasses = "glasses"

    public var id: String { rawValue }

    /// Millilitres in one unit.
    public var milliliters: Double {
        switch self {
        case .milliliters: 1
        case .liters: 1_000
        case .glasses: 250
        }
    }

    public func fromMilliliters(_ value: Double) -> Double { value / milliliters }
    public func toMilliliters(_ value: Double) -> Double { value * milliliters }
}
