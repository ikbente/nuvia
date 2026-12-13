import SwiftUI

/// Decimal text field bound to a number. Accepts "," or "." and shows zero as empty.
struct DecimalField: View {
    let title: LocalizedStringKey
    @Binding var value: Double
    var alignment = TextAlignment.trailing

    @State private var text = ""

    var body: some View {
        TextField(title, text: $text, prompt: Text(verbatim: "0"))
            .labelsHidden()
            .accessibilityLabel(Text(title))
            .keyboardType(.decimalPad)
            .multilineTextAlignment(alignment)
            .monospacedDigit()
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
        guard let value = Double(normalized), value.isFinite, value >= 0 else { return nil }
        return value
    }
}

/// A form row with a title, a decimal field and a unit. Tapping anywhere starts editing.
struct NumberRow: View {
    let title: LocalizedStringKey
    let unit: String
    @Binding var value: Double

    @FocusState private var isFocused: Bool

    var body: some View {
        LabeledContent {
            HStack(spacing: 6) {
                DecimalField(title: title, value: $value)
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
    }
}

extension View {
    /// Selects the whole value when any number field starts editing, so typing replaces it.
    /// Attach once, at the root.
    func selectsNumbersOnEdit() -> some View {
        onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
            guard let field = note.object as? UITextField, field.keyboardType == .decimalPad else { return }
            Task { @MainActor in field.selectAll(nil) }
        }
    }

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

    /// Form styling shared by all editing screens. Scrolling closes the number pad.
    func editorForm() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Color.page)
            .scrollDismissesKeyboard(.interactively)
    }
}

/// The main action of a screen, pinned above the bottom edge or keyboard.
struct PrimaryButton: View {
    let title: Text
    let action: () -> Void

    init(title: LocalizedStringKey, action: @escaping () -> Void) {
        self.title = Text(title)
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            title
                .font(.headline)
                .foregroundStyle(Color.onBrand)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
        }
        .buttonStyle(.glassProminent)
        .controlSize(.large)
        .accessibilityIdentifier("primaryAction")
        .padding(.horizontal, Metrics.pagePadding)
        .padding(.bottom, 8)
    }
}
