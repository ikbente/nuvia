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
        .sheet(isPresented: $edits) { ProfileFlow(first: .objective) }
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
                if !progress.isReached {
                    if let profile { chosenPace(profile, current: current, target: target) }
                    projection(trend, target)
                }
            }
            Button(profile == nil ? "Set a Target Weight" : "Edit Goal", systemImage: "target") { edits = true }
        } header: {
            Text("Goal")
        }
    }

    /// In theory, beside the date that follows from the real weigh-ins.
    @ViewBuilder
    private func chosenPace(_ profile: BodyProfile, current: Double, target: Double) -> some View {
        if let duration = GoalDuration(from: current, to: target, weeklyRate: profile.weeklyRate) {
            LabeledContent {
                DurationLabel(duration: duration, alignment: .leading)
            } label: {
                Text("At your chosen pace")
                Text("\(unit.rateText(profile.weeklyRate)) a week, an estimate")
            }
            if profile.objective == .lose {
                LabeledContent("Pace") { ZoneBadge(zone: PaceZone(rate: profile.weeklyRate)) }
            }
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
                if isAdult {
                    let category = BodyMass.Category(bmi: value)
                    VStack(alignment: .leading, spacing: 14) {
                        HStack(alignment: .center) {
                            Text(value.oneDecimal)
                                .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                            Spacer(minLength: 12)
                            HStack(spacing: 7) {
                                Circle().fill(category.color).frame(width: 10, height: 10)
                                Text(category.title).font(.subheadline.weight(.semibold))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(category.color.opacity(0.16), in: .capsule)
                        }
                        .accessibilityElement(children: .combine)
                        BMIScale(value: value)
                    }
                    .padding(.vertical, 6)
                    LabeledContent("Healthy range for your height") {
                        Text("\(unit.fromKilograms(range.lowerBound).oneDecimal)–\(unit.text(range.upperBound))")
                    }
                    DisclosureGroup("All categories") {
                        ForEach(BodyMass.Category.allCases, id: \.self) { item in
                            LabeledContent {
                                Text(item.rangeText)
                            } label: {
                                HStack(spacing: 9) {
                                    Circle().fill(item.color).frame(width: 10, height: 10)
                                    Text(item.title)
                                }
                            }
                            .fontWeight(item == category ? .semibold : .regular)
                        }
                    }
                } else {
                    LabeledContent("BMI") { Text(value.oneDecimal).fontWeight(.semibold) }
                }
            } header: {
                Text("Body mass index")
            } footer: {
                if profile.age(on: today) >= BodyMass.olderAge {
                    Text("From about 65, a somewhat higher BMI is common and often harmless, so these categories say less. BMI is a screening number, not a diagnosis or a complete picture of your health.")
                } else if isAdult {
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
            ProgressBar(fraction: progress.fraction, color: .brand, height: 8)
        }
        .animation(reduceMotion ? nil : .smooth, value: progress)
        .accessibilityElement(children: .combine)
    }
}

/// Marks a BMI on the adult categories, from 15 to 45, with the limits written below.
private struct BMIScale: View {
    let value: Double

    private static let bounds = 15.0...45.0

    private func length(_ category: BodyMass.Category) -> Double {
        let start = category.lowerBound ?? Self.bounds.lowerBound
        let end = BodyMass.Category.allCases.compactMap(\.lowerBound).first { $0 > start } ?? Self.bounds.upperBound
        return end - start
    }

    var body: some View {
        let current = BodyMass.Category(bmi: value)
        let gap = 2.0
        GeometryReader { proxy in
            let gaps = gap * Double(BodyMass.Category.allCases.count - 1)
            let scale = (proxy.size.width - gaps) / (Self.bounds.upperBound - Self.bounds.lowerBound)
            let place = { (bmi: Double) -> Double in
                let inside = min(max(bmi, Self.bounds.lowerBound), Self.bounds.upperBound)
                let passed = BodyMass.Category.allCases.count { ($0.lowerBound ?? 0) > 0 && ($0.lowerBound ?? 0) <= inside }
                return (inside - Self.bounds.lowerBound) * scale + Double(passed) * gap
            }
            ZStack(alignment: .topLeading) {
                HStack(spacing: gap) {
                    ForEach(BodyMass.Category.allCases, id: \.self) { category in
                        UnevenRoundedRectangle(
                            topLeadingRadius: category == .underweight ? 6 : 1.5,
                            bottomLeadingRadius: category == .underweight ? 6 : 1.5,
                            bottomTrailingRadius: category == .obesityThree ? 6 : 1.5,
                            topTrailingRadius: category == .obesityThree ? 6 : 1.5)
                            .fill(category.color.opacity(category == current ? 1 : 0.4))
                            .frame(width: length(category) * scale)
                    }
                }
                .frame(height: 12)
                .offset(y: 5)
                Circle()
                    .fill(Color.surface)
                    .stroke(.primary, lineWidth: 3)
                    .frame(width: 18, height: 18)
                    .position(x: min(max(place(value), 9), proxy.size.width - 9), y: 11)
                ForEach(BodyMass.Category.allCases.compactMap(\.lowerBound), id: \.self) { limit in
                    Text(limit.upToOneDecimal)
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .fixedSize()
                        .position(x: place(limit), y: 33)
                }
            }
        }
        .frame(height: 42)
        // The number and category above say the same in words.
        .accessibilityHidden(true)
    }
}
