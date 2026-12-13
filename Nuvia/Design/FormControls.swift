import SwiftUI

/// A titled decimal field with a trailing unit. Accepts the locale's decimal separator.
struct NumberRow: View {
    let title: LocalizedStringKey
    let unit: String
    @Binding var value: Double

    @FocusState private var isFocused: Bool
    @State private var text = ""

    var body: some View {
        LabeledContent {
            HStack(spacing: 6) {
                TextField(title, text: $text, prompt: Text(verbatim: "0"))
                    .labelsHidden()
                    .keyboardType(.decimalPad)
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .focused($isFocused)
                Text(unit)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 30, alignment: .leading)
            }
        } label: {
            Text(title)
        }
        .contentShape(.rect)
        .onTapGesture { isFocused = true }
        .onAppear { text = Self.format(value) }
        .onChange(of: text) { _, newText in
            let parsed = Self.parse(newText) ?? 0
            if parsed != value { value = parsed }
        }
        .onChange(of: value) { _, newValue in
            // Reformat only for outside changes, never while the user is typing.
            if (Self.parse(text) ?? 0) != newValue { text = Self.format(newValue) }
        }
    }

    static func format(_ value: Double) -> String {
        value == 0 ? "" : value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never))
    }

    static func parse(_ text: String) -> Double? {
        let normalized = text.replacing(",", with: ".").trimmingCharacters(in: .whitespaces)
        guard !normalized.isEmpty, let value = Double(normalized), value.isFinite, value >= 0 else { return nil }
        return value
    }
}

extension View {
    /// Presents `message` as an alert while it is non-nil.
    func errorAlert(_ message: Binding<String?>) -> some View {
        alert(
            "Something went wrong",
            isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } }),
            presenting: message.wrappedValue
        ) { _ in
            Button("OK", role: .cancel) {}
        } message: { Text($0) }
    }
}
