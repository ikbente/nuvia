import NuviaCore
import SwiftUI

/// The one dominant element of the diary: calories left, inside a progress ring. Without a target it
/// shows what was eaten.
struct CalorieRing: View {
    let progress: GoalProgress

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize = 46.0

    private let lineWidth: CGFloat = 15
    private var hasTarget: Bool { progress.target > 0 }

    var body: some View {
        ZStack {
            Circle()
                .stroke(Color.track, lineWidth: lineWidth)
            arc(min(shown, 1), color: .brand)
            // A second lap marks the amount past the target without alarm colours.
            if shown > 1 {
                arc(min(shown - 1, 1), color: .brandDeep)
            }
            VStack(spacing: 2) {
                Text((hasTarget ? abs(progress.remaining) : progress.consumed).wholeNumber)
                    .font(.system(size: min(numberSize, 62), weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: progress.remaining))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(!hasTarget ? "kcal eaten" : progress.isOver ? "kcal over" : "kcal left")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .padding(lineWidth * 1.8)
        }
        .padding(lineWidth / 2)
        .aspectRatio(1, contentMode: .fit)
        .onAppear { show(progress.fraction) }
        .onChange(of: progress.fraction) { _, fraction in show(fraction) }
        .animation(reduceMotion ? nil : .smooth, value: progress)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Calories")
        .accessibilityValue(accessibilityValue)
    }

    private func arc(_ fraction: Double, color: Color) -> some View {
        Circle()
            .trim(from: 0, to: fraction)
            .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .opacity(fraction > 0.001 ? 1 : 0)
    }

    private func show(_ fraction: Double) {
        withAnimation(reduceMotion ? nil : .smooth(duration: 0.8)) { shown = fraction }
    }

    private var accessibilityValue: Text {
        let consumed = progress.consumed.wholeNumber
        let target = progress.target.wholeNumber
        let remaining = abs(progress.remaining).wholeNumber
        guard hasTarget else { return Text("\(consumed) kilocalories eaten") }
        return progress.isOver
            ? Text("\(consumed) of \(target) kilocalories, \(remaining) over")
            : Text("\(consumed) of \(target) kilocalories, \(remaining) left")
    }
}
