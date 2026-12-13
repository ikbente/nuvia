import NuviaCore
import SwiftData
import SwiftUI

/// A question with its answers below, and Continue at the bottom.
private struct QuestionPage<Content: View>: View {
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let isAnswered: Bool
    /// What is still missing or wrong.
    var hint: Text?
    let next: () -> Void
    @ViewBuilder let content: Content

    @AccessibilityFocusState private var titleIsFocused: Bool

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title)
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityFocused($titleIsFocused)
                    Text(detail)
                        .foregroundStyle(.secondary)
                }
                .fixedSize(horizontal: false, vertical: true)
                content
            }
            .padding(.horizontal, Metrics.pagePadding)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if !isAnswered, let hint {
                    hint
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, Metrics.pagePadding)
                }
                PrimaryButton(title: "Continue", action: next).disabled(!isAnswered)
            }
            .padding(.top, 8)
            .background(Color.page)
        }
        .onAppear { titleIsFocused = true }
    }
}

/// A large answer to tap.
private struct ChoiceCard<Extra: View>: View {
    let title: Text
    var detail: Text?
    var symbol: String?
    let isSelected: Bool
    let select: () -> Void
    @ViewBuilder var extra: Extra

    var body: some View {
        Button(action: select) {
            HStack(spacing: 14) {
                if let symbol {
                    Image(systemName: symbol)
                        .font(.title3.weight(.medium))
                        .foregroundStyle(.tint)
                        .frame(width: 32)
                        .accessibilityHidden(true)
                }
                VStack(alignment: .leading, spacing: 3) {
                    title.font(.body.weight(.semibold))
                    if let detail { detail.font(.footnote).foregroundStyle(.secondary).monospacedDigit() }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                extra
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? AnyShapeStyle(Color.brand) : AnyShapeStyle(.tertiary))
                    .accessibilityHidden(true)
            }
            .surface(padding: 16)
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.cornerRadius, style: .continuous)
                    .strokeBorder(Color.brand, lineWidth: 2)
                    .opacity(isSelected ? 1 : 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressedScale())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: isSelected)
    }
}

extension ChoiceCard where Extra == EmptyView {
    init(title: LocalizedStringKey, detail: LocalizedStringKey? = nil, symbol: String? = nil, isSelected: Bool, select: @escaping () -> Void) {
        self.init(title: Text(title), detail: detail.map { Text($0) }, symbol: symbol, isSelected: isSelected, select: select) {}
    }
}

/// Moves on by itself after a tap, with a moment to see the choice.
@MainActor
private func answer(_ change: () -> Void, then next: @escaping () -> Void) {
    change()
    Task {
        try? await Task.sleep(for: .milliseconds(280))
        next()
    }
}

/// One number in large digits. Starts with the keyboard open.
private struct NumberAnswer: View {
    let title: LocalizedStringKey
    let unit: String
    @Binding var value: Double

    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            DecimalField(title: title, value: $value)
                .font(.system(size: 52, weight: .semibold, design: .rounded))
                .focused($isFocused)
                .minimumScaleFactor(0.6)
            Text(unit)
                .font(.title2)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .surface()
        .contentShape(.rect)
        .onTapGesture { isFocused = true }
        .task {
            // After the change of screens, which would otherwise stutter.
            try? await Task.sleep(for: .milliseconds(400))
            isFocused = true
        }
    }
}

private struct WeightAnswer: View {
    let title: LocalizedStringKey
    @Binding var kilograms: Double

    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional

    var body: some View {
        VStack(spacing: 14) {
            NumberAnswer(
                title: title, unit: unit.symbol,
                // Two decimals survive the round trip, so typing is never overwritten.
                value: Binding(
                    get: { (unit.fromKilograms(kilograms) * 100).rounded() / 100 },
                    set: { kilograms = unit.toKilograms($0) }))
                .id(unit)
            Picker("Weight unit", selection: $unit) {
                ForEach(WeightUnit.allCases) { Text($0.symbol).tag($0) }
            }
            .pickerStyle(.segmented)
        }
    }
}

// MARK: Questions

struct SexQuestion: View {
    @Binding var draft: ProfileDraft
    let next: () -> Void

    var body: some View {
        QuestionPage(
            title: "What is your sex?", detail: "The equation was measured separately for women and men, so it needs one of the two.",
            isAnswered: draft.isAnswered(.sex), next: next
        ) {
            VStack(spacing: 12) {
                ForEach(Sex.allCases) { sex in
                    ChoiceCard(title: sex.title, isSelected: draft.sex == sex) {
                        answer({ draft.sex = sex }, then: next)
                    }
                }
            }
        }
    }
}

struct BirthDateQuestion: View {
    @Binding var draft: ProfileDraft
    let next: () -> Void

    private var dates: ClosedRange<Date> {
        let calendar = Calendar.current
        let oldest = calendar.date(byAdding: .year, value: -BodyProfile.validAges.upperBound, to: .now) ?? .distantPast
        let youngest = calendar.date(byAdding: .year, value: -BodyProfile.validAges.lowerBound, to: .now) ?? .now
        return oldest...youngest
    }

    var body: some View {
        QuestionPage(
            title: "When were you born?", detail: "Energy needs fall slowly with age.",
            isAnswered: draft.isAnswered(.birthDate), hint: Text("Set your date of birth to continue."), next: next
        ) {
            VStack(spacing: 14) {
                DatePicker("Date of birth", selection: $draft.birthDate, in: dates, displayedComponents: .date)
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .frame(maxWidth: .infinity)
                    .surface(padding: 8)
                    .onChange(of: draft.birthDate) { draft.birthDateIsSet = true }
                if draft.isAnswered(.birthDate) {
                    Text("\(draft.age) years old").foregroundStyle(.secondary).frame(maxWidth: .infinity)
                }
                if draft.isMinor {
                    Text("Under 18, Nuvia only suggests maintenance calories. Talk to a doctor before trying to change your weight.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct HeightQuestion: View {
    @Binding var draft: ProfileDraft
    let next: () -> Void

    @AppStorage(SettingsKey.heightUnit) private var unit = HeightUnit.regional

    var body: some View {
        QuestionPage(
            title: "How tall are you?", detail: "Without shoes. Taller people use more energy.",
            isAnswered: draft.isAnswered(.height),
            hint: draft.heightCm == 0
                ? Text("Enter your height to continue.")
                : Text("Enter a height from \(unit.text(HeightUnit.validCentimeters.lowerBound)) to \(unit.text(HeightUnit.validCentimeters.upperBound))."),
            next: next
        ) {
            VStack(spacing: 14) {
                switch unit {
                case .centimeters:
                    NumberAnswer(
                        title: "Height", unit: "cm",
                        value: Binding(get: { (draft.heightCm * 100).rounded() / 100 }, set: { draft.heightCm = $0 }))
                case .feet:
                    HeightRow(title: "Height", centimeters: $draft.heightCm, unit: unit).surface()
                }
                Picker("Height unit", selection: $unit) {
                    ForEach(HeightUnit.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
            }
        }
    }
}

struct WeightQuestion: View {
    @Binding var draft: ProfileDraft
    let next: () -> Void

    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional

    var body: some View {
        QuestionPage(
            title: "What do you weigh now?", detail: "Saved in your weight history for today.",
            isAnswered: draft.isAnswered(.weight),
            hint: draft.kilograms == 0
                ? Text("Enter your weight to continue.")
                : Text("Enter a weight from \(unit.text(WeightUnit.validKilograms.lowerBound)) to \(unit.text(WeightUnit.validKilograms.upperBound))."),
            next: next
        ) {
            WeightAnswer(title: "Current weight", kilograms: $draft.kilograms)
        }
    }
}

struct ActivityQuestion: View {
    @Binding var draft: ProfileDraft
    let next: () -> Void

    var body: some View {
        QuestionPage(
            title: "How active are you?",
            detail: "Choose your usual week, not your best one. Most people overestimate; when in doubt, take the lower level.",
            isAnswered: draft.isAnswered(.activity), next: next
        ) {
            VStack(spacing: 12) {
                ForEach(ActivityLevel.allCases) { level in
                    ChoiceCard(title: level.title, detail: level.explanation, isSelected: draft.activity == level) {
                        answer({ draft.choose(level) }, then: next)
                    }
                }
            }
        }
    }
}

struct ObjectiveQuestion: View {
    @Binding var draft: ProfileDraft
    let next: () -> Void

    var body: some View {
        QuestionPage(
            title: "What is your goal?", detail: "You can change it at any time.", isAnswered: draft.isAnswered(.objective),
            next: next
        ) {
            VStack(spacing: 12) {
                ForEach(WeightObjective.allCases) { objective in
                    ChoiceCard(title: objective.title, symbol: objective.symbol, isSelected: draft.objective == objective) {
                        answer({ draft.choose(objective) }, then: next)
                    }
                    .disabled(objective == .lose && draft.isUnderweight)
                    .opacity(objective == .lose && draft.isUnderweight ? 0.45 : 1)
                }
                if draft.isUnderweight {
                    Text("Your weight is at or below the healthy range for your height, so Nuvia does not offer weight loss.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}

struct TargetQuestion: View {
    @Binding var draft: ProfileDraft
    let next: () -> Void

    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional

    var body: some View {
        let range = BodyMass.healthyRange(heightCm: draft.heightCm)
        QuestionPage(
            title: "What is your target weight?",
            detail: "For your height, \(unit.text(range.lowerBound)) to \(unit.text(range.upperBound)) counts as a healthy weight.",
            isAnswered: draft.isAnswered(.target), hint: hint(lowest: range.lowerBound), next: next
        ) {
            VStack(spacing: 14) {
                WeightAnswer(title: "Target weight", kilograms: $draft.targetKilograms)
                LabeledContent("Current weight") { Text(unit.text(draft.kilograms)).monospacedDigit() }
                    .surface(padding: 16)
                if draft.isAnswered(.target),
                    let duration = GoalDuration(
                        from: draft.kilograms, to: draft.targetKilograms, weeklyRate: draft.weeklyRate)
                {
                    LabeledContent("At \(unit.rateText(draft.weeklyRate)) a week") { DurationLabel(duration: duration) }
                        .surface(padding: 16)
                }
            }
        }
    }

    private func hint(lowest: Double) -> Text {
        if draft.targetKilograms == 0 { return Text("Enter your target weight to continue.") }
        if draft.objective == .gain { return Text("Choose a weight above your current \(unit.text(draft.kilograms)).") }
        return draft.targetKilograms >= draft.kilograms
            ? Text("Choose a weight below your current \(unit.text(draft.kilograms)).")
            : Text("Choose at least \(unit.text(lowest)). Lower would be underweight for your height.")
    }
}

struct PaceQuestion: View {
    @Binding var draft: ProfileDraft
    let next: () -> Void

    @AppStorage(SettingsKey.weightUnit) private var unit = WeightUnit.regional

    private var isLosing: Bool { draft.objective == .lose }

    private func plan(at rate: Double) -> EnergyPlan? {
        var option = draft
        option.weeklyRate = rate
        return option.plan
    }

    var body: some View {
        QuestionPage(
            title: "How fast?",
            detail: isLosing
                ? "A slow pace is easier to keep up and protects muscle. A faster one means eating noticeably less every day."
                : "Gaining slowly adds less fat. A faster pace means a larger daily surplus.",
            isAnswered: draft.isAnswered(.pace), next: next
        ) {
            VStack(spacing: 12) {
                ForEach((draft.objective ?? .lose).weeklyRates, id: \.self) { rate in
                    option(rate)
                }
                if isLosing { custom }
                if let plan = draft.plan {
                    if isLosing {
                        PaceNotice(
                            plan: plan,
                            moderateRate: draft.profile.flatMap {
                                EnergyPlan.moderateRate(profile: $0, kilograms: draft.kilograms, today: .today())
                            }
                        )
                        .surface()
                    }
                    summary(plan)
                }
            }
        }
        .animation(.snappy, value: draft.usesCustomPace)
    }

    private func option(_ rate: Double) -> some View {
        let plan = plan(at: rate)
        return ChoiceCard(
            title: Text("\(unit.rateText(rate)) a week"), detail: plan.map { detail($0) },
            isSelected: !draft.usesCustomPace && draft.weeklyRate == rate
        ) {
            draft.usesCustomPace = false
            draft.weeklyRate = rate
        } extra: {
            if let zone = plan?.zone { ZoneBadge(zone: zone) }
        }
    }

    /// Says in the list already when a pace means eating too little for this person.
    private func detail(_ plan: EnergyPlan) -> Text {
        plan.alternative == nil ? Text(plan.resultText) : Text("\(plan.resultText), too low for you")
    }

    private var custom: some View {
        VStack(spacing: 12) {
            ChoiceCard(
                title: Text("Custom"), detail: Text("Choose any pace with a slider"), isSelected: draft.usesCustomPace
            ) {
                draft.usesCustomPace = true
            } extra: {
                if draft.usesCustomPace { ZoneBadge(zone: PaceZone(rate: draft.weeklyRate)) }
            }
            .accessibilityIdentifier("pace-custom")
            if draft.usesCustomPace {
                CustomPaceControl(rate: $draft.weeklyRate, zone: PaceZone(rate: draft.weeklyRate)).surface()
            }
        }
    }

    private func summary(_ plan: EnergyPlan) -> some View {
        VStack(spacing: 12) {
            LabeledContent("Calculated target") { Text(plan.resultText).contentTransition(.numericText(value: plan.calories)) }
                .accessibilityIdentifier("pace-result")
            Divider()
            LabeledContent(isLosing ? "Deficit" : "Surplus") { Text("\(abs(plan.adjustment).wholeNumber) kcal a day") }
            if let duration = GoalDuration(from: draft.kilograms, to: draft.targetKilograms, weeklyRate: draft.weeklyRate) {
                Divider()
                LabeledContent("Estimated time") { DurationLabel(duration: duration) }
            }
        }
        .monospacedDigit()
        .surface()
    }
}

struct ResultPage: View {
    let draft: ProfileDraft
    let finish: (_ usesPlan: Bool) -> Void

    @Query private var goalRecords: [GoalRecord]

    var body: some View {
        if let profile = draft.profile, let plan = draft.plan {
            Form {
                Section {
                } header: {
                    Text("Your daily target")
                        .font(.system(.title, design: .rounded, weight: .bold))
                        .foregroundStyle(.primary)
                        .textCase(nil)
                        .accessibilityAddTraits(.isHeader)
                }
                PlanSections(profile: profile, kilograms: draft.kilograms)
            }
            .editorForm()
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 2) {
                    if let current = goalRecords.goals(on: .today()), current.calories != plan.recommendedCalories {
                        Button { finish(false) } label: { Text("Keep My Current \(current.calories.wholeNumber) kcal") }
                            .font(.subheadline.weight(.medium))
                            .padding(.vertical, 8)
                    }
                    PrimaryButton(title: "Use \(plan.recommendedCalories.wholeNumber) kcal a Day") { finish(true) }
                }
                .background(Color.page)
            }
        }
    }
}
