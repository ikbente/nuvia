import NuviaCore
import SwiftData
import SwiftUI

/// Changes the profile later on, with the same questions as at the first start.
struct ProfileFlow: View {
    /// `.sex` for everything, `.objective` for the goal alone.
    var first = ProfileQuestion.sex

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ProfileQuestions(first: first, leave: { dismiss() }, leaveStyle: .cancel, done: { dismiss() })
            .interactiveDismissDisabled()
    }
}

/// Asks for the facts a calorie target depends on, one question per screen, and ends with the
/// target and how it was worked out.
struct ProfileQuestions: View {
    enum LeaveStyle { case back, cancel }

    private let first: ProfileQuestion
    /// Before the first question, or at any time with `.cancel`.
    private let leave: () -> Void
    private let leaveStyle: LeaveStyle
    private let done: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var draft = ProfileDraft()
    @State private var question: ProfileQuestion
    @State private var movesForward = true
    @State private var isPrepared = false
    @State private var errorMessage: String?

    init(first: ProfileQuestion = .sex, leave: @escaping () -> Void, leaveStyle: LeaveStyle, done: @escaping () -> Void) {
        self.first = first
        self.leave = leave
        self.leaveStyle = leaveStyle
        self.done = done
        _question = State(initialValue: first)
    }

    private var previous: ProfileQuestion? { draft.question(before: question).flatMap { $0 >= first ? $0 : nil } }

    var body: some View {
        VStack(spacing: 0) {
            header
            page
                .id(question)
                .transition(
                    reduceMotion
                        ? .opacity
                        : .asymmetric(
                            insertion: .offset(x: movesForward ? 60 : -60).combined(with: .opacity), removal: .opacity))
        }
        .background(Color.page)
        .errorAlert($errorMessage)
        .onAppear(perform: prepare)
    }

    private var header: some View {
        let progress = draft.progress(at: question, from: first)
        return HStack(spacing: 14) {
            if previous != nil || leaveStyle == .back {
                Button("Back", systemImage: "chevron.backward", action: goBack)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .tint(.primary)
                    .accessibilityIdentifier("back")
            }
            VStack(alignment: .leading, spacing: 6) {
                Text("Step \(progress.step) of \(progress.total)")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                ProgressBar(fraction: Double(progress.step) / Double(progress.total), color: .brand, height: 6)
                    .accessibilityHidden(true)
            }
            if leaveStyle == .cancel {
                Button("Cancel", systemImage: "xmark", action: leave)
                    .labelStyle(.iconOnly)
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .tint(.primary)
            }
        }
        .padding(.horizontal, Metrics.pagePadding)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }

    @ViewBuilder
    private var page: some View {
        let next = { advance(from: question) }
        switch question {
        case .sex: SexQuestion(draft: $draft, next: next)
        case .birthDate: BirthDateQuestion(draft: $draft, next: next)
        case .height: HeightQuestion(draft: $draft, next: next)
        case .weight: WeightQuestion(draft: $draft, next: next)
        case .activity: ActivityQuestion(draft: $draft, next: next)
        case .objective: ObjectiveQuestion(draft: $draft, next: next)
        case .target: TargetQuestion(draft: $draft, next: next)
        case .pace: PaceQuestion(draft: $draft, next: next)
        case .result: ResultPage(draft: draft, finish: finish)
        }
    }

    /// `question` is the one that was answered: a second tap during the change must not skip one.
    private func advance(from question: ProfileQuestion) {
        guard question == self.question, draft.isAnswered(question), let next = draft.question(after: question) else { return }
        move(to: next, forward: true)
    }

    private func goBack() {
        if let previous { move(to: previous, forward: false) } else { leave() }
    }

    private func move(to new: ProfileQuestion, forward: Bool) {
        movesForward = forward
        withAnimation(.smooth(duration: 0.35)) { question = new }
    }

    private func prepare() {
        guard !isPrepared else { return }
        isPrepared = true
        // Fetched here, so that data imported a moment ago is included.
        let weight = (try? context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.dayKey)])))?.last?.kilograms
        if let body = (try? context.profile())?.body {
            draft = ProfileDraft(body, kilograms: weight ?? body.startKilograms ?? 0)
        } else if let weight {
            draft.kilograms = weight
        }
        // A minor has no goal to edit.
        if !draft.questions.contains(question) { question = .result }
    }

    private func finish(usesPlan: Bool) {
        guard let profile = draft.profile else { return }
        do {
            let weights = try context.fetch(FetchDescriptor<WeightEntry>(sortBy: [SortDescriptor(\.dayKey)]))
            if weights.last.map({ abs($0.kilograms - draft.kilograms) >= 0.05 }) ?? true {
                try context.setWeight(kilograms: draft.kilograms, on: .today())
            }
            try context.setProfile(profile, kilograms: draft.kilograms)
            if usesPlan, let saved = try context.profile()?.body {
                // Read back, because a new level of activity clears what was learned.
                let plan = EnergyPlan(profile: saved, kilograms: draft.kilograms, today: .today())
                try context.setGoals(plan.goals, isRecommended: true)
            }
            done()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
