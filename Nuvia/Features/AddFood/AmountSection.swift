import NuviaCore
import SwiftUI

/// Quantity and unit of a draft, for diary entries and recipe ingredients.
struct AmountSection: View {
    @Binding var draft: EntryDraft

    var body: some View {
        Section("Amount") {
            HStack(spacing: 12) {
                stepButton("Less", symbol: "minus", up: false)
                DecimalField(title: "Quantity", value: $draft.portion.quantity, alignment: .center)
                    .font(.title3.weight(.semibold))
                    .frame(minWidth: 60)
                stepButton("More", symbol: "plus", up: true)
            }
            .sensoryFeedback(.selection, trigger: draft.portion.quantity)
            Picker("Unit", selection: Binding(get: { draft.portion.unit }, set: { draft.setUnit($0) })) {
                ForEach(draft.units) { unit in
                    Text(unit.menuTitle(basis: draft.basis)).tag(unit)
                }
            }
        }
    }

    private func stepButton(_ title: LocalizedStringKey, symbol: String, up: Bool) -> some View {
        Button { draft.step(up: up) } label: {
            Label(title, systemImage: symbol)
                .labelStyle(.iconOnly)
                .font(.body.weight(.semibold))
                .frame(width: 52, height: 44)
                .background(.fill.tertiary, in: .capsule)
        }
        .buttonStyle(.borderless)
        .buttonRepeatBehavior(.enabled)
    }
}
