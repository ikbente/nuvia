import NuviaCore
import SwiftData
import SwiftUI

extension ModelContext {
    /// Records the weight for a day. Each day keeps one value, so a second entry corrects the first.
    func setWeight(kilograms: Double, on day: DayKey, today: DayKey = .today()) throws {
        try day.requireStarted(today: today)
        let key = day.rawValue
        let existing = try fetch(FetchDescriptor<WeightEntry>(predicate: #Predicate { $0.dayKey == key }))
        if let entry = existing.first {
            entry.kilograms = kilograms
        } else {
            insert(WeightEntry(day: day, date: day.noon(), kilograms: kilograms))
        }
        try saveOrRollback()
    }
}

struct WeightForm: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional
    @State private var value = 0.0
    @State private var date: Date
    @State private var errorMessage: String?
    @FocusState private var isFocused: Bool

    private let initialKilograms: Double?
    private let editsExisting: Bool

    /// Adds a weight for today, starting from the previous one.
    init(previous: WeightEntry?) {
        initialKilograms = previous?.kilograms
        editsExisting = false
        _date = State(initialValue: .now)
    }

    init(editing entry: WeightEntry) {
        initialKilograms = entry.kilograms
        editsExisting = true
        _date = State(initialValue: entry.day.noon())
    }

    private var kilograms: Double { unit.toKilograms(value) }
    private var isValid: Bool { WeightUnit.validKilograms.contains(kilograms) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .firstTextBaseline) {
                        DecimalField(title: "Weight", value: $value, alignment: .center)
                            .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                            .focused($isFocused)
                        Text(unit.symbol)
                            .font(.title3)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                } footer: {
                    if value > 0 && !isValid { Text("Check the number: this is outside the range Nuvia accepts.") }
                }
                Section {
                    DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                        .disabled(editsExisting)
                } footer: {
                    if !editsExisting { Text("Each day keeps one weight. Saving again replaces it.") }
                }
            }
            .editorForm()
            .navigationTitle(editsExisting ? "Edit Weight" : "Add Weight")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }.tint(.primary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!isValid)
                }
            }
        }
        .presentationDetents([.medium, .large])
        .errorAlert($errorMessage)
        .onAppear {
            if let initialKilograms {
                value = (unit.fromKilograms(initialKilograms) * 10).rounded() / 10
            }
            isFocused = true
        }
    }

    private func save() {
        do {
            try context.setWeight(kilograms: kilograms, on: DayKey(date))
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct WeightHistoryView: View {
    @Environment(\.modelContext) private var context
    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional
    @Query(sort: \WeightEntry.dayKey, order: .reverse) private var weights: [WeightEntry]
    @State private var editing: WeightEntry?
    @State private var errorMessage: String?

    var body: some View {
        List {
            ForEach(Array(weights.enumerated()), id: \.element.id) { index, entry in
                Button { editing = entry } label: {
                    HStack {
                        Text(entry.day.noon(), format: .dateTime.weekday().day().month().year())
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(unit.fromKilograms(entry.kilograms).oneDecimal) \(unit.symbol)")
                                .fontWeight(.medium)
                            if index + 1 < weights.count {
                                let before = weights[index + 1]
                                Text((unit.fromKilograms(entry.kilograms) - unit.fromKilograms(before.kilograms)).signedOneDecimal)
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .monospacedDigit()
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
            .onDelete(perform: delete)
        }
        .scrollContentBackground(.hidden)
        .background(Color.page)
        .overlay {
            if weights.isEmpty { ContentUnavailableView("No weight recorded", systemImage: "scalemass") }
        }
        .navigationTitle("Weight History")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing) { WeightForm(editing: $0) }
        .errorAlert($errorMessage)
    }

    private func delete(_ offsets: IndexSet) {
        for index in offsets { context.delete(weights[index]) }
        do { try context.saveOrRollback() } catch { errorMessage = error.localizedDescription }
    }
}
