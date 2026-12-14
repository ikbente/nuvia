import SwiftUI

/// What one method answered for the current photo, and how long it took.
struct RunCard: View {
    @Binding var run: Run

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
                if let duration { DurationLabel(duration: duration) }
            }
            switch run.answer {
            case .foods(let result):
                foods(result.foods)
            case .failed(let failure):
                FailureNotice(failure: failure)
            case .hybrid(let result):
                HybridCard(result: Binding(
                    get: { if case .hybrid(let current) = run.answer { current } else { result } },
                    set: { run.answer = .hybrid($0) }))
            }
        }
        .surface()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("run-\(run.id)")
    }

    private var duration: Duration? {
        switch run.answer {
        case .foods(let result): result.duration
        case .hybrid(let result): result.duration
        case .failed: nil
        }
    }

    @ViewBuilder
    private func foods(_ foods: [String]) -> some View {
        if foods.isEmpty {
            Text("No food identified").foregroundStyle(.secondary)
        }
        // By position: a repeated name is part of what is being tested.
        ForEach(Array(foods.enumerated()), id: \.offset) { food in
            Text(run.method.ranks ? "\(food.offset + 1). \(food.element)" : food.element)
                .textSelection(.enabled)
                .accessibilityIdentifier("food")
            if food.offset < foods.count - 1 { Divider() }
        }
        if run.method.ranks {
            Text("The closest names in Nuvia's food list. There are always five, even without food in the photo.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }
}
