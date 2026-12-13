import Foundation

/// Where the value of a habit comes from. Water and protein are already recorded elsewhere, so
/// those habits read them instead of asking twice.
public enum HabitSource: String, Codable, CaseIterable, Sendable {
    case manual, water, protein
}

/// One habit on one day.
public struct HabitProgress: Hashable, Sendable {
    public let value: Double
    public let target: Double

    public init(value: Double, target: Double) {
        self.value = value
        self.target = target
    }

    /// 0 to 1; more than the target does not count extra.
    public var fraction: Double { target > 0 ? min(max(value / target, 0), 1) : 0 }

    /// Small steps add up with rounding errors, which must not keep a habit open.
    public var isDone: Bool { target > 0 && value >= target - 1e-6 }
}

extension Collection where Element == HabitProgress {
    /// Share of the day's habits that is done, counting partial progress. Zero without habits.
    public var completion: Double { isEmpty ? 0 : map(\.fraction).reduce(0, +) / Double(count) }
}
