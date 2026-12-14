import SwiftUI

/// All methods with their state. An unavailable one can be selected to read why, but not used.
struct ModelPicker: View {
    @Binding var method: RecognitionMethod
    @Binding var language: PromptLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Model")
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 4) {
                ForEach(RecognitionMethod.allCases) { option in
                    ModelRow(method: option, isSelected: option == method) { method = option }
                }
            }
            if method.unavailable == nil, method.usesPrompt {
                Picker("Prompt language", selection: $language) {
                    ForEach(PromptLanguage.allCases) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
            }
        }
        .surface()
        .sensoryFeedback(.selection, trigger: method)
    }
}

private struct ModelRow: View {
    let method: RecognitionMethod
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        let unavailable = method.unavailable
        let isReady = unavailable == nil
        VStack(alignment: .leading, spacing: 12) {
            row(isReady: isReady)
            // Right below the choice, so the reason is never hidden further down.
            if isSelected, let unavailable {
                FailureNotice(failure: unavailable)
                    .accessibilityIdentifier("unavailable")
            }
        }
        .padding(10)
        .background(isSelected ? Color.brand.opacity(0.1) : .clear, in: .rect(cornerRadius: 14, style: .continuous))
    }

    private func row(isReady: Bool) -> some View {
        Button(action: select) {
            HStack(spacing: 12) {
                Image(systemName: method.symbol)
                    .font(.body.weight(.medium))
                    .foregroundStyle(isReady ? Color.brand : .secondary)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(method.title).font(.body.weight(.medium))
                    Text(method.summary)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(isReady ? "Ready" : "Unavailable")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(isReady ? Color.brand : .secondary)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.tertiary))
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("model-\(method.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
