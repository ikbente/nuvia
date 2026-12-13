import Charts
import NuviaCore
import SwiftData
import SwiftUI

struct WeightTrend: View {
    let range: TrendRange
    let today: DayKey

    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional
    @Query(sort: \WeightEntry.dayKey) private var weights: [WeightEntry]
    @Query private var profiles: [Profile]
    @State private var showsForm = false
    @State private var touchedDate: Date?

    var body: some View {
        let first = range.start(endingOn: today).rawValue
        let visible = weights.filter { $0.dayKey >= first && $0.dayKey <= today.rawValue }
        // Smoothed over the whole history, so the line does not restart when the period changes.
        let trend = WeightTrendline(weights.map(\.point))

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                header(visible)
                Spacer()
                Button("Add Weight", systemImage: "plus") { showsForm = true }
                    .labelStyle(.iconOnly)
                    .buttonStyle(.bordered)
                    .buttonBorderShape(.circle)
            }
            if weights.isEmpty {
                Text("Add your weight to see how it changes over time.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            } else {
                if visible.isEmpty {
                    Text("No weight recorded in this period.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                } else {
                    chart(visible, trend: trend.points.filter { $0.day.rawValue >= first && $0.day <= today })
                    if visible.count > 1 {
                        Text("Bold: trend. Thin: single weigh-ins, which vary with water and meals.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if let target = profiles.first?.targetKilograms, let current = trend.current {
                    WeightGoalBar(
                        progress: WeightGoalProgress(
                            start: profiles.first?.startKilograms ?? current, current: current, target: target),
                        unit: unit)
                }
                Divider()
                NavigationLink {
                    WeightDetailView(today: today)
                } label: {
                    HStack {
                        Text("Goal, BMI and history")
                        Spacer()
                        Image(systemName: "chevron.forward")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(.tertiary)
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .surface()
        .sheet(isPresented: $showsForm) { WeightForm(previous: weights.last) }
    }

    private func touched(_ visible: [WeightEntry]) -> WeightEntry? {
        guard let touchedDate else { return nil }
        return visible.min {
            abs($0.day.noon().timeIntervalSince(touchedDate)) < abs($1.day.noon().timeIntervalSince(touchedDate))
        }
    }

    private func header(_ visible: [WeightEntry]) -> some View {
        let selected = touched(visible)
        return VStack(alignment: .leading, spacing: 2) {
            Group {
                if let selected {
                    Text(selected.day.noon(), format: .dateTime.weekday().day().month())
                } else {
                    Text("Weight")
                }
            }
            .font(.subheadline)
            .foregroundStyle(.secondary)
            if let shown = selected ?? weights.last {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(unit.fromKilograms(shown.kilograms).oneDecimal)
                        .font(.system(.title, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                    Text(unit.symbol).foregroundStyle(.secondary)
                }
            }
            if let start = visible.first, let end = visible.last, start !== end {
                let change = unit.fromKilograms(end.kilograms) - unit.fromKilograms(start.kilograms)
                Text("\(change.signedOneDecimal) \(unit.symbol) since \(start.day.noon(), format: .dateTime.day().month())")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private func chart(_ visible: [WeightEntry], trend: [WeightPoint]) -> some View {
        let values = (visible.map(\.kilograms) + trend.map(\.kilograms)).map(unit.fromKilograms)
        // Body weight never starts at zero; a tight scale with a margin keeps changes readable.
        let low = (values.min() ?? 0) - 1, high = (values.max() ?? 0) + 1
        let selected = touched(visible)
        return Chart {
            ForEach(visible) { entry in
                LineMark(
                    x: .value("Date", entry.day.noon()),
                    y: .value("Weight", unit.fromKilograms(entry.kilograms)),
                    series: .value("Series", "Weigh-ins"))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Color.brand.opacity(0.4))
            }
            ForEach(trend, id: \.day) { point in
                LineMark(
                    x: .value("Date", point.day.noon()),
                    y: .value("Weight", unit.fromKilograms(point.kilograms)),
                    series: .value("Series", "Trend"))
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    .foregroundStyle(Color.brand)
            }
            if let target = profiles.first?.targetKilograms.map(unit.fromKilograms), (low...high).contains(target) {
                RuleMark(y: .value("Target", target))
                    .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .foregroundStyle(Color.secondary)
            }
            if let marked = selected ?? visible.last {
                if selected != nil {
                    RuleMark(x: .value("Date", marked.day.noon()))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .foregroundStyle(Color.track)
                }
                PointMark(
                    x: .value("Date", marked.day.noon()),
                    y: .value("Weight", unit.fromKilograms(marked.kilograms)))
                    .symbol {
                        Circle()
                            .fill(Color.brand)
                            .stroke(Color.surface, lineWidth: 2)
                            .frame(width: 12, height: 12)
                    }
            }
        }
        .chartXScale(domain: range.dates(endingOn: today))
        .chartYScale(domain: low...high)
        .trendAxis(range, today: today)
        .chartYAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 0.5))
                AxisValueLabel()
            }
        }
        .chartXSelection(value: $touchedDate)
        .frame(height: 170)
    }
}
