import Foundation
import Testing
@testable import NuviaCore

/// Monday 14 December 2026.
private let today = DayKey(rawValue: 20_261_214)

/// 35 years, 168 cm, lightly active: Mifflin-St Jeor gives 1514 kcal at 80 kg, so about 2080 kcal
/// of maintenance.
private func profile(age: Int = 35, heightCm: Double = 168) -> BodyProfile {
    BodyProfile(
        birthDay: DayKey(rawValue: today.rawValue - age * 10_000), sex: .female, heightCm: heightCm, activity: .light,
        objective: .lose, weeklyRate: 0.5)
}

private func snapshot(
    kilograms: Double? = 80, profile: BodyProfile? = profile(), target: Double? = 1_800,
    entries: [DiarySnapshot.Entry] = [], weights: [WeightPoint] = []
) -> DiarySnapshot {
    DiarySnapshot(
        today: today, hour: 12, entries: entries,
        targets: target.map { [.init(from: today.adding(days: -100), goals: DailyGoals(calories: $0, protein: 100, carbs: 200, fat: 60))] } ?? [],
        profile: profile, kilograms: kilograms, weights: weights)
}

private func estimate(_ text: String, _ snapshot: DiarySnapshot = snapshot()) throws -> WeightForecast {
    guard case .estimate(let forecast) = WeightForecast.make(for: text, snapshot: snapshot) else {
        throw Failure.noEstimate
    }
    return forecast
}

private enum Failure: Error { case noEstimate }

private func sheet(_ text: String, _ snapshot: DiarySnapshot = snapshot(), language: LibraryLanguage = .english) -> FactSheet {
    FactBuilder(
        question: AssistantQuestion(text, reading: QuestionReading(kind: .weight), today: today),
        suggester: MealSuggester(snapshot: snapshot, language: language, preferences: FoodPreferences()),
        portionText: { "\($0.quantity) × \($0.unit.label)" }
    ).sheet()
}

@Suite struct WeightForecastTests {
    @Test func recognisesQuestionsAboutAFutureWeight() {
        for text in [
            "In 30 days, how much weight would I lose if I eat 1560 kcal every day?",
            "What happens to my weight if I eat 2500 kcal a day?",
            "How many kg will I lose in 6 weeks at my target?",
            "Combien de kilos je perdrais en 30 jours avec 1560 kcal par jour ?",
            "Si je mange 500 kcal de moins par jour, combien je perds en un mois ?",
            "Est-ce que je vais grossir si je mange 2800 kcal ?",
        ] {
            #expect(WeightForecast.isAsked(in: text), "\(text)")
        }
        for text in [
            "How much protein per kg should I eat?",
            "How much weight did I lose last month?",
            "Combien de poids ai-je perdu depuis lundi ?",
            "What could I eat for dinner?",
            "What should I eat if I want to lose weight?",
            "Is 1560 kcal enough?",
            "Combien de calories dans 100 g de riz ?",
        ] {
            #expect(!WeightForecast.isAsked(in: text), "\(text)")
        }
    }

    @Test func estimatesARangeFromTheProfile() throws {
        let forecast = try estimate("In 30 days, how much weight would I lose if I eat 1560 kcal every day?")
        #expect(forecast.days == 30)
        #expect(forecast.intake == 1_560)
        #expect(!forecast.intakeIsTarget)
        #expect(forecast.basis == .profile)
        #expect(forecast.maintenance == 2_080)
        // 520 kcal a day for 30 days is 2.03 kg by the plain rule; the body uses less as it gets lighter.
        #expect(forecast.likely < -1.9 && forecast.likely > -520.0 * 30 / 7_700)
        #expect(forecast.low < forecast.likely && forecast.likely < forecast.high)
        #expect(forecast.low < -2.6 && forecast.high > -1.4, "Maintenance is known to about a tenth")
        #expect(forecast.concerns.isEmpty)
    }

    @Test func readsDifferencesTargetsAndPeriods() throws {
        let less = try estimate("If I eat 500 kcal less a day, how much would I lose in a month?")
        #expect(less.intake == 1_580)
        #expect(less.days == 30)
        let target = try estimate("How many kg will I lose in 6 weeks at my target?")
        #expect(target.intake == 1_800 && target.intakeIsTarget)
        #expect(target.days == 42)
        let gain = try estimate("What happens to my weight if I eat 2500 kcal a day for two weeks?")
        #expect(gain.likely > 0 && gain.days == 14)
        let steady = try estimate("Would my weight change at 2050 kcal a day?")
        #expect(steady.isSteady)
        #expect(steady.days == WeightForecast.usualDays, "No period named")
    }

    @Test func namesConcernsWithoutChangingTheResult() throws {
        let low = try estimate("How much would I lose at 1000 kcal a day in 30 days?")
        #expect(low.intake == 1_000)
        #expect(low.concerns.contains(.belowMinimum))
        #expect(low.concerns.contains(.fast))
        #expect(low.likely < -3)
    }

    @Test func givesNoEstimateWhereItWouldMislead() {
        func gap(_ text: String, _ snapshot: DiarySnapshot) -> WeightForecast.Gap? {
            if case .unavailable(let gap) = WeightForecast.make(for: text, snapshot: snapshot) { return gap }
            return nil
        }
        let question = "How much would I lose at 1500 kcal a day?"
        #expect(gap(question, snapshot(kilograms: nil)) == .noWeight)
        #expect(gap(question, snapshot(profile: nil)) == .noProfile)
        #expect(gap("How much would I lose in 30 days?", snapshot(target: nil)) == .noIntake)
        #expect(gap(question, snapshot(profile: profile(age: 16))) == .minor)
        #expect(gap(question, snapshot(kilograms: 50, profile: profile(heightCm: 175))) == .underweight)
        #expect(gap("How much would I lose at 600 kcal a day?", snapshot()) == .tooLittle)
    }

    @Test func prefersMaintenanceMeasuredFromTheRecords() throws {
        // 2000 kcal a day for four weeks while losing about 0.25 kg a week: maintenance near 2275 kcal.
        let entries = (1...28).map {
            DiarySnapshot.Entry(
                day: today.adding(days: -$0), meal: .lunch, name: "Meal", foodKey: nil, amount: "1 × plate",
                facts: NutritionFacts(calories: 2_000, protein: 100, carbs: 200, fat: 70))
        }
        let weights = stride(from: 28, through: 0, by: -3).map {
            WeightPoint(day: today.adding(days: -$0), kilograms: 80 + Double($0) * 0.25 / 7)
        }
        let forecast = try estimate("How much would I lose at 1800 kcal a day?", snapshot(entries: entries, weights: weights))
        #expect(forecast.basis == .measured)
        #expect((2_150...2_400).contains(forecast.maintenance), "\(forecast.maintenance)")
        #expect(forecast.high - forecast.low < 1.5, "A measured maintenance narrows the range")
    }

    @Test func factsAndOwnAnswerInBothLanguages() {
        let question = "In 30 days, how much weight would I lose if I eat 1560 kcal every day?"
        let english = sheet(question)
        #expect(english.text.contains("Estimated change in 30 days: about −2"))
        #expect(english.text.contains("Maintenance: about 2080 kcal a day"))
        #expect(!english.answersItself)
        let answer = english.ownAnswer ?? ""
        #expect(answer.contains("at 1560 kcal a day"))
        #expect(answer.contains("rough estimate, not a promise"))
        #expect(FigureCheck.unsupported(in: answer, sources: [english.text]).isEmpty, "Every figure is in the facts")
        guard case .forecast? = english.cards.first else { Issue.record("No card"); return }

        let french = sheet("Combien de kilos je perdrais en 30 jours avec 1560 kcal par jour ?", language: .french)
        #expect(french.text.contains("Changement estimé en 30 jours : environ −2"))
        #expect(french.text.contains("fourchette entre"))
        #expect(french.ownAnswer?.contains("estimation approximative, pas une promesse") == true)

        let missing = sheet(question, snapshot(kilograms: nil))
        #expect(missing.answersItself)
        #expect(missing.ownAnswer?.contains("current weight") == true)
        #expect(missing.cards.isEmpty)
    }

    @Test func inventedWeightsAreMarked() {
        let facts = sheet("In 30 days, how much weight would I lose if I eat 1560 kcal every day?").text
        #expect(FigureCheck.unsupported(in: "You will lose 15 kg.", sources: [facts]) == ["15 kg"])
        #expect(FigureCheck.unsupported(in: "You could lose about 2 kg.", sources: [facts]).isEmpty)
    }

    @Test func moreAndLessCountOnlyNextToTheFigure() {
        #expect(WeightForecast.intake(in: "How much more would I lose at 1500 kcal a day?") == .daily(1_500))
        #expect(WeightForecast.intake(in: "Et avec un déficit de 400 kcal ?") == .difference(-400))
        #expect(WeightForecast.intake(in: "Si je mange 300 kcal de plus par jour") == .difference(300))
        #expect(WeightForecast.intake(in: "What if I eat 1 800 kcal a day?") == .daily(1_800))
    }

    @Test func periodsStillReadTheSame() {
        #expect(TimeFrame.read("the last 400 days", today: today) == .period(days: 90))
        #expect(TimeFrame.days(in: ["dans", "6", "semaines"]) == 42)
    }
}
