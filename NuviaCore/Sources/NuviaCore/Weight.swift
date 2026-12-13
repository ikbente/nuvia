import Foundation

/// Display unit for body weight. Storage is always kilograms.
public enum WeightUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case kilograms = "kg"
    case pounds = "lb"

    public var id: String { rawValue }
    public var symbol: String { rawValue }

    private var kilogramsPerUnit: Double { self == .kilograms ? 1 : 0.45359237 }

    public func fromKilograms(_ kilograms: Double) -> Double { kilograms / kilogramsPerUnit }
    public func toKilograms(_ value: Double) -> Double { value * kilogramsPerUnit }

    /// Plausible human weights; anything outside is almost certainly a typo.
    public static let validKilograms: ClosedRange<Double> = 20...400
}
