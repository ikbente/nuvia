import SwiftUI

/// The combined meal, which can be edited, and below it what each stage answered.
struct HybridCard: View {
    @Binding var result: HybridResult

    private var names: [String] { result.suggestions.value?.map(\.name) ?? [] }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if result.meal != nil {
                MealEditor(
                    // Never force-unwrapped: a text field can still read this after a new analysis began.
                    meal: Binding(get: { result.meal ?? Meal() }, set: { result.meal = $0 }),
                    dishNames: names + [result.reading.value?.otherDish].compactMap { $0 }.filter { !$0.isEmpty && !names.contains($0) },
                    emptyText: result.reading.value?.content == .noFood ? "No food visible" : "No food identified")
                Divider()
            } else if result.duration != nil {
                Text("Nothing was combined, because Apple's model did not answer. SigLIP 2 alone cannot tell whether the photo shows a dish.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            StageView(title: "1. SigLIP 2", subtitle: "Five closest names", stage: result.suggestions) { suggestions in
                ForEach(Array(suggestions.enumerated()), id: \.offset) { suggestion in
                    HStack(alignment: .firstTextBaseline) {
                        Text("\(suggestion.offset + 1). \(suggestion.element.name)")
                        Spacer()
                        Text(suggestion.element.score, format: .number.precision(.fractionLength(3)))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Similarity")
                            .accessibilityValue(suggestion.element.score.formatted(.number.precision(.fractionLength(3))))
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("suggestion")
                }
                Text("The number is the similarity between photo and name. It only orders the names and is not a confidence.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .accessibilityIdentifier("stage-siglip")
            Divider()
            StageView(title: "2. Apple Foundation Models", subtitle: "Kind of photo and visible foods", stage: result.reading) { reading in
                fact("Photo", reading.content.title)
                if reading.content == .oneDish {
                    fact("Fitting name", reading.pick(from: names) ?? "None of the five")
                    if let other = reading.otherDish, !other.isEmpty { fact("Own name", other) }
                }
                if !reading.ingredients.isEmpty { fact("Ingredients", list(reading.ingredients)) }
                if !reading.separateFoods.isEmpty { fact("Separate foods", list(reading.separateFoods)) }
            }
            .accessibilityIdentifier("stage-apple")
        }
    }

    private func fact(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.footnote).foregroundStyle(.secondary)
            Text(value).textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
    }

    private func list(_ foods: [SeenFood]) -> String {
        foods.map { $0.isCertain ? $0.name : "\($0.name) (unsure)" }.joined(separator: ", ")
    }
}

private extension PhotoContent {
    var title: String {
        switch self {
        case .noFood: "No food"
        case .oneDish: "One dish"
        case .separateFoods: "Separate foods"
        }
    }
}

private struct StageView<Value, Content: View>: View {
    let title: String
    let subtitle: String
    let stage: Stage<Value>
    @ViewBuilder let content: (Value) -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.weight(.semibold))
                    Text(subtitle).font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                switch stage {
                case .waiting: Text("Waiting").font(.footnote).foregroundStyle(.secondary)
                case .running: ProgressView()
                case .done(_, let duration): DurationLabel(duration: duration)
                case .failed: EmptyView()
                }
            }
            switch stage {
            case .waiting, .running: EmptyView()
            case .done(let value, _): content(value).font(.subheadline)
            case .failed(let failure): FailureNotice(failure: failure)
            }
        }
        .accessibilityElement(children: .contain)
    }
}
