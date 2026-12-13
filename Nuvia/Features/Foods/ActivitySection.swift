import NuviaCore
import SwiftData
import SwiftUI

/// Optional background information on a food's screen, folded away until it is opened. Absent
/// when the body weight or age is unknown, because any number would then be a guess.
struct ActivitySection: View {
    let calories: Double

    @AppStorage(SettingsKey.showsActivities) private var isShown = true
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.dayKey) private var weights: [WeightEntry]

    private var equivalents: [ActivityEquivalent] {
        guard isShown, let body = profiles.first?.body, let weight = weights.last?.kilograms ?? body.startKilograms
        else { return [] }
        return ActivityEquivalent.equivalents(calories: calories, kilograms: weight, age: body.age(on: .today()))
    }

    var body: some View {
        let equivalents = equivalents
        if !equivalents.isEmpty {
            Section {
                DisclosureGroup {
                    ForEach(equivalents, id: \.activity) { item in
                        LabeledContent {
                            Text("about \(item.minutes) min").monospacedDigit()
                        } label: {
                            Label(item.activity.title, systemImage: item.activity.symbol)
                        }
                    }
                    Text("What these activities use in total at your weight. A rough comparison for interest only: food does not need to be earned or made up for.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } label: {
                    Text("Activity equivalents")
                        .foregroundStyle(.secondary)
                }
            }
            .font(.subheadline)
        }
    }
}

extension ActivityEquivalent.Activity {
    var title: LocalizedStringKey {
        switch self {
        case .walking: "Walking, 5 km/h"
        case .cycling: "Easy cycling, 18 km/h"
        case .running: "Running, 8 km/h"
        }
    }

    var symbol: String {
        switch self {
        case .walking: "figure.walk"
        case .cycling: "bicycle"
        case .running: "figure.run"
        }
    }
}
