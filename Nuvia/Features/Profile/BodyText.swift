import NuviaCore
import SwiftUI

extension Sex {
    var title: LocalizedStringKey {
        switch self {
        case .female: "Female"
        case .male: "Male"
        }
    }
}

extension ActivityLevel {
    var title: LocalizedStringKey {
        switch self {
        case .sedentary: "Sedentary"
        case .light: "Lightly active"
        case .moderate: "Moderately active"
        case .active: "Very active"
        case .veryActive: "Extremely active"
        }
    }

    var explanation: LocalizedStringKey {
        switch self {
        case .sedentary: "Mostly sitting, little or no exercise"
        case .light: "Light exercise or long walks 1–3 days a week"
        case .moderate: "Moderate exercise 3–5 days a week"
        case .active: "Hard exercise 6–7 days a week"
        case .veryActive: "Physical job or training twice a day"
        }
    }
}

extension WeightObjective {
    var title: LocalizedStringKey {
        switch self {
        case .lose: "Lose weight"
        case .maintain: "Maintain weight"
        case .gain: "Gain weight"
        }
    }

    var symbol: String {
        switch self {
        case .lose: "arrow.down.right"
        case .maintain: "equal"
        case .gain: "arrow.up.right"
        }
    }
}

extension BodyMass.Category {
    var title: LocalizedStringKey {
        switch self {
        case .underweight: "Underweight"
        case .healthy: "Healthy weight"
        case .overweight: "Overweight"
        case .obesityOne: "Obesity, class 1"
        case .obesityTwo: "Obesity, class 2"
        case .obesityThree: "Obesity, class 3"
        }
    }

    /// Blue, green, orange and reds, whatever the theme. The category is always written out too.
    var color: Color {
        switch self {
        case .underweight: Color(light: 0x3B7DD8, dark: 0x6FA8F2)
        case .healthy: Color(light: 0x2F9E5B, dark: 0x5CC486)
        case .overweight: Color(light: 0xDD8210, dark: 0xF2A444)
        case .obesityOne: Color(light: 0xDB5A4F, dark: 0xF08077)
        case .obesityTwo: Color(light: 0xC23B34, dark: 0xDE5A52)
        case .obesityThree: Color(light: 0x93231F, dark: 0xB84139)
        }
    }

    /// "18.5–24.9"
    var rangeText: String {
        let next = Self.allCases.first { ($0.lowerBound ?? 0) > (lowerBound ?? 0) }?.lowerBound
        switch (lowerBound, next) {
        case (nil, let end?): return String.app("below \(end.upToOneDecimal)")
        case (let start?, let end?): return "\(start.upToOneDecimal)–\((end - 0.1).oneDecimal)"
        case (let start?, nil): return String.app("\(start.upToOneDecimal) and above")
        case (nil, nil): return ""
        }
    }
}

extension EnergyPlan.Limit {
    var explanation: LocalizedStringKey {
        switch self {
        case .minor:
            "Under 18, Nuvia only suggests maintenance calories. Talk to a doctor before trying to change your weight."
        case .underweight:
            "Your weight is below the healthy range for your height, so Nuvia does not suggest a deficit."
        case .targetTooLow:
            "Your target weight is below the healthy range for your height (BMI 18.5). Consider a higher target."
        case .targetReached:
            "You have reached your target weight, so this is your maintenance intake."
        case .rateTooFast:
            "Your chosen pace is more than 1% of your body weight a week. Losing faster costs muscle and is hard to keep up, so the pace was reduced."
        case .deficitTooLarge:
            "Your chosen pace would need more than 25% below maintenance. The target uses a smaller deficit that is easier to sustain."
        case .minimumIntake:
            "Your chosen pace would mean eating too little to cover your needs. The target stops at the lowest intake Nuvia suggests."
        }
    }
}

extension WeightUnit {
    /// "81.4 kg"
    func text(_ kilograms: Double) -> String { "\(fromKilograms(kilograms).oneDecimal) \(symbol)" }
    /// "−0.5 kg"
    func signedText(_ kilograms: Double) -> String { "\(fromKilograms(kilograms).signedOneDecimal) \(symbol)" }

    /// "0.5 kg", with enough digits for small weekly changes.
    func rateText(_ kilograms: Double) -> String { "\(fromKilograms(kilograms).upToTwoDecimals) \(symbol)" }

    /// The unit used where the phone is set up, until one is chosen.
    static var regional: WeightUnit { Locale.current.measurementSystem == .us ? .pounds : .kilograms }
}

extension HeightUnit {
    func text(_ centimeters: Double) -> String {
        switch self {
        case .centimeters: return "\(centimeters.wholeNumber) cm"
        case .feet:
            let parts = Self.feetAndInches(centimeters)
            return String.app("\(parts.feet) ft \(parts.inches) in")
        }
    }

    static var regional: HeightUnit { Locale.current.measurementSystem == .us ? .feet : .centimeters }
}
