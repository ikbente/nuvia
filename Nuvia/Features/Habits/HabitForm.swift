import NuviaCore
import SwiftData
import SwiftUI

struct HabitForm: View {
    private static let symbols = [
        "star", "figure.walk", "figure.run", "figure.flexibility", "dumbbell", "bicycle", "shoeprints.fill", "drop",
        "bed.double", "book", "pills", "fish", "carrot", "leaf", "cup.and.saucer", "nosign", "brain.head.profile",
        "heart", "sun.max", "moon", "pencil", "music.note", "house", "person.2",
    ]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var symbol: String
    @State private var hasAmount: Bool
    @State private var target: Double
    @State private var unit: String
    @State private var step: Double
    @State private var reminds: Bool
    @State private var reminder: Int
    @State private var isDenied = false
    @State private var errorMessage: String?

    private let source: HabitSource
    private let habit: Habit?
    private let sortIndex: Int

    init(template: HabitTemplate, sortIndex: Int) {
        habit = nil
        self.sortIndex = sortIndex
        source = template.source
        _name = State(initialValue: template.name)
        _symbol = State(initialValue: template.symbol)
        _hasAmount = State(initialValue: !template.unit.isEmpty)
        _target = State(initialValue: template.target)
        _unit = State(initialValue: template.unit)
        _step = State(initialValue: template.step)
        _reminds = State(initialValue: false)
        _reminder = State(initialValue: 18 * 60)
    }

    init(habit: Habit) {
        self.habit = habit
        sortIndex = habit.sortIndex
        source = habit.source
        _name = State(initialValue: habit.name)
        _symbol = State(initialValue: habit.symbol)
        _hasAmount = State(initialValue: !habit.isCheck)
        _target = State(initialValue: habit.target)
        _unit = State(initialValue: habit.unit)
        _step = State(initialValue: habit.step)
        _reminds = State(initialValue: habit.reminder != nil)
        _reminder = State(initialValue: habit.reminder ?? 18 * 60)
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedUnit: String { unit.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var isValid: Bool {
        guard !trimmedName.isEmpty else { return false }
        guard source == .water || (source == .manual && hasAmount) else { return true }
        return target > 0 && target <= 1_000_000 && step > 0 && step <= target && !trimmedUnit.isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name)
                        .font(.title3.weight(.semibold))
                    symbolPicker
                }
                switch source {
                case .manual: amount
                case .water: water
                case .protein:
                    Section {
                    } footer: {
                        Text("Reads the protein in your diary and uses your protein goal.")
                    }
                }
                Section {
                    Toggle("Remind Me", isOn: $reminds)
                    if reminds { TimeOfDayPicker(title: "Every day at", minutes: $reminder) }
                } footer: {
                    Text("Not sent on days when the habit is already done.")
                }
            }
            .animation(.default, value: [hasAmount, reminds])
            .editorForm()
            .navigationTitle(habit == nil ? "New Habit" : "Edit Habit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", systemImage: "xmark") { dismiss() }.tint(.primary)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }.disabled(!isValid)
                }
            }
        }
        .notificationsAreOffAlert(isPresented: $isDenied)
        .errorAlert($errorMessage)
    }

    private var amount: some View {
        Section {
            Picker("Type", selection: $hasAmount) {
                Text("Done or not").tag(false)
                Text("Amount").tag(true)
            }
            .pickerStyle(.segmented)
            if hasAmount {
                NumberRow(title: "Daily target", unit: trimmedUnit, value: $target)
                LabeledContent("Unit") {
                    TextField("e.g. min", text: $unit)
                        .multilineTextAlignment(.trailing)
                        .textInputAutocapitalization(.never)
                }
                NumberRow(title: "One tap adds", unit: trimmedUnit, value: $step)
            }
        } footer: {
            if hasAmount && step > target && target > 0 { Text("One tap cannot add more than the daily target.") }
        }
    }

    private var water: some View {
        Section {
            Picker("Unit", selection: waterUnit) {
                ForEach(WaterUnit.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            NumberRow(title: "Daily target", unit: waterUnit.wrappedValue.title, value: $target)
            NumberRow(title: "One tap adds", unit: waterUnit.wrappedValue.title, value: $step)
        } footer: {
            VStack(alignment: .leading, spacing: 6) {
                if step > target && target > 0 { Text("One tap cannot add more than the daily target.") }
                Text("A glass counts as 250 ml.")
            }
        }
    }

    /// Another unit keeps the same amount of water.
    private var waterUnit: Binding<WaterUnit> {
        Binding(
            get: { WaterUnit(rawValue: unit) ?? .milliliters },
            set: { new in
                let old = WaterUnit(rawValue: unit) ?? .milliliters
                target = new.fromMilliliters(old.toMilliliters(target))
                step = new.fromMilliliters(old.toMilliliters(step))
                unit = new.rawValue
            })
    }

    private var symbolPicker: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 44))], spacing: 8) {
            ForEach(Self.symbols, id: \.self) { option in
                let isSelected = option == symbol
                Button { symbol = option } label: {
                    Image(systemName: option)
                        .font(.body.weight(.medium))
                        .foregroundStyle(isSelected ? AnyShapeStyle(Color.onBrand) : AnyShapeStyle(.primary))
                        .frame(width: 40, height: 40)
                        .background(isSelected ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.fill.tertiary), in: .circle)
                        .frame(minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.vertical, 4)
        .sensoryFeedback(.selection, trigger: symbol)
    }

    private func save() async {
        if reminds, await !Reminders.requestPermission() {
            reminds = false
            isDenied = true
            return
        }
        let saved = habit ?? Habit(name: "", symbol: symbol, source: source, sortIndex: sortIndex)
        saved.name = trimmedName
        saved.symbol = symbol
        switch source {
        case .manual:
            saved.target = hasAmount ? target : 1
            saved.unit = hasAmount ? trimmedUnit : ""
            saved.step = hasAmount ? step : 1
        case .water:
            saved.target = target
            saved.unit = waterUnit.wrappedValue.rawValue
            saved.step = step
        case .protein: break
        }
        saved.reminder = reminds ? reminder : nil
        if habit == nil { context.insert(saved) }
        do {
            try context.saveOrRollback()
            Reminders.refresh(context)
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
