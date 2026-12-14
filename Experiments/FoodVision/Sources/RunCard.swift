import SwiftUI

/// What one method answered for the current photo, and how long it took.
struct RunCard: View {
    let run: Run

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(run.method.title).font(.headline)
                    if let language = run.language {
                        Text(language.rawValue).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                if case .success(let result) = run.outcome {
                    Text(result.duration.formatted(.units(allowed: [.seconds], width: .narrow, fractionalPart: .show(length: 1))))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .foregroundStyle(Color.brand)
                        .accessibilityLabel("Response time")
                        .accessibilityValue(result.duration.formatted(.units(allowed: [.seconds], width: .wide, fractionalPart: .show(length: 1))))
                }
            }
            switch run.outcome {
            case .success(let result):
                if result.foods.isEmpty {
                    Text("No food identified").foregroundStyle(.secondary)
                }
                // By position: a repeated name is part of what is being tested.
                ForEach(Array(result.foods.enumerated()), id: \.offset) { food in
                    Text(run.method.ranks ? "\(food.offset + 1). \(food.element)" : food.element)
                        .textSelection(.enabled)
                        .accessibilityIdentifier("food")
                    if food.offset < result.foods.count - 1 { Divider() }
                }
                if run.method.ranks {
                    Text("The closest names in Nuvia's food list. There are always five, even without food in the photo.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            case .failure(let failure):
                FailureNotice(failure: failure)
            }
        }
        .surface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("run-\(run.id)")
    }
}
