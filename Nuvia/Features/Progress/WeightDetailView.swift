import NuviaCore
import SwiftData
import SwiftUI

/// Goal, recent changes and BMI behind the weight chart.
struct WeightDetailView: View {
    let today: DayKey

    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.dayKey) private var weights: [WeightEntry]
    @State private var edits = false

    var body: some View {
        let trend = WeightTrendline(weights.map(\.point))
        let profile = profiles.first?.body
        List {
            if let latest = weights.last, let current = trend.current {
                goal(profile, trend: trend, current: current)
                changes(trend)
                bmi(profile, kilograms: latest.kilograms)
            }
            Section {
                NavigationLink("Weight history") { WeightHistoryView() }
            }
        }
        .monospacedDigit()
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .navigationTitle("Weight")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $edits) { ProfileFlow() }
    }

    @ViewBuilder
    private func goal(_ profile: BodyProfile?, trend: WeightTrendline, current: Double) -> some View {
        Section {
            if let target = profile?.targetKilograms {
                let progress = WeightGoalProgress(
                    start: profile?.startKilograms ?? current, current: current, target: target)
                WeightGoalBar(progress: progress, unit: unit)
                    .padding(.vertical, 6)
                LabeledContent("Start") { Text(unit.text(progress.start)) }
                LabeledContent("Current trend") { Text(unit.text(current)) }
                LabeledContent("Target weight") { Text(unit.text(target)) }
                if !progress.isReached { projection(trend, target) }
            }
            Button(profile == nil ? "Set a Target Weight" : "Edit Goal", systemImage: "target") { edits = true }
        } header: {
            Text("Goal")
        }
    }

    @ViewBuilder
    private func projection(_ trend: WeightTrendline, _ target: Double) -> some View {
        if let projection = trend.projection(to: target, today: today) {
            LabeledContent {
                Text(projection.day.noon(), format: .dateTime.day().month().year())
            } label: {
                Text("Estimated date")
                Text("At \(unit.fromKilograms(projection.weeklyRate).signedTwoDecimals) \(unit.symbol) a week, your pace over the last four weeks")
            }
        } else {
            Text("An estimated date appears after at least five weigh-ins over two weeks, when your weight is moving towards the target.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func changes(_ trend: WeightTrendline) -> some View {
        Section {
            ForEach([7, 30, 90], id: \.self) { days in
                LabeledContent {
                    if let change = trend.change(days: days, today: today) {
                        Text(unit.signedText(change))
                    } else {
                        Text("Not enough data").foregroundStyle(.tertiary)
                    }
                } label: {
                    Text("Last \(days) days")
                }
            }
        } header: {
            Text("Change")
        } footer: {
            Text("Measured on the trend, which smooths out daily swings from water, salt and meals.")
        }
    }

    @ViewBuilder
    private func bmi(_ profile: BodyProfile?, kilograms: Double) -> some View {
        if let profile {
            let value = BodyMass.index(kilograms: kilograms, heightCm: profile.heightCm)
            let range = BodyMass.healthyRange(heightCm: profile.heightCm)
            let isAdult = profile.age(on: today) >= BodyMass.adultAge
            Section {
                LabeledContent("BMI") { Text(value.oneDecimal).fontWeight(.semibold) }
                if isAdult {
                    BMIScale(value: value)
                        .padding(.vertical, 4)
                    LabeledContent("Category") { Text(BodyMass.Category(bmi: value).title) }
                    LabeledContent("Healthy range for your height") {
                        Text("\(unit.fromKilograms(range.lowerBound).oneDecimal)–\(unit.text(range.upperBound))")
                    }
                }
            } header: {
                Text("Body mass index")
            } footer: {
                if isAdult {
                    Text("BMI compares weight with height. It is a screening number, not a diagnosis: it cannot tell muscle from fat, ignores where fat sits, and fits athletes, older people and some ethnic groups less well.")
                } else {
                    Text("The adult categories do not apply under 18.")
                }
            }
        } else {
            Section("Body mass index") {
                Button("Add Your Height", systemImage: "ruler") { edits = true }
            }
        }
    }
}

/// Progress from the starting weight to the target.
struct WeightGoalBar: View {
    let progress: WeightGoalProgress
    let unit: WeightUnit

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Group {
                    if progress.isReached {
                        Text("Target reached")
                    } else if progress.remaining < 0 {
                        Text("\(unit.text(-progress.remaining)) to lose")
                    } else {
                        Text("\(unit.text(progress.remaining)) to gain")
                    }
                }
                .fontWeight(.medium)
                Spacer()
                Text(progress.fraction, format: .percent.precision(.fractionLength(0)))
                    .foregroundStyle(.secondary)
            }
            .font(.subheadline)
            .monospacedDigit()
            Capsule()
                .fill(Color.track)
                .frame(height: 8)
                .overlay(alignment: .leading) {
                    GeometryReader { proxy in
                        Capsule()
                            .fill(Color.brand)
                            .frame(width: proxy.size.width * progress.fraction)
                    }
                }
                .clipShape(.capsule)
        }
        .animation(reduceMotion ? nil : .smooth, value: progress)
        .accessibilityElement(children: .combine)
    }
}

/// Marks a BMI on the adult categories, from 15 to 40.
private struct BMIScale: View {
    let value: Double

    private static let bounds = 15.0...40.0

    private func length(_ category: BodyMass.Category) -> Double {
        switch category {
        case .underweight: 18.5 - 15
        case .healthy: 25 - 18.5
        case .overweight: 30 - 25
        case .obese: 40 - 30
        }
    }

    var body: some View {
        let current = BodyMass.Category(bmi: value)
        GeometryReader { proxy in
            let scale = (proxy.size.width - 6) / (Self.bounds.upperBound - Self.bounds.lowerBound)
            HStack(spacing: 2) {
                ForEach(BodyMass.Category.allCases, id: \.self) { category in
                    Capsule()
                        .fill(category == current ? Color.brand : Color.track)
                        .frame(width: length(category) * scale)
                }
            }
            .frame(height: 8)
            .overlay(alignment: .leading) {
                let clamped = min(max(value, Self.bounds.lowerBound), Self.bounds.upperBound)
                Circle()
                    .fill(Color.surface)
                    .stroke(Color.brand, lineWidth: 4)
                    .frame(width: 16, height: 16)
                    .offset(x: (clamped - Self.bounds.lowerBound) * scale - 5)
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: 20)
        .accessibilityHidden(true)
    }
}
