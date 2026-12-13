import NuviaCore
import SwiftData
import SwiftUI

/// Answers being collected. Nothing is stored until a target is accepted.
struct ProfileDraft: Equatable {
    var birthDate = Calendar.current.date(byAdding: .year, value: -30, to: .now) ?? .now
    var birthDateIsSet = false
    var sex: Sex?
    var heightCm = 0.0
    var kilograms = 0.0
    var activity: ActivityLevel?
    var objective: WeightObjective?
    var weeklyRate = 0.5
    var targetKilograms = 0.0
    var maintenanceOffset = 0.0
    var startKilograms: Double?
    var startDay: DayKey?

    init() {}

    init(_ body: BodyProfile, kilograms: Double) {
        birthDate = body.birthDay.noon()
        birthDateIsSet = true
        sex = body.sex
        heightCm = body.heightCm
        self.kilograms = kilograms
        activity = body.activity
        objective = body.objective
        weeklyRate = body.weeklyRate
        targetKilograms = body.targetKilograms ?? 0
        maintenanceOffset = body.maintenanceOffset
        startKilograms = body.startKilograms
        startDay = body.startDay
    }

    var age: Int {
        (DayKey.today().rawValue - DayKey(birthDate).rawValue) / 10_000
    }

    var bodyIsValid: Bool {
        sex != nil && birthDateIsSet && BodyProfile.validAges.contains(age)
            && HeightUnit.validCentimeters.contains(heightCm) && WeightUnit.validKilograms.contains(kilograms)
    }

    /// Lose needs a lower target, gain a higher one.
    var targetIsValid: Bool {
        guard let objective else { return false }
        switch objective {
        case .maintain: return true
        case .lose:
            return WeightUnit.validKilograms.contains(targetKilograms) && targetKilograms < kilograms
                && targetKilograms >= EnergyPlan.minimumTarget(heightCm: heightCm) - 0.05
        case .gain:
            return WeightUnit.validKilograms.contains(targetKilograms) && targetKilograms > kilograms
        }
    }

    var profile: BodyProfile? {
        guard let sex, let activity, let objective else { return nil }
        return BodyProfile(
            birthDay: DayKey(birthDate), sex: sex, heightCm: heightCm, activity: activity, objective: objective,
            weeklyRate: objective == .maintain ? 0 : weeklyRate,
            targetKilograms: objective == .maintain ? nil : targetKilograms,
            startKilograms: startKilograms, startDay: startDay, maintenanceOffset: maintenanceOffset)
    }
}

/// Asks for the facts a calorie target depends on, one topic per screen, and ends with the
/// target and how it was worked out. Used at first launch and for later changes.
struct ProfileFlow: View {
    enum Step: Hashable { case body, activity, goal, result }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var profiles: [Profile]
    @Query(sort: \WeightEntry.dayKey) private var weights: [WeightEntry]

    @State private var draft = ProfileDraft()
    @State private var path: [Step]
    @State private var isPrepared = false
    @State private var errorMessage: String?

    private let showsWelcome: Bool

    /// `showsWelcome`: starts with an introduction that can be skipped.
    init(showsWelcome: Bool = false) {
        self.showsWelcome = showsWelcome
        _path = State(initialValue: [])
    }

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if showsWelcome {
                    WelcomeStep { path.append(.body) }
                } else {
                    step(.body)
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if showsWelcome {
                        Button("Not Now") { dismiss() }.tint(.primary)
                    } else {
                        Button("Cancel", systemImage: "xmark") { dismiss() }.tint(.primary)
                    }
                }
            }
            .navigationDestination(for: Step.self) { step($0) }
        }
        .interactiveDismissDisabled()
        .errorAlert($errorMessage)
        .onAppear(perform: prepare)
    }

    @ViewBuilder
    private func step(_ step: Step) -> some View {
        switch step {
        case .body: BodyStep(draft: $draft) { path.append(.activity) }
        case .activity: ActivityStep(draft: $draft) { path.append(.goal) }
        case .goal: GoalStep(draft: $draft) { path.append(.result) }
        // Like the other steps it gets a binding: this closure is not run again when `draft` changes,
        // so values read here would be those from before the first answer.
        case .result: ResultStep(draft: $draft, finish: finish)
        }
    }

    private func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        if let body = profiles.first?.body {
            draft = ProfileDraft(body, kilograms: weights.last?.kilograms ?? body.startKilograms ?? 0)
        } else if let weight = weights.last {
            draft.kilograms = weight.kilograms
        }
    }

    private func finish(_ draft: ProfileDraft, usesPlan: Bool) {
        guard let profile = draft.profile else { return }
        do {
            if weights.last.map({ abs($0.kilograms - draft.kilograms) >= 0.05 }) ?? true {
                try context.setWeight(kilograms: draft.kilograms, on: .today())
            }
            try context.setProfile(profile, kilograms: draft.kilograms)
            if usesPlan, let saved = try context.profile()?.body {
                // Read back, because a new level of activity clears what was learned.
                let plan = EnergyPlan(profile: saved, kilograms: draft.kilograms, today: .today())
                try context.setGoals(plan.goals, isRecommended: true)
            }
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

// MARK: Steps

private struct WelcomeStep: View {
    let next: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 10) {
                    Text("A target made for you")
                        .font(.system(.largeTitle, design: .rounded, weight: .bold))
                    Text("A few questions let Nuvia work out how much energy you use and suggest a daily calorie target.")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                }
                VStack(alignment: .leading, spacing: 20) {
                    point("figure.walk", "Based on you", "Your age, height, weight and activity, with the Mifflin-St Jeor equation.")
                    point("chart.line.downtrend.xyaxis", "Gets better over time", "After a few weeks, your diary and weight show how much you really use.")
                    point("lock", "Stays on this iPhone", "No account, and nothing about your body leaves your phone.")
                }
            }
            .padding(24)
            .padding(.top, 12)
        }
        .background(Color.page)
        .safeAreaInset(edge: .bottom) { PrimaryButton(title: "Get Started", action: next) }
    }

    private func point(_ symbol: String, _ title: LocalizedStringKey, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 16) {
            Image(systemName: symbol)
                .font(.title2)
                .foregroundStyle(Color.brand)
                .frame(width: 34)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.headline)
                Text(text).foregroundStyle(.secondary)
            }
        }
    }
}

private struct BodyStep: View {
    @Binding var draft: ProfileDraft
    let next: () -> Void

    @AppStorage(SettingsKey.weightUnit) private var weightUnit = WeightUnit.regional
    @AppStorage(SettingsKey.heightUnit) private var heightUnit = HeightUnit.regional

    private var dates: ClosedRange<Date> {
        let calendar = Calendar.current
        let oldest = calendar.date(byAdding: .year, value: -BodyProfile.validAges.upperBound, to: .now) ?? .distantPast
        let youngest = calendar.date(byAdding: .year, value: -BodyProfile.validAges.lowerBound, to: .now) ?? .now
        return oldest...youngest
    }

    var body: some View {
        Form {
            Section {
                Picker("Sex", selection: $draft.sex) {
                    ForEach(Sex.allCases) { Text($0.title).tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
            } header: {
                Text("Sex")
            } footer: {
                Text("The equation was measured separately for women and men, so it needs one of the two.")
            }
            Section {
                DatePicker("Date of birth", selection: $draft.birthDate, in: dates, displayedComponents: .date)
                    .onChange(of: draft.birthDate) { draft.birthDateIsSet = true }
                HeightRow(title: "Height", centimeters: $draft.heightCm, unit: heightUnit)
                WeightRow(title: "Current weight", kilograms: $draft.kilograms, unit: weightUnit)
            } footer: {
                if !draft.birthDateIsSet { Text("Set your date of birth to continue.") }
            }
            Section("Units") {
                Picker("Height", selection: $heightUnit) {
                    ForEach(HeightUnit.allCases) { Text($0.title).tag($0) }
                }
                Picker("Weight", selection: $weightUnit) {
                    ForEach(WeightUnit.allCases) { Text($0.symbol).tag($0) }
                }
            }
        }
        .editorForm()
        .navigationTitle("About You")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Continue", action: next).disabled(!draft.bodyIsValid)
        }
    }
}

private struct ActivityStep: View {
    @Binding var draft: ProfileDraft
    let next: () -> Void

    var body: some View {
        Form {
            Section {
                ForEach(ActivityLevel.allCases) { level in
                    ChoiceRow(title: level.title, detail: level.explanation, isSelected: draft.activity == level) {
                        // What the diary taught belongs to the old level.
                        if draft.activity != level { draft.maintenanceOffset = 0 }
                        draft.activity = level
                    }
                }
            } footer: {
                Text("Choose your usual week, not your best one. Most people overestimate; when in doubt, take the lower level.")
            }
        }
        .editorForm()
        .navigationTitle("Activity")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "Continue", action: next).disabled(draft.activity == nil)
        }
    }
}

private struct GoalStep: View {
    @Binding var draft: ProfileDraft
    let next: () -> Void

    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional

    private var plan: EnergyPlan? {
        draft.profile.map { EnergyPlan(profile: $0, kilograms: draft.kilograms, today: .today()) }
    }

    var body: some View {
        Form {
            Section {
                ForEach(WeightObjective.allCases) { objective in
                    ChoiceRow(title: objective.title, isSelected: draft.objective == objective) {
                        guard draft.objective != objective else { return }
                        draft.objective = objective
                        draft.weeklyRate = objective.defaultRate
                        draft.targetKilograms = 0
                    }
                }
            }
            if let objective = draft.objective, objective != .maintain {
                Section {
                    WeightRow(title: "Target weight", kilograms: $draft.targetKilograms, unit: unit)
                } footer: {
                    targetNote(objective)
                }
                Section {
                    ForEach(objective.weeklyRates, id: \.self) { rate in
                        ChoiceRow(
                            title: "\(unit.rateText(rate)) a week", detail: paceDetail(rate),
                            isSelected: draft.weeklyRate == rate
                        ) { draft.weeklyRate = rate }
                    }
                } header: {
                    Text("Pace")
                } footer: {
                    paceNote(objective)
                }
            }
        }
        .editorForm()
        .navigationTitle("Your Goal")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            PrimaryButton(title: "See My Target", action: next).disabled(!draft.targetIsValid)
        }
    }

    @ViewBuilder
    private func targetNote(_ objective: WeightObjective) -> some View {
        let range = BodyMass.healthyRange(heightCm: draft.heightCm)
        VStack(alignment: .leading, spacing: 6) {
            if draft.targetKilograms > 0 && !draft.targetIsValid {
                if objective == .gain {
                    Text("Choose a weight above your current \(unit.text(draft.kilograms)).")
                } else if draft.targetKilograms >= draft.kilograms {
                    Text("Choose a weight below your current \(unit.text(draft.kilograms)).")
                } else {
                    Text("Choose at least \(unit.text(range.lowerBound)). Lower would be underweight for your height.")
                }
            }
            Text("For your height, \(unit.text(range.lowerBound)) to \(unit.text(range.upperBound)) counts as a healthy weight.")
        }
    }

    /// The target each pace leads to, and the pace to expect where a limit applies.
    private func paceDetail(_ rate: Double) -> LocalizedStringKey? {
        guard draft.targetIsValid, var option = draft.profile else { return nil }
        option.weeklyRate = rate
        let plan = EnergyPlan(profile: option, kilograms: draft.kilograms, today: .today())
        if plan.objective == .maintain { return nil }
        return plan.isPaceLimited
            ? "\(plan.calories.wholeNumber) kcal a day, limited to about \(unit.rateText(abs(plan.weeklyChange))) a week"
            : "\(plan.calories.wholeNumber) kcal a day"
    }

    @ViewBuilder
    private func paceNote(_ objective: WeightObjective) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if objective == .lose {
                Text("A slow pace is easier to keep up and protects muscle. A faster one means eating noticeably less every day.")
            } else {
                Text("Gaining slowly adds less fat. A faster pace means a larger daily surplus.")
            }
            if let plan, draft.targetIsValid {
                ForEach(plan.limits, id: \.self) { Text($0.explanation) }
            }
        }
    }
}

private struct ResultStep: View {
    @Binding var draft: ProfileDraft
    let finish: (_ draft: ProfileDraft, _ usesPlan: Bool) -> Void

    @Query private var goalRecords: [GoalRecord]

    var body: some View {
        if let profile = draft.profile {
            result(EnergyPlan(profile: profile, kilograms: draft.kilograms, today: .today()), profile)
        }
    }

    private func result(_ plan: EnergyPlan, _ profile: BodyProfile) -> some View {
        Form {
            PlanSections(profile: profile, kilograms: draft.kilograms)
        }
        .editorForm()
        .navigationTitle("Your Target")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 2) {
                if let current = goalRecords.goals(on: .today()), current.calories != plan.calories {
                    Button { finish(draft, false) } label: { Text("Keep My Current \(current.calories.wholeNumber) kcal") }
                        .font(.subheadline.weight(.medium))
                        .padding(.vertical, 8)
                }
                PrimaryButton(title: "Use This Target") { finish(draft, true) }
            }
            .background(Color.page.opacity(0.9))
        }
    }
}

/// One option of a single choice, with a check mark.
struct ChoiceRow: View {
    let title: LocalizedStringKey
    var detail: LocalizedStringKey?
    let isSelected: Bool
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                    if let detail {
                        Text(detail)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 8)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.tertiary))
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}
