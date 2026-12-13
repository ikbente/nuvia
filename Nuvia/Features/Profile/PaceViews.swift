import NuviaCore
import SwiftUI

extension PaceZone {
    var title: LocalizedStringKey {
        switch self {
        case .moderate: "Moderate"
        case .demanding: "Demanding"
        case .aggressive: "Aggressive"
        }
    }

    var symbol: String {
        switch self {
        case .moderate: "checkmark.circle.fill"
        case .demanding: "exclamationmark.circle.fill"
        case .aggressive: "exclamationmark.triangle.fill"
        }
    }

    /// Green, orange and red, as in the BMI scale. The zone is always written out too.
    var color: Color {
        switch self {
        case .moderate: BodyMass.Category.healthy.color
        case .demanding: BodyMass.Category.overweight.color
        case .aggressive: BodyMass.Category.obesityTwo.color
        }
    }

    var explanation: LocalizedStringKey {
        switch self {
        case .moderate:
            "A moderate pace that is usually easier to keep up."
        case .demanding:
            "A more demanding pace. It means eating noticeably less every day, is harder to keep up and does not suit everyone."
        case .aggressive:
            "An aggressive pace that may be unsafe. Nuvia does not recommend it: the numbers are only the result of the calculation. Talk to a doctor before trying to lose weight this fast."
        }
    }
}

extension EnergyPlan {
    /// The result for the chosen pace. A pace can ask for more energy than someone uses.
    var resultText: String {
        calories > 0 ? String.app("\(calories.wholeNumber) kcal a day") : String.app("Not possible by eating less")
    }

    func explanation(of concern: Concern) -> LocalizedStringKey {
        switch concern {
        case .unreachable:
            "This pace needs a larger deficit than all the energy you use in a day, so it cannot be reached by eating less."
        case .medicalSupervision:
            "The result is below 800 kcal a day. Diets this low are only used under medical supervision."
        case .belowMinimum:
            "The result is below the lowest intake Nuvia suggests for you, \(minimum.wholeNumber) kcal a day. With less, it is hard to get enough nutrients."
        case .fastForBodyWeight:
            "This is more than 1% of your body weight a week. Losing this fast usually costs muscle as well."
        }
    }
}

extension GoalDuration {
    /// "Approximately 20 weeks"
    var weeksText: String {
        let count = Int(weeks.rounded())
        return count < 1 ? String.app("Less than a week") : String.app("Approximately \(count) weeks")
    }

    /// "Around 4.6 months"; nil while weeks say enough.
    var monthsText: String? {
        guard months >= 1.05 else { return nil }
        return months < 24
            ? String.app("Around \(months.upToOneDecimal) months") : String.app("Around \((months / 12).upToOneDecimal) years")
    }
}

/// Colour, symbol and word for a pace.
struct ZoneBadge: View {
    let zone: PaceZone

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: zone.symbol).foregroundStyle(zone.color).accessibilityHidden(true)
            Text(zone.title).foregroundStyle(Color.primary)
        }
        .font(.footnote.weight(.semibold))
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(zone.color.opacity(0.16), in: .capsule)
        .fixedSize()
    }
}

/// What speaks against a pace, and what to choose instead. Only describes: the choice stays.
struct PaceNotice: View {
    let plan: EnergyPlan
    /// A moderate pace without concerns, suggested beside an aggressive one.
    let moderateRate: Double?

    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional

    var body: some View {
        if let zone = plan.zone {
            VStack(alignment: .leading, spacing: 12) {
                if zone != .moderate || plan.concerns.isEmpty {
                    note(zone.symbol, zone.color, Text(zone.explanation))
                }
                ForEach(plan.concerns, id: \.self) { concern in
                    note("exclamationmark.triangle.fill", PaceZone.aggressive.color, Text(plan.explanation(of: concern)))
                }
                if let alternative = plan.alternative {
                    note(
                        "checkmark.shield.fill", PaceZone.moderate.color,
                        alternative.weeklyRate < 0.05
                            ? Text("Safer for you: \(alternative.calories.wholeNumber) kcal a day, which keeps your weight.")
                            : Text("Safer for you: \(alternative.calories.wholeNumber) kcal a day, about \(unit.rateText(alternative.weeklyRate)) a week."))
                }
                if zone == .aggressive || !plan.concerns.isEmpty, let moderateRate, moderateRate < plan.rate {
                    note(
                        "leaf.fill", PaceZone.moderate.color,
                        Text("\(unit.rateText(moderateRate)) a week is a more moderate choice for you."))
                }
            }
            .font(.subheadline)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func note(_ symbol: String, _ color: Color, _ text: Text) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .frame(width: 22)
                .accessibilityHidden(true)
            text.fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// How long the change takes at a steady pace.
struct DurationLabel: View {
    let duration: GoalDuration
    /// Leading where the value stands below its label.
    var alignment = HorizontalAlignment.trailing

    var body: some View {
        VStack(alignment: alignment, spacing: 2) {
            Text(duration.weeksText)
            if let months = duration.monthsText {
                Text(months).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .multilineTextAlignment(alignment == .trailing ? .trailing : .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The free choice of a pace: a slider for the range, buttons for exact steps.
struct CustomPaceControl: View {
    @Binding var rate: Double
    let zone: PaceZone

    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional

    private var step: Int { CustomPace.step(for: rate) }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                button("Slower", "minus.circle.fill", step - 1)
                Spacer()
                Text("\(unit.rateText(rate)) a week")
                    .font(.system(.title, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: rate))
                    .minimumScaleFactor(0.7)
                    .lineLimit(1)
                    .accessibilityHidden(true)
                Spacer()
                button("Faster", "plus.circle.fill", step + 1)
            }
            // Rounded here and not by the slider, which would draw a mark for each of the 49 steps.
            Slider(
                value: Binding(get: { Double(step) }, set: { set(Int($0.rounded())) }),
                in: Double(CustomPace.steps.lowerBound)...Double(CustomPace.steps.upperBound)
            ) {
                Text("Pace")
            } minimumValueLabel: {
                Text(unit.rateText(CustomPace.rates.lowerBound)).font(.caption).foregroundStyle(.secondary)
            } maximumValueLabel: {
                Text(unit.rateText(CustomPace.rates.upperBound)).font(.caption).foregroundStyle(.secondary)
            }
            .tint(zone.color)
            .accessibilityValue(Text("\(unit.rateText(rate)) a week"))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: set(step + 1)
                case .decrement: set(step - 1)
                @unknown default: break
                }
            }
            .accessibilityIdentifier("pace-slider")
        }
        .sensoryFeedback(.selection, trigger: step)
    }

    private func set(_ new: Int) {
        let value = CustomPace.rate(step: min(max(new, CustomPace.steps.lowerBound), CustomPace.steps.upperBound))
        if value != rate { rate = value }
    }

    private func button(_ title: LocalizedStringKey, _ symbol: String, _ new: Int) -> some View {
        Button { withAnimation(.snappy) { set(new) } } label: {
            Image(systemName: symbol)
                .symbolRenderingMode(.hierarchical)
                .font(.title)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .buttonRepeatBehavior(.enabled)
        .disabled(!CustomPace.steps.contains(new))
        .accessibilityLabel(Text(title))
    }
}
