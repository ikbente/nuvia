import Foundation

public enum Meal: String, Codable, CaseIterable, Identifiable, Sendable {
    case breakfast, lunch, dinner, snacks

    public var id: String { rawValue }

    /// The meal someone is most likely logging at a given hour (0–23).
    public static func suggested(forHour hour: Int) -> Meal {
        switch hour {
        case 4..<11: .breakfast
        case 11..<15: .lunch
        case 17..<22: .dinner
        default: .snacks
        }
    }
}
