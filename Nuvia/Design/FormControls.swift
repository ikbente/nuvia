import NuviaCore
import SwiftUI

/// Decimal text field bound to a number. Accepts "," or ".".
/// For a plain number, zero is shown as empty. For an optional one, empty means unknown and zero is zero.
struct DecimalField: View {
    private let title: LocalizedStringKey
    @Binding private var value: Double?
    private let isOptional: Bool
    private let alignment: TextAlignment

    @State private var text = ""

    init(title: LocalizedStringKey, value: Binding<Double>, alignment: TextAlignment = .trailing) {
        self.title = title
        _value = Binding(get: { value.wrappedValue }, set: { value.wrappedValue = $0 ?? 0 })
        isOptional = false
        self.alignment = alignment
    }

    init(title: LocalizedStringKey, optional value: Binding<Double?>, alignment: TextAlignment = .trailing) {
        self.title = title
        _value = value
        isOptional = true
        self.alignment = alignment
    }

    var body: some View {
        TextField(title, text: $text, prompt: Text(verbatim: isOptional ? "–" : "0"))
            .labelsHidden()
            .accessibilityLabel(Text(title))
            .keyboardType(.decimalPad)
            .multilineTextAlignment(alignment)
            .monospacedDigit()
            .onAppear { text = format(value) }
            .onChange(of: text) { _, newText in
                let parsed = number(newText)
                if parsed != value { value = parsed }
            }
            .onChange(of: value) { _, newValue in
                // Reformat only for outside changes, never while the user is typing.
                if number(text) != newValue { text = format(newValue) }
            }
    }

    private func number(_ text: String) -> Double? { Self.parse(text) ?? (isOptional ? nil : 0) }

    private func format(_ value: Double?) -> String {
        guard let value, value != 0 || isOptional else { return "" }
        return value.formatted(.number.precision(.fractionLength(0...2)).grouping(.never).locale(L10n.locale))
    }

    static func parse(_ text: String) -> Double? {
        let normalized = text.replacing(",", with: ".").trimmingCharacters(in: .whitespaces)
        guard let value = Double(normalized), value.isFinite, value >= 0 else { return nil }
        return value
    }
}

/// A form row with a title, a decimal field and a unit. Tapping anywhere starts editing.
struct NumberRow: View {
    private let title: LocalizedStringKey
    private let unit: String
    private let field: DecimalField

    @FocusState private var isFocused: Bool

    init(title: LocalizedStringKey, unit: String, value: Binding<Double>) {
        self.title = title
        self.unit = unit
        field = DecimalField(title: title, value: value)
    }

    /// Empty means unknown.
    init(title: LocalizedStringKey, unit: String, optional value: Binding<Double?>) {
        self.title = title
        self.unit = unit
        field = DecimalField(title: title, optional: value)
    }

    var body: some View {
        LabeledContent {
            HStack(spacing: 6) {
                field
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

/// Body weight in the user's unit, stored in kilograms.
struct WeightRow: View {
    let title: LocalizedStringKey
    @Binding var kilograms: Double
    let unit: WeightUnit

    var body: some View {
        NumberRow(
            title: title, unit: unit.symbol,
            // Two decimals survive the round trip, so typing is never overwritten.
            value: Binding(
                get: { (unit.fromKilograms(kilograms) * 100).rounded() / 100 },
                set: { kilograms = unit.toKilograms($0) }))
            .id(unit)
    }
}

/// Body height in centimetres, or feet and inches.
struct HeightRow: View {
    let title: LocalizedStringKey
    @Binding var centimeters: Double
    let unit: HeightUnit

    var body: some View {
        switch unit {
        case .centimeters:
            NumberRow(
                title: title, unit: "cm",
                value: Binding(get: { (centimeters * 100).rounded() / 100 }, set: { centimeters = $0 }))
        case .feet:
            let parts = HeightUnit.feetAndInches(centimeters)
            LabeledContent {
                HStack {
                    Picker("Feet", selection: part(parts.feet) { HeightUnit.centimeters(feet: $0, inches: parts.inches) }) {
                        if parts.feet < 3 { Text(verbatim: "–").tag(parts.feet) }
                        ForEach(3..<9) { Text("\($0) ft").tag($0) }
                    }
                    Picker("Inches", selection: part(parts.inches) { HeightUnit.centimeters(feet: max(parts.feet, 5), inches: $0) }) {
                        ForEach(0..<12) { Text("\($0) in").tag($0) }
                    }
                }
                .labelsHidden()
                .fixedSize()
            } label: {
                Text(title)
            }
        }
    }

    private func part(_ value: Int, _ centimetersFor: @escaping (Int) -> Double) -> Binding<Int> {
        Binding(get: { value }, set: { centimeters = centimetersFor($0) })
    }
}

extension HeightUnit {
    var title: LocalizedStringKey {
        switch self {
        case .centimeters: "Centimeters"
        case .feet: "Feet and inches"
        }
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
