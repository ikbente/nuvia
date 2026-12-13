import Foundation
import NuviaCore
import Testing
@testable import Nuvia

@Suite struct ProfileDraftTests {
    func draft(years: Int = 40, objective: WeightObjective? = .lose) -> ProfileDraft {
        var draft = ProfileDraft()
        draft.sex = .male
        draft.birthDate = Calendar.current.date(byAdding: .year, value: -years, to: .now)!
        draft.birthDateIsSet = true
        draft.heightCm = 180
        draft.kilograms = 100
        draft.activity = .light
        draft.objective = objective
        draft.targetKilograms = objective == .gain ? 105 : 85
        return draft
    }

    @Test func asksOnlyWhatIsNeeded() {
        #expect(draft().questions.count == 9)
        #expect(draft(objective: .maintain).questions.count == 7)
        #expect(draft(objective: .maintain).question(after: .objective) == .result)
        #expect(draft(objective: .maintain).question(before: .result) == .objective)
        #expect(!draft(years: 16).questions.contains(.objective), "No weight goals under 18")
    }

    /// Whatever the answers, the bar only moves forward on the way to the result.
    @Test(arguments: [(40, WeightObjective.lose), (40, .maintain), (40, .gain), (16, .maintain)])
    func progressOnlyGrows(years: Int, objective: WeightObjective) {
        let draft = draft(years: years, objective: objective)
        for first in [ProfileQuestion.sex, .objective] where draft.questions.contains(first) {
            var question = first, last = 0.0
            while true {
                let (step, total) = draft.progress(at: question, from: first)
                #expect(Double(step) / Double(total) > last)
                last = Double(step) / Double(total)
                guard let next = draft.question(after: question) else { break }
                question = next
            }
            #expect(question == .result && last == 1)
        }
    }

    @Test func needsValidAnswers() {
        var draft = draft()
        #expect(draft.profile?.isValid(on: .today()) == true)
        draft.targetKilograms = 100
        #expect(!draft.isAnswered(.target) && draft.profile == nil)
        draft.targetKilograms = 50
        #expect(!draft.isAnswered(.target), "Below BMI 18.5")
        draft.heightCm = 20
        #expect(!draft.isAnswered(.height))
        #expect(!ProfileDraft().isAnswered(.birthDate) && ProfileDraft().profile == nil)
    }

    @Test func keepsTheChosenPace() throws {
        var draft = draft()
        draft.usesCustomPace = true
        draft.weeklyRate = 1.75
        let profile = try #require(draft.profile)
        #expect(profile.weeklyRate == 1.75)
        let opened = ProfileDraft(profile, kilograms: 100)
        #expect(opened.usesCustomPace && opened.weeklyRate == 1.75)
        // Another goal starts with its own default.
        draft.choose(WeightObjective.gain)
        #expect(!draft.usesCustomPace && draft.weeklyRate == 0.25 && draft.targetKilograms == 0)
    }

    @Test func underweightCannotChooseToLose() {
        var draft = draft(objective: nil)
        draft.kilograms = 58
        draft.objective = .lose
        #expect(draft.isUnderweight && !draft.isAnswered(.objective))
        draft.objective = .gain
        #expect(draft.isAnswered(.objective))
    }

    @Test func minorsGetMaintenance() throws {
        let plan = try #require(draft(years: 16).plan)
        #expect(plan.objective == .maintain && plan.limits == [.minor] && plan.calories == plan.roundedMaintenance)
    }
}
