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

/// Display unit for body height. Storage is always centimetres.
public enum HeightUnit: String, Codable, CaseIterable, Identifiable, Sendable {
    case centimeters = "cm"
    case feet = "ft"

    public var id: String { rawValue }

    public static let validCentimeters: ClosedRange<Double> = 100...250

    /// 180 cm → 5 ft 11 in
    public static func feetAndInches(_ centimeters: Double) -> (feet: Int, inches: Int) {
        let inches = Int((centimeters / 2.54).rounded())
        return (inches / 12, inches % 12)
    }

    public static func centimeters(feet: Int, inches: Int) -> Double { Double(feet * 12 + inches) * 2.54 }
}
