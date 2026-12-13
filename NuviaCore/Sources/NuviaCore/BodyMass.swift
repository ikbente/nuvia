import Foundation

/// Body mass index. A screening number for adults: it cannot tell muscle from fat.
public enum BodyMass {
    /// World Health Organization categories for adults.
    public enum Category: String, CaseIterable, Sendable {
        case underweight, healthy, overweight, obese

        public init(bmi: Double) {
            switch bmi {
            case ..<18.5: self = .underweight
            case ..<25: self = .healthy
            case ..<30: self = .overweight
            default: self = .obese
            }
        }
    }

    /// The categories do not apply to children and teenagers.
    public static let adultAge = 18

    public static func index(kilograms: Double, heightCm: Double) -> Double {
        guard heightCm > 0 else { return 0 }
        let meters = heightCm / 100
        return kilograms / (meters * meters)
    }

    public static func kilograms(bmi: Double, heightCm: Double) -> Double {
        bmi * heightCm * heightCm / 10_000
    }

    /// Weights with a BMI from 18.5 up to 25.
    public static func healthyRange(heightCm: Double) -> ClosedRange<Double> {
        kilograms(bmi: 18.5, heightCm: heightCm)...kilograms(bmi: 25, heightCm: heightCm)
    }
}
