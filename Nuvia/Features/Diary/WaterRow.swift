import NuviaCore
import SwiftData
import SwiftUI

/// Water for the day, one serving at a time. In the diary only when switched on, and always in
/// the Add menu, where adding some switches it on.
struct WaterRow: View {
    let day: DayKey

    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.waterGoal) private var goal = SettingsDefault.waterGoal
    @AppStorage(SettingsKey.waterServing) private var serving = SettingsDefault.waterServing
    @AppStorage(SettingsKey.showsWater) private var showsWater = false
    @Query private var days: [WaterDay]
    @State private var errorMessage: String?

    init(day: DayKey) {
        self.day = day
        let key = day.rawValue
        _days = Query(filter: #Predicate<WaterDay> { $0.dayKey == key })
    }

    private var amount: Double { days.first?.milliliters ?? 0 }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: amount >= goal ? "drop.fill" : "drop")
                .font(.title3)
                .foregroundStyle(.tint)
                .frame(width: 30)
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 2) {
                Text("Water")
                    .font(.body.weight(.medium))
                Text("\((amount / 1_000).upToTwoDecimals) of \((goal / 1_000).upToTwoDecimals) L")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .contentTransition(.numericText(value: amount))
                ProgressBar(fraction: goal > 0 ? amount / goal : 0, color: .brand, height: 4)
                    .padding(.top, 4)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            button("Remove \(serving.wholeNumber) ml", "minus.circle.fill", -serving).disabled(amount == 0)
            button("Add \(serving.wholeNumber) ml", "plus.circle.fill", serving)
                .accessibilityIdentifier("add-water")
        }
        .padding(.leading, 16)
        .padding(.trailing, 4)
        .padding(.vertical, 10)
        .background(Color.surface, in: .rect(cornerRadius: Metrics.cornerRadius, style: .continuous))
        .sensoryFeedback(.impact(weight: .light), trigger: amount)
        .errorAlert($errorMessage)
    }

    private func button(_ title: LocalizedStringKey, _ symbol: String, _ milliliters: Double) -> some View {
        Button {
            withAnimation(.snappy) {
                do {
                    try context.addWater(milliliters, on: day)
                    if milliliters > 0 { showsWater = true }
                } catch {
                    errorMessage = error.localizedDescription
                }
            }
        } label: {
            Image(systemName: symbol)
                .symbolRenderingMode(.hierarchical)
                .font(.title2)
                .frame(width: 44, height: 44)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(title))
    }
}
