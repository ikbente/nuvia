import Foundation
import Testing
@testable import NuviaCore

private let today = DayKey(rawValue: 20_261_213)

private func profile(
    birthYear: Int = 1996, sex: Sex = .male, height: Double = 180, activity: ActivityLevel = .moderate,
    objective: WeightObjective = .maintain, rate: Double = 0, target: Double? = nil
) -> BodyProfile {
    BodyProfile(
        birthDay: DayKey(rawValue: birthYear * 10_000 + 504), sex: sex, heightCm: height, activity: activity,
        objective: objective, weeklyRate: rate, targetKilograms: target)
}

@Suite struct EnergyPlanTests {
    /// Worked out by hand from 10 w + 6.25 h − 5 a + 5 (men) or − 161 (women).
    @Test(arguments: [
        (80.0, 180.0, 30, Sex.male, 1_780.0), (60, 165, 25, .female, 1_345.25),
        (95, 175, 45, .male, 1_823.75), (70, 160, 60, .female, 1_239),
    ])
    func basalRate(weight: Double, height: Double, age: Int, sex: Sex, expected: Double) {
        #expect(EnergyPlan.basalRate(kilograms: weight, heightCm: height, age: age, sex: sex) == expected)
    }

    @Test func countsCompletedYears() {
        #expect(profile().age(on: today) == 30)
        #expect(BodyProfile(
            birthDay: DayKey(rawValue: 19_961_214), sex: .male, heightCm: 180, activity: .light,
            objective: .maintain, weeklyRate: 0).age(on: today) == 29)
    }

    @Test func maintenanceUsesTheActivityFactor() {
        let plan = EnergyPlan(profile: profile(), kilograms: 80, today: today)
        #expect(abs(plan.maintenance - 2_759) < 0.001)
        #expect(plan.calories == 2_760)
        #expect(plan.adjustment == 0 && plan.rate == 0 && plan.zone == nil)
        #expect(plan.limits.isEmpty)
        let factors = ActivityLevel.allCases.map(\.factor)
        #expect(factors == [1.2, 1.375, 1.55, 1.725, 1.9])
    }

    @Test func objectiveMovesTheTarget() {
        let lose = EnergyPlan(profile: profile(objective: .lose, rate: 0.5, target: 75), kilograms: 80, today: today)
        // 0.5 kg × 7,700 / 7 = 550 kcal a day.
        #expect(lose.calories == 2_210 && lose.adjustment == -550 && lose.rate == 0.5)
        let gain = EnergyPlan(profile: profile(objective: .gain, rate: 0.25, target: 85), kilograms: 80, today: today)
        #expect(gain.calories == 3_035 && gain.adjustment == 275 && gain.rate == 0.25)
        #expect(gain.zone == nil && gain.concerns.isEmpty && gain.alternative == nil)
        #expect(lose.limits.isEmpty && gain.limits.isEmpty)
    }

    @Test func macrosFillTheTarget() {
        let goals = EnergyPlan(
            profile: profile(objective: .lose, rate: 0.5, target: 75), kilograms: 80, today: today).goals
        #expect(goals.protein == 128)
        #expect(goals.fat == 74)
        #expect(goals.fiber == 31)
        #expect(abs(goals.facts.caloriesFromMacros - goals.calories) <= 6)
    }

    @Test func proteinIgnoresWeightAboveBMI30() {
        let goals = EnergyPlan(profile: profile(objective: .lose, rate: 0.5), kilograms: 150, today: today).goals
        #expect(goals.protein == (30 * 1.8 * 1.8 * 1.6).rounded())
    }

    /// Sedentary man with a basal rate of 2,215 kcal and a maintenance of 2,660 kcal.
    func heavy(_ rate: Double) -> EnergyPlan {
        let wish = profile(birthYear: 1979, activity: .sedentary, objective: .lose, rate: rate, target: 90)
        return EnergyPlan(profile: wish, kilograms: 132, today: today)
    }

    /// Versions before 1.3 capped the deficit at 25%, so 0.75 and 1 kg both gave 1,990 kcal.
    @Test(arguments: [(0.25, 275.0, 2_385.0), (0.5, 550, 2_110), (0.75, 825, 1_835), (1, 1_100, 1_560)])
    func everyPaceHasItsOwnResult(rate: Double, deficit: Double, calories: Double) {
        let plan = heavy(rate)
        #expect(plan.basal == 2_215 && plan.roundedMaintenance == 2_660)
        #expect(plan.rate == rate, "The chosen pace is never replaced")
        #expect(plan.adjustment == -deficit && plan.calories == calories)
        #expect(plan.recommendedCalories == calories && plan.goals.calories == calories)
        #expect(plan.concerns.isEmpty && plan.limits.isEmpty && plan.alternative == nil)
    }

    @Test(arguments: CustomPace.steps)
    func customPacesFollowTheFormula(step: Int) {
        let rate = CustomPace.rate(step: step), plan = heavy(rate)
        #expect(plan.rate == rate)
        #expect(plan.calories == 2_660 - Double(step) * 55)
        #expect(plan.goals.facts.isValid && plan.recommendedCalories >= 1_500)
        #expect((plan.alternative != nil) == (plan.calories < 1_500))
    }

    @Test func offersASaferAlternativeWithoutHidingTheResult() throws {
        let plan = heavy(1.5)
        #expect(plan.calories == 1_010 && plan.rate == 1.5 && plan.concerns == [.belowMinimum, .fastForBodyWeight])
        let safer = try #require(plan.alternative)
        #expect(safer.calories == 1_560 && safer.weeklyRate == 1, "The alternative is not aggressive itself")
        #expect(plan.goals.calories == 1_560, "The offered target is the safer one")

        #expect(heavy(1.75).concerns.first == .medicalSupervision)
        let impossible = heavy(2.5)
        #expect(impossible.calories == -90 && impossible.concerns.first == .unreachable)
    }

    /// The same pace is judged by the person, not by one number for everyone.
    @Test func concernsDependOnThePerson() throws {
        let small = profile(sex: .female, height: 158, activity: .sedentary, objective: .lose, rate: 0.75, target: 50)
        let plan = EnergyPlan(profile: small, kilograms: 58, today: today)
        #expect(plan.zone == .demanding)
        #expect(plan.concerns == [.medicalSupervision, .fastForBodyWeight])
        #expect(plan.calories == plan.roundedMaintenance - 825 && plan.recommendedCalories == 1_200)

        let active = profile(height: 195, activity: .veryActive, objective: .lose, rate: 1.2, target: 100)
        let strong = EnergyPlan(profile: active, kilograms: 140, today: today)
        #expect(strong.zone == .aggressive && strong.concerns.isEmpty && strong.alternative == nil)
        #expect(EnergyPlan.moderateRate(profile: active, kilograms: 140, today: today) == 0.5)
    }

    @Test func aLightPersonMayHaveNoModeratePace() {
        // Maintenance 1,320 kcal: even 0.25 kg a week ends below 1,200.
        let wish = profile(
            birthYear: 1956, sex: .female, height: 155, activity: .sedentary, objective: .lose, rate: 0.25, target: 50)
        let plan = EnergyPlan(profile: wish, kilograms: 64, today: today)
        #expect(plan.zone == .moderate && plan.concerns == [.belowMinimum])
        #expect(plan.calories == plan.roundedMaintenance - 275 && plan.recommendedCalories == 1_200)
        #expect(EnergyPlan.moderateRate(profile: wish, kilograms: 64, today: today) == nil)
    }

    @Test func offersFourPacesForLosing() {
        #expect(WeightObjective.lose.weeklyRates == [0.25, 0.5, 0.75, 1])
        #expect(EnergyPlan(profile: profile(rate: 1), kilograms: 80, today: today).rate == 0, "Maintaining")
    }

    @Test(arguments: [45.0, 50, 60, 75, 100, 140], ActivityLevel.allCases)
    func neverOffersTooLittle(weight: Double, activity: ActivityLevel) {
        for sex in Sex.allCases {
            for year in [2005, 1980, 1945] {
                for rate in [0.25, 1, 2.5] {
                    let wish = profile(birthYear: year, sex: sex, height: 165, activity: activity, objective: .lose, rate: rate)
                    let plan = EnergyPlan(profile: wish, kilograms: weight, today: today)
                    #expect(plan.recommendedCalories >= min(EnergyPlan.minimumIntake(sex), plan.roundedMaintenance))
                    #expect(plan.recommendedCalories <= plan.roundedMaintenance)
                    #expect(plan.goals.facts.isValid)
                }
            }
        }
    }

    @Test func noDeficitWhenUnderweightOrYoung() {
        let thin = EnergyPlan(profile: profile(objective: .lose, rate: 0.5), kilograms: 55, today: today)
        #expect(thin.objective == .maintain && thin.limits == [.underweight])
        let young = EnergyPlan(
            profile: profile(birthYear: 2010, objective: .lose, rate: 0.5), kilograms: 80, today: today)
        #expect(young.objective == .maintain && young.limits == [.minor])
        #expect(young.adjustment == 0 && young.zone == nil && young.alternative == nil)
    }

    @Test func stopsAtTheTarget() {
        let reached = EnergyPlan(profile: profile(objective: .lose, rate: 0.5, target: 80), kilograms: 79.9, today: today)
        #expect(reached.limits == [.targetReached] && reached.objective == .maintain)
        let tooLow = EnergyPlan(profile: profile(objective: .lose, rate: 0.5, target: 50), kilograms: 80, today: today)
        #expect(tooLow.limits == [.targetTooLow] && tooLow.objective == .lose)
        let gained = EnergyPlan(profile: profile(objective: .gain, rate: 0.25, target: 80), kilograms: 81, today: today)
        #expect(gained.limits == [.targetReached])
    }

    @Test func learnedOffsetMovesMaintenance() {
        var learned = profile()
        learned.maintenanceOffset = -200
        #expect(abs(EnergyPlan(profile: learned, kilograms: 80, today: today).maintenance - 2_559) < 0.001)
        learned.maintenanceOffset = -5_000
        #expect(EnergyPlan(profile: learned, kilograms: 80, today: today).maintenance == 1_780)
    }

    @Test func validatesProfiles() {
        #expect(profile().isValid(on: today))
        #expect(!profile(birthYear: 2020).isValid(on: today))
        #expect(!profile(height: 18).isValid(on: today))
        #expect(!profile(target: 5).isValid(on: today))
        #expect(profile(objective: .lose, rate: 2.5).isValid(on: today))
        #expect(!profile(objective: .lose, rate: 2.55).isValid(on: today))
    }
}

@Suite struct PaceTests {
    @Test(arguments: [
        (0.1, PaceZone.moderate), (0.25, .moderate), (0.55, .moderate), (0.6, .demanding), (0.2 * 3, .demanding),
        (0.75, .demanding), (1, .demanding), (1.05, .aggressive), (2.5, .aggressive),
    ])
    func zones(rate: Double, expected: PaceZone) {
        #expect(PaceZone(rate: rate) == expected)
    }

    @Test func customStepsAreExact() {
        #expect(CustomPace.rates == 0.1...2.5)
        #expect(CustomPace.rate(step: 12) == 0.6 && CustomPace.rate(step: 20) == 1)
        for step in CustomPace.steps { #expect(CustomPace.step(for: CustomPace.rate(step: step)) == step) }
        #expect(CustomPace.step(for: 0) == 2 && CustomPace.step(for: 99) == 50 && CustomPace.step(for: .nan) == 2)
    }

    @Test func estimatesTheDuration() throws {
        let steady = try #require(GoalDuration(from: 90, to: 80, weeklyRate: 0.5))
        #expect(steady.weeks == 20 && abs(steady.months - 4.6) < 0.01)
        #expect(GoalDuration(from: 90, to: 80, weeklyRate: 1)?.weeks == 10)
        #expect(GoalDuration(from: 85, to: 80, weeklyRate: 0.5)?.weeks == 10, "A new weight shortens it")
        #expect(GoalDuration(from: 60, to: 65, weeklyRate: 0.25)?.weeks == 20, "Gaining")
        #expect(GoalDuration(from: 80, to: 80, weeklyRate: 0.5) == nil)
        #expect(GoalDuration(from: 90, to: 80, weeklyRate: 0) == nil)
    }

    @Test func durationIsTheSameInPounds() throws {
        let unit = WeightUnit.pounds
        let duration = try #require(
            GoalDuration(from: unit.toKilograms(200), to: unit.toKilograms(180), weeklyRate: unit.toKilograms(1)))
        #expect(abs(duration.weeks - 20) < 1e-9)
    }
}

@Suite struct WaterUnitTests {
    @Test func converts() {
        #expect(WaterUnit.glasses.toMilliliters(8) == 2_000)
        #expect(WaterUnit.liters.fromMilliliters(1_500) == 1.5)
        #expect(WaterUnit(rawValue: "ml") == .milliliters && WaterUnit(rawValue: "") == nil)
    }
}

@Suite struct BodyMassTests {
    @Test func index() {
        #expect(abs(BodyMass.index(kilograms: 80, heightCm: 180) - 24.691) < 0.001)
        #expect(abs(BodyMass.index(kilograms: 50, heightCm: 160) - 19.531) < 0.001)
        #expect(BodyMass.index(kilograms: 80, heightCm: 0) == 0)
    }

    @Test(arguments: [
        (18.4, BodyMass.Category.underweight), (18.5, .healthy), (24.9, .healthy), (25, .overweight),
        (29.9, .overweight), (30, .obesityOne), (34.9, .obesityOne), (35, .obesityTwo), (39.9, .obesityTwo),
        (40, .obesityThree),
    ])
    func categories(bmi: Double, expected: BodyMass.Category) {
        #expect(BodyMass.Category(bmi: bmi) == expected)
    }

    @Test func boundsMatchTheCategories() {
        for category in BodyMass.Category.allCases.dropFirst() {
            #expect(category.lowerBound.map(BodyMass.Category.init(bmi:)) == category)
        }
        #expect(BodyMass.Category.underweight.lowerBound == nil)
    }

    @Test func healthyRange() {
        let range = BodyMass.healthyRange(heightCm: 180)
        #expect(abs(range.lowerBound - 59.94) < 0.001)
        #expect(abs(range.upperBound - 81) < 0.001)
    }

    @Test func feetAndInches() {
        let tall = HeightUnit.feetAndInches(180), round = HeightUnit.feetAndInches(182.9)
        #expect(tall.feet == 5 && tall.inches == 11)
        #expect(round.feet == 6 && round.inches == 0)
        #expect(abs(HeightUnit.centimeters(feet: 5, inches: 11) - 180.34) < 0.001)
    }
}

@Suite struct WeightTrendTests {
    func line(_ values: [(Int, Double)]) -> WeightTrendline {
        WeightTrendline(values.map { WeightPoint(day: today.adding(days: $0.0), kilograms: $0.1) })
    }

    /// Loses 0.1 kg a day with a repeating wobble.
    var losing: [(Int, Double)] {
        (-60...0).map { ($0, 80 - Double($0) * 0.1 + [0.6, -0.4, 0.2, -0.6, 0.2][(-$0) % 5]) }
    }

    @Test func smoothsDailyNoise() {
        let spike = line((-20...0).map { ($0, $0 == -3 ? 83 : 80) })
        #expect(spike.points.map(\.kilograms).max()! < 80.31)
        #expect(line([]).current == nil)
        #expect(line([(0, 80)]).current == 80)
    }

    @Test func longGapsTrustTheNewValue() {
        let points = line([(-60, 90), (0, 80)]).points
        #expect(abs(points[1].kilograms - 80) < 0.05)
    }

    @Test func measuresChanges() throws {
        let trend = line(losing)
        #expect(abs(try #require(trend.change(days: 30, today: today)) + 3) < 0.35)
        #expect(abs(try #require(trend.change(days: 7, today: today)) + 0.7) < 0.35)
        #expect(trend.change(days: 90, today: today) == nil, "The history is only 60 days long")
        #expect(line([(-40, 80), (-35, 79)]).change(days: 30, today: today) == nil)
    }

    @Test func interpolatesBetweenWeighIns() {
        let trend = line([(-10, 80), (0, 80)])
        #expect(trend.value(on: today.adding(days: -4)) == 80)
        #expect(trend.value(on: today.adding(days: -11)) == nil)
    }

    @Test func projectsTheTarget() throws {
        let trend = line(losing)
        let projection = try #require(trend.projection(to: 76, today: today))
        #expect(abs(projection.weeklyRate + 0.7) < 0.06)
        #expect((35...55).contains(today.days(until: projection.day)))
        #expect(trend.projection(to: 90, today: today) == nil, "Moving away from the target")
        #expect(line([(-3, 80), (0, 79)]).projection(to: 75, today: today) == nil, "Too little data")
        #expect(line((-28...0).map { ($0, 80) }).projection(to: 75, today: today) == nil, "Standing still")
    }

    @Test func goalProgress() {
        let halfway = WeightGoalProgress(start: 90, current: 85, target: 80)
        #expect(halfway.fraction == 0.5 && halfway.remaining == -5 && !halfway.isReached)
        #expect(WeightGoalProgress(start: 90, current: 92, target: 80).fraction == 0)
        #expect(WeightGoalProgress(start: 60, current: 66, target: 65).isReached)
        #expect(WeightGoalProgress(start: 60, current: 63, target: 66).fraction == 0.5)
    }
}

@Suite struct AdaptiveEnergyTests {
    func totals(_ days: ClosedRange<Int>, kcal: (Int) -> Double) -> [DayKey: NutritionFacts] {
        Dictionary(uniqueKeysWithValues: days.map {
            (today.adding(days: -$0), NutritionFacts(calories: kcal($0), protein: 0, carbs: 0, fat: 0))
        })
    }

    func weights(perDay: Double, every step: Int = 2) -> [WeightPoint] {
        stride(from: 28, through: 0, by: -step).map {
            WeightPoint(day: today.adding(days: -$0), kilograms: 80 - Double($0) * perDay + ($0 % 4 == 0 ? 0.3 : -0.3))
        }
    }

    func evaluate(_ totals: [DayKey: NutritionFacts], _ weights: [WeightPoint]) -> AdaptiveEnergy.Status {
        AdaptiveEnergy.evaluate(totals: totals, weights: weights, basal: 1_780, today: today)
    }

    @Test func findsRealMaintenance() throws {
        // Eating 2,200 while losing 0.05 kg a day means 385 kcal a day more are spent.
        guard case .ready(let result) = evaluate(totals(1...28) { _ in 2_200 }, weights(perDay: -0.05)) else {
            Issue.record("Expected a result")
            return
        }
        #expect(abs(result.maintenance - 2_585) < 60)
        #expect(result.loggedDays == 28)
    }

    @Test func waitsForEnoughData() {
        let month = totals(1...28) { _ in 2_200 }
        for status in [
            evaluate(totals(1...10) { _ in 2_200 }, weights(perDay: 0)),
            evaluate(month, weights(perDay: 0, every: 10)), evaluate([:], []),
            evaluate(month.filter { $0.key.rawValue % 3 != 0 }, weights(perDay: 0)),
        ] {
            guard case .collecting = status else {
                Issue.record("Expected more data to be needed, got \(status)")
                return
            }
        }
    }

    @Test func ignoresUnfinishedDaysAndToday() throws {
        var days = totals(1...28) { $0 == 5 ? 300 : $0 == 9 ? 6_000 : 2_200 }
        days[today] = NutritionFacts(calories: 100, protein: 0, carbs: 0, fat: 0)
        guard case .ready(let result) = evaluate(days, weights(perDay: 0)) else {
            Issue.record("Expected a result")
            return
        }
        #expect(abs(result.averageIntake - 2_200) < 0.001)
        #expect(result.loggedDays == 26)
    }

    @Test func rejectsContradictions() {
        #expect(evaluate(totals(1...28) { _ in 900 }, weights(perDay: 0)) == .implausible)
    }

    @Test func correctsInSmallSteps() {
        func correction(_ maintenance: Double, estimate: Double = 2_500, last: DayKey? = nil) -> Double? {
            AdaptiveEnergy(
                averageIntake: 2_200, weeklyChange: 0, maintenance: maintenance, loggedDays: 28, weighIns: 14,
                period: 28
            ).suggestedCorrection(to: estimate, lastChange: last, today: today)
        }
        #expect(correction(2_450) == nil)
        #expect(correction(2_350) == -150)
        #expect(correction(1_900) == -200)
        #expect(correction(3_000) == 200)
        #expect(correction(1_900, last: today.adding(days: -5)) == nil)
        #expect(correction(1_900, last: today.adding(days: -14)) == -200)
    }
}

@Suite struct WeeklySummaryTests {
    let goals = DailyGoals(calories: 2_000, protein: 120, carbs: 200, fat: 70, fiber: 28)

    func totals(_ days: ClosedRange<Int>, _ facts: (DayKey) -> NutritionFacts) -> [DayKey: NutritionFacts] {
        Dictionary(uniqueKeysWithValues: days.map { today.adding(days: -$0) }.map { ($0, facts($0)) })
    }

    @Test func countsStreaks() {
        let days = Set((1...4).map { today.adding(days: -$0) })
        #expect((days).streak(endingOn: today) == 4)
        #expect((days.union([today])).streak(endingOn: today) == 5)
        #expect(Set([today.adding(days: -2)]).streak(endingOn: today) == 0)
    }

    @Test func noticesProteinAndFibre() {
        let summary = WeeklySummary(
            totals: totals(1...7) { _ in .init(calories: 2_000, protein: 70, carbs: 250, fat: 70, fiber: 12) },
            goals: goals, today: today)
        #expect(summary.loggedDays == 7 && summary.streak == 7)
        #expect(summary.insights == [.lowProtein(average: 70, target: 120), .lowFiber(average: 12, target: 28)])
    }

    @Test func staysQuietWithoutData() {
        let few = WeeklySummary(
            totals: totals(1...2) { _ in .init(calories: 900, protein: 10, carbs: 0, fat: 0) }, goals: goals, today: today)
        #expect(few.insights.isEmpty && few.average != nil)
        #expect(WeeklySummary(totals: [:], goals: nil, today: today).average == nil)
    }

    @Test func comparesWeekendsAndWeeks() {
        #expect(today.isWeekend && !today.adding(days: -2).isWeekend)
        let summary = WeeklySummary(
            totals: totals(1...28) {
                .init(calories: $0.isWeekend ? 2_700 : 2_000, protein: 130, carbs: 200, fat: 70, fiber: 30)
            }, goals: goals, today: today)
        #expect(summary.insights == [.weekendHigher(700)])
    }
}

@Suite struct ReminderPlanTests {
    @Test func skipsWhatIsDone() {
        let plan = ReminderPlan(meals: 20 * 60, weight: 8 * 60, weightWeekday: 1)
        let open = plan.reminders(today: today, minutesNow: 7 * 60, mealsDone: false, weightDone: false)
        #expect(open.count { $0.kind == .meals } == 14)
        #expect(open.filter { $0.kind == .weight }.map(\.day) == [today, today.adding(days: 7)])
        let done = plan.reminders(today: today, minutesNow: 7 * 60, mealsDone: true, weightDone: true)
        #expect(!done.contains { $0.day == today })
        #expect(done.count == 14)
        #expect(plan.reminders(today: today, minutesNow: 21 * 60, mealsDone: false, weightDone: false).first?.day != today)
        #expect(ReminderPlan(meals: nil, weight: nil, weightWeekday: 1)
            .reminders(today: today, minutesNow: 0, mealsDone: false, weightDone: false).isEmpty)
    }
}

@Suite struct HabitReminderTests {
    @Test func staysWithinTheLimitOfTheSystem() {
        let habits = (0..<8).map { ReminderPlan.Habit(id: UUID(), minutes: 600 + $0, isDoneToday: $0 == 0) }
        let plan = ReminderPlan(meals: 20 * 60, weight: 8 * 60, weightWeekday: 1, habits: habits)
        let reminders = plan.reminders(today: today, minutesNow: 0, mealsDone: false, weightDone: false)
        #expect(reminders.count == ReminderPlan.capacity)
        #expect(Set(reminders.map(\.id)).count == reminders.count)
        #expect(reminders.count { $0.kind == .meals } == 14, "Habits never push out the other reminders")
        #expect(!reminders.contains { $0.kind == .habit(habits[0].id) && $0.day == today }, "Already done")
        for habit in habits {
            #expect(reminders.contains { $0.kind == .habit(habit.id) && $0.day == today.adding(days: 1) })
        }
        #expect(ReminderPlan(meals: nil, weight: nil, weightWeekday: 1).isEmpty && !plan.isEmpty)
    }
}

@Suite struct HabitProgressTests {
    @Test func completion() {
        let steps = HabitProgress(value: 4_000, target: 8_000), walk = HabitProgress(value: 45, target: 30)
        #expect(steps.fraction == 0.5 && !steps.isDone)
        #expect(walk.fraction == 1 && walk.isDone)
        #expect([steps, walk].completion == 0.75)
        #expect([HabitProgress]().completion == 0)
        #expect(HabitProgress(value: 0, target: 0).isDone == false)
    }

    @Test func smallStepsReachTheTarget() {
        let value = (0..<10).reduce(0.0) { sum, _ in sum + 0.1 }
        #expect(value != 1 && HabitProgress(value: value, target: 1).isDone)
    }
}

@Suite struct ActivityEquivalentTests {
    @Test func minutesFollowWeightAndIntensity() {
        // 300 kcal at 80 kg: 59.2, 33.1 and 26.5 minutes.
        let result = ActivityEquivalent.equivalents(calories: 300, kilograms: 80, age: 30)
        #expect(result.map(\.activity) == [.walking, .cycling, .running])
        #expect(result.map(\.minutes) == [60, 35, 25])
        // 60 kcal at 80 kg: 11.8, 6.6 and 5.3 minutes.
        #expect(ActivityEquivalent.equivalents(calories: 60, kilograms: 80, age: 30).map(\.minutes) == [10, 7, 5])
    }

    @Test func leavesOutWhatWouldMislead() {
        #expect(ActivityEquivalent.equivalents(calories: 30, kilograms: 80, age: 30).isEmpty)
        #expect(ActivityEquivalent.equivalents(calories: 300, kilograms: 80, age: 17).isEmpty)
        #expect(ActivityEquivalent.equivalents(calories: 300, kilograms: 0, age: 30).isEmpty)
        #expect(ActivityEquivalent.equivalents(calories: .nan, kilograms: 80, age: 30).isEmpty)
        // Walking would take 197 minutes, running 88.
        #expect(
            ActivityEquivalent.equivalents(calories: 1_000, kilograms: 80, age: 30).map(\.activity) == [.cycling, .running])
    }
}

@Suite struct TargetAdviceTests {
    let collecting = AdaptiveEnergy.Status.collecting(loggedDays: 3, neededDays: 21, weighIns: 1, neededWeighIns: 8)

    func advice(
        kilograms: Double, goal: Double, recommended: Bool = true, daysAgo: Int = 30,
        status: AdaptiveEnergy.Status? = nil
    ) -> TargetAdvice? {
        let body = profile(objective: .lose, rate: 0.5, target: 75)
        return TargetAdvice.evaluate(
            profile: body, plan: EnergyPlan(profile: body, kilograms: kilograms, today: today), kilograms: kilograms,
            goals: DailyGoals(calories: goal, protein: 0, carbs: 0, fat: 0), isRecommended: recommended,
            lastChange: today.adding(days: -daysAgo), status: status ?? collecting, today: today)
    }

    @Test func followsWeight() {
        #expect(advice(kilograms: 80, goal: 2_210) == nil)
        #expect(advice(kilograms: 76, goal: 2_210) == .weightChanged)
        #expect(advice(kilograms: 76, goal: 2_210, daysAgo: 3) == nil)
        #expect(advice(kilograms: 75, goal: 2_210, daysAgo: 3) == .targetReached)
    }

    @Test func explainsTheCorrectedCalculation() {
        func advice(_ goal: Double, rate: Double) -> TargetAdvice? {
            let body = profile(birthYear: 1979, activity: .sedentary, objective: .lose, rate: rate, target: 90)
            return TargetAdvice.evaluate(
                profile: body, plan: EnergyPlan(profile: body, kilograms: 132, today: today), kilograms: 132,
                goals: DailyGoals(calories: goal, protein: 0, carbs: 0, fat: 0), isRecommended: true,
                lastChange: today.adding(days: -1), status: collecting, today: today)
        }
        #expect(advice(1_990, rate: 1) == .calculationCorrected)
        #expect(advice(1_990, rate: 0.75) == .calculationCorrected)
        #expect(advice(2_110, rate: 0.5) == nil)
        #expect(advice(1_560, rate: 1) == nil)
        #expect(advice(1_560, rate: 2) == nil, "The safer target was accepted")
    }

    @Test func leavesManualTargetsAlone() {
        #expect(advice(kilograms: 70, goal: 1_800, recommended: false) == nil)
    }

    @Test func usesTheDiary() {
        let result = AdaptiveEnergy(
            averageIntake: 2_200, weeklyChange: -0.2, maintenance: 2_400, loggedDays: 28, weighIns: 14, period: 28)
        #expect(advice(kilograms: 80, goal: 2_210, status: .ready(result))
            == .correctMaintenance(by: -200, evidence: result))
    }
}
