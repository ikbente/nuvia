import NuviaCore
import SwiftUI

/// What the add sheet was opened for.
struct AddFoodRequest: Identifiable {
    let id = UUID()
    var meal: Meal
    var day: DayKey

    /// Guesses the meal from the clock when logging for today.
    init(day: DayKey, meal: Meal? = nil) {
        self.day = day
        self.meal = meal ?? .suggested(forHour: Calendar.current.component(.hour, from: .now))
    }
}

struct AddFoodView: View {
    let request: AddFoodRequest
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            EntryEditorView(draft: EntryDraft(meal: request.meal, day: request.day), mode: .add) { dismiss() }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel", systemImage: "xmark") { dismiss() }
                    }
                }
        }
    }
}

/// Floating primary action on Today and Diary, within thumb reach.
struct AddFoodButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Add Food", systemImage: "plus")
                .labelStyle(.iconOnly)
                .font(.title2.weight(.semibold))
                .frame(width: 44, height: 44)
        }
        .buttonStyle(.glassProminent)
        .buttonBorderShape(.circle)
        .padding(.trailing, Metrics.pagePadding)
        .padding(.bottom, 12)
    }
}
