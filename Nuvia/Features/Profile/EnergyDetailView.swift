import NuviaCore
import SwiftData
import SwiftUI

/// The profile, the target worked out from it, and what the diary says about it.
struct EnergyDetailView: View {
    @Query private var profiles: [Profile]
    @Query private var goalRecords: [GoalRecord]
    @Query(sort: \WeightEntry.dayKey) private var weights: [WeightEntry]
    @AppStorage(SettingsKey.weightUnit) private var weightUnit = WeightUnit.regional
    @AppStorage(SettingsKey.heightUnit) private var heightUnit = HeightUnit.regional
    @State private var editing: ProfileQuestion?

    var body: some View {
        Group {
            if let body = profiles.first?.body, let weight = weights.last?.kilograms ?? body.startKilograms {
                Form {
                    about(body, weight)
                    let plan = EnergyPlan(profile: body, kilograms: weight, today: .today())
                    if let goals = goalRecords.goals(on: .today()), goals.calories != plan.recommendedCalories {
                        Section {
                        } footer: {
                            Text("Your current target is \(goals.calories.wholeNumber) kcal. Choose Edit to switch to the one below.")
                        }
                    }
                    PlanSections(profile: body, kilograms: weight)
                    RecordsSection(plan: plan)
                }
            } else {
                ContentUnavailableView {
                    Label("No profile yet", systemImage: "person.crop.circle")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .navigationTitle("Body and Target")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !profiles.isEmpty {
                ToolbarItem(placement: .primaryAction) {
                    Menu("Edit") {
                        Button("Goal and Pace", systemImage: "target") { editing = .objective }
                        Button("All Answers", systemImage: "list.bullet") { editing = .sex }
                    }
                }
            }
        }
        .sheet(item: $editing) { ProfileFlow(first: $0) }
    }

    private func about(_ profile: BodyProfile, _ weight: Double) -> some View {
        Section {
            LabeledContent("Age") { Text(profile.age(on: .today()), format: .number) }
            LabeledContent("Sex") { Text(profile.sex.title) }
            LabeledContent("Height") { Text(heightUnit.text(profile.heightCm)) }
            LabeledContent("Weight") { Text(weightUnit.text(weight)) }
            LabeledContent("Activity") { Text(profile.activity.title) }
            LabeledContent("Goal") { Text(profile.objective.title) }
            if profile.objective != .maintain {
                LabeledContent("Pace per week") { Text(weightUnit.rateText(profile.weeklyRate)) }
            }
            if let target = profile.targetKilograms {
                LabeledContent("Target weight") { Text(weightUnit.text(target)) }
            }
        }
    }
}

/// Maintenance measured from the last four weeks, or what is still needed to measure it.
private struct RecordsSection: View {
    let plan: EnergyPlan

    @Query private var entries: [DiaryEntry]
    @Query(sort: \WeightEntry.dayKey) private var weights: [WeightEntry]
    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional

    init(plan: EnergyPlan) {
        self.plan = plan
        let first = DayKey.today().adding(days: -28).rawValue
        _entries = Query(filter: #Predicate<DiaryEntry> { $0.dayKey >= first })
    }

    var body: some View {
        let status = AdaptiveEnergy.evaluate(
            totals: Statistics.dailyTotals(entries.map { (day: $0.day, facts: $0.facts) }),
            weights: weights.map(\.point), basal: plan.basal, today: .today())
        Section {
            switch status {
            case .collecting(let days, let neededDays, let weighIns, let neededWeighIns):
                LabeledContent("Days logged") { Text("\(min(days, neededDays)) of \(neededDays)") }
                LabeledContent("Weigh-ins") { Text("\(min(weighIns, neededWeighIns)) of \(neededWeighIns)") }
            case .implausible:
                Text("Your records do not fit together yet. This usually means that some food is missing from the diary.")
            case .ready(let result):
                LabeledContent("Average intake") { Text("\(result.averageIntake.wholeNumber) kcal") }
                LabeledContent("Weight trend per week") { Text(unit.signedText(result.weeklyChange)) }
                LabeledContent("Measured maintenance") { Text("\(result.maintenance.wholeNumber) kcal") }
                    .fontWeight(.medium)
            }
        } header: {
            Text("From your own records")
        } footer: {
            Text("With about four weeks of complete diary days and regular weigh-ins, Nuvia compares what you ate with how your weight moved. If the estimate is clearly off, it suggests a small correction. Nothing changes without your approval.")
        }
        .monospacedDigit()
    }
}
