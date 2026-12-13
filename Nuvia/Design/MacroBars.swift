import NuviaCore
import SwiftUI

/// Protein, carbs and fat against their targets, if any. Stacks vertically at large text sizes.
struct MacroBars: View {
    let facts: NutritionFacts
    let goals: DailyGoals?

    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
            : AnyLayout(HStackLayout(alignment: .top, spacing: 16))
        layout {
            ForEach(Macro.allCases) { macro in
                MacroBar(
                    macro: macro,
                    progress: GoalProgress(
                        consumed: macro.grams(in: facts), target: goals.map { macro.grams(in: $0.facts) } ?? 0))
            }
        }
    }
}

private struct MacroBar: View {
    let macro: Macro
    let progress: GoalProgress

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(macro.title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(progress.consumed.wholeNumber)
                    .font(.headline)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: progress.consumed))
                Group {
                    if progress.target > 0 { Text("/ \(progress.target.wholeNumber) g") } else { Text("g") }
                }
                .font(.footnote)
                .foregroundStyle(.secondary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            Capsule()
                .fill(Color.track)
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(macro.color)
                            .frame(width: proxy.size.width * min(max(progress.fraction, 0), 1))
                    }
                }
                .clipShape(.capsule)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .animation(reduceMotion ? nil : .smooth, value: progress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(macro.title))
        .accessibilityValue(
            progress.target > 0
                ? Text("\(progress.consumed.wholeNumber) of \(progress.target.wholeNumber) grams")
                : Text("\(progress.consumed.wholeNumber) grams"))
    }
}
