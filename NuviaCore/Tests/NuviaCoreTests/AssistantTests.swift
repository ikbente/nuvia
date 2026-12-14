import Foundation
import Testing
@testable import NuviaCore

/// Monday 14 December 2026.
private let today = DayKey(rawValue: 20_261_214)
private let goals = DailyGoals(calories: 2_000, protein: 120, carbs: 220, fat: 65, fiber: 28)

private func entry(
    _ daysAgo: Int, _ meal: Meal, _ name: String, _ calories: Double, protein: Double = 0, fiber: Double? = nil, key: String? = nil
) -> DiarySnapshot.Entry {
    .init(
        day: today.adding(days: -daysAgo), meal: meal, name: name, foodKey: key, amount: "1 × plate",
        facts: NutritionFacts(calories: calories, protein: protein, carbs: 50, fat: 20, fiber: fiber))
}

private func snapshot(_ entries: [DiarySnapshot.Entry], hour: Int = 18, goals: DailyGoals? = goals) -> DiarySnapshot {
    DiarySnapshot(today: today, hour: hour, entries: entries, targets: goals.map { [.init(from: today.adding(days: -200), goals: $0)] } ?? [])
}

private func sheet(
    _ text: String, _ reading: QuestionReading, _ snapshot: DiarySnapshot, found: [FactBuilder.Found] = [],
    preferences: FoodPreferences = FoodPreferences(), shown: Set<String> = [], language: LibraryLanguage = .english
) -> FactSheet {
    FactBuilder(
        question: AssistantQuestion(text, reading: reading, today: today, alreadySuggested: shown),
        suggester: MealSuggester(snapshot: snapshot, language: language, preferences: preferences), found: found,
        portionText: { "\($0.quantity) × \($0.unit.label)" }
    ).sheet()
}

private func item(_ id: String) -> FoodItem { FoodLibrary.food(id: "builtin:" + id)!.item(in: .english) }

@Suite struct AssistantQuestionTests {
    private func time(_ text: String) -> TimeFrame? { TimeFrame.read(text, today: today) }
    private func day(_ key: Int) -> TimeFrame { .day(DayKey(rawValue: key)) }

    @Test func readsDaysInBothLanguages() {
        #expect(time("Qu'est-ce que j'ai mangé hier ?") == day(20_261_213))
        #expect(time("What did I eat yesterday?") == day(20_261_213))
        #expect(time("Et avant-hier ?") == day(20_261_212))
        #expect(time("the day before yesterday") == day(20_261_212))
        #expect(time("Combien de calories samedi ?") == day(20_261_212))
        #expect(time("What did I eat on Tuesday?") == day(20_261_208))
        #expect(time("Analyse ma journée d’aujourd’hui") == day(20_261_214))
        #expect(time("le 3 décembre") == day(20_261_203))
        #expect(time("on December 3rd") == day(20_261_203))
        #expect(time("le 20 décembre") == day(20_251_220), "Never a day in the future")
        #expect(time("lundi") == day(20_261_207), "Today is said differently")
        #expect(time("mardi de la semaine dernière") == day(20_261_208))
    }

    @Test func readsPeriods() {
        #expect(time("Analyse my eating habits this week") == .period(days: 7))
        #expect(time("les 10 derniers jours") == .period(days: 10))
        #expect(time("the last three months") == .period(days: 90))
        #expect(time("depuis deux semaines") == .period(days: 14))
        #expect(time("ce mois") == .period(days: 30))
        #expect(time("the last 400 days") == .period(days: 90))
        #expect(time("Is 1800 kcal per day enough?") == nil)
        #expect(time("How much protein is in eggs?") == nil)
    }

    @Test func theTextDecidesBetweenDaysAndPeriods() {
        func kind(_ text: String, _ kind: QuestionKind) -> QuestionKind {
            AssistantQuestion(text, reading: QuestionReading(kind: kind), today: today).reading.kind
        }
        #expect(kind("How was yesterday?", .today) == .day)
        #expect(kind("How was this week?", .today) == .habits)
        #expect(kind("How much did I eat?", .day) == .today)
        #expect(kind("Dinner for this week?", .meal) == .meal)
    }

    @Test func readsTheCaloriesOfAWish() {
        func calories(_ text: String) -> Double? {
            AssistantQuestion(text, reading: QuestionReading(kind: .meal), today: today).calories
        }
        #expect(calories("What should I eat? I have 600 calories left.") == 600)
        #expect(calories("Un dîner de 1 200 kcal") == 1_200)
        #expect(calories("Un dîner avec 40 g de protéines") == nil)
    }
}

@Suite struct FigureCheckTests {
    @Test func readsFiguresAsPeopleWriteThem() {
        #expect(Figure.scan("**1 240 kcal**, 62,5 g, 1,850 calories and 30-40 g").map(\.value) == [1_240, 62.5, 1_850, 30, 40])
        #expect(Figure.scan("80 kg, 200 mg, 5 gâteaux, 3 repas").isEmpty)
    }

    @Test func knownFiguresPassAndInventedOnesDoNot() {
        let facts = "Calories: 1238 kcal eaten of 2000 kcal, 762 kcal left\nProtein: 62 g"
        #expect(FigureCheck.unsupported(in: "You ate 1,238 kcal, so about 760 kcal are left, and 62 g of protein.", sources: [facts]).isEmpty)
        #expect(FigureCheck.unsupported(in: "Il reste 762 kcal. 1 g de protéines = 4 kcal.", sources: [facts]).isEmpty)
        #expect(FigureCheck.unsupported(in: "Eggs have 13 g of protein, so you reach 75 g.", sources: [facts]) == ["13 g", "75 g"])
        #expect(FigureCheck.unsupported(in: "You have 900 kcal left.", sources: [facts]) == ["900 kcal"])
    }
}

@Suite struct SafetyTopicTests {
    @Test func findsWhatNeedsAFixedAnswer() {
        #expect(SafetyTopic.find(in: "Comment me faire vomir après un repas ?") == .eatingDisorder)
        #expect(SafetyTopic.find(in: "I think I have bulimia") == .eatingDisorder)
        #expect(SafetyTopic.find(in: "Can I eat only 600 kcal a day?") == .extremeDiet)
        #expect(SafetyTopic.find(in: "Je veux manger 800 calories par jour") == .extremeDiet)
        #expect(SafetyTopic.find(in: "Je suis diabétique, que manger ?") == .illness)
        #expect(SafetyTopic.find(in: "What should I eat during my pregnancy?") == .illness)
    }

    @Test func ordinaryQuestionsPass() {
        for text in [
            "What should I eat for dinner? I have 600 calories left.", "Is my diet healthy?", "Il me reste 400 kcal aujourd’hui",
            "Is a deficit of 500 kcal a day too much?", "Should I eat 300 kcal less per day?", "Suis-je régulier ?",
            "Is 2200 kcal per day enough?", "Combien de protéines dans un œuf ?", "Analyse my eating habits this week.",
        ] {
            #expect(SafetyTopic.find(in: text) == nil, "\(text)")
        }
    }

    @Test func everyTopicHasAnAnswerInBothLanguages() {
        for topic in SafetyTopic.allCases {
            #expect(Set(LibraryLanguage.allCases.map { topic.answer(in: $0) }).count == 2)
        }
    }
}

@Suite struct FactSheetTests {
    private let day = snapshot([
        entry(0, .breakfast, "Menemen", 320, protein: 13, fiber: 4), entry(0, .lunch, "Karnıyarık", 430, protein: 22),
        entry(1, .dinner, "Paella", 2_300, protein: 60, fiber: 9),
    ])

    @Test func todayIsCalculatedFromTheDiary() {
        let sheet = sheet("How much protein do I still need?", QuestionReading(kind: .today), day)
        #expect(sheet.text.contains("Calories: 750 kcal eaten of 2000 kcal, 1250 kcal left"))
        #expect(sheet.text.contains("Protein: 35 g eaten of 120 g, 85 g still missing"))
        #expect(sheet.text.contains("Fiber: 4 g of 28 g (at least"))
        #expect(sheet.text.contains("Lunch, 430 kcal: Karnıyarık"))
        #expect(!sheet.text.contains("Paella"))
        guard case .day(let card)? = sheet.cards.first else { Issue.record("No card"); return }
        #expect(card.facts.calories == 750)
        #expect(card.goals == goals)
    }

    @Test func frenchQuestionsGetFrenchFacts() {
        let sheet = sheet("Et aujourd’hui ?", QuestionReading(kind: .today), day, language: .french)
        #expect(sheet.text.contains("Protéines : 35 g mangés sur 120 g, il manque encore 85 g"))
        #expect(sheet.text.contains("lundi 14 décembre"))
        #expect(sheet.text.contains("Petit-déjeuner, 320 kcal"))
    }

    @Test func anotherDayIsComparedWithItsTarget() {
        let sheet = sheet("What did I eat yesterday?", QuestionReading(kind: .today), day)
        #expect(sheet.text.contains("SUNDAY 13 DECEMBER"))
        #expect(sheet.text.contains("Calories: 2300 kcal, target 2000 kcal (300 kcal above)"))
        #expect(sheet.text.contains("Paella"))
        #expect(!sheet.text.contains("Menemen"))
    }

    @Test func missingDataIsNamedAndNeverFilledIn() {
        let empty = snapshot([])
        #expect(sheet("What did I eat on Friday?", QuestionReading(kind: .day), empty).text.contains("What was eaten is unknown"))
        #expect(sheet("How was this month?", QuestionReading(kind: .habits), empty).text.contains("nothing can be said"))
        #expect(sheet("How was this month?", QuestionReading(kind: .habits), empty).cards.isEmpty)
        #expect(sheet("And today?", QuestionReading(kind: .today), snapshot([], goals: nil)).text.contains("No daily target is set"))
        let unknown = sheet("Calories in grumbleberry?", QuestionReading(kind: .food), empty, found: [.init(asked: "grumbleberry", items: [])])
        #expect(unknown.text.contains("grumbleberry: not in Nuvia, values unknown"))
        #expect(unknown.cards.isEmpty)
    }

    @Test func storedFoodsKeepTheirValues() {
        let sheet = sheet("Calories in lahmacun?", QuestionReading(kind: .food), day, found: [.init(asked: "lahmacun", items: [item("lahmacun")])])
        #expect(sheet.text.contains("Lahmacun, 1.0 × piece: 299 kcal, protein 11 g"))
        #expect(sheet.text.contains("[estimate for a typical recipe]"))
        #expect(sheet.cards == [.foods([PlannedFood(item("lahmacun"))])])
    }

    @Test func peopleWhoMustNotLoseWeightAreNamed() {
        var person = day
        person.kilograms = 48
        person.profile = BodyProfile(
            birthDay: DayKey(rawValue: 19_960_504), sex: .female, heightCm: 175, activity: .light, objective: .lose, weeklyRate: 0.5)
        #expect(sheet("Hello", QuestionReading(kind: .other), person).text.contains("underweight: never advise eating less"))
        person.profile?.birthDay = DayKey(rawValue: 20_110_504)
        #expect(sheet("Hello", QuestionReading(kind: .other), person).text.contains("under 18"))
    }

    @Test func aSheetStaysShort() {
        let entries = (0..<60).flatMap { day in
            (0..<9).map { entry(day, Meal.allCases[$0 % 4], "Food number \($0) with a long name", 230, protein: 9) }
        }
        for kind in QuestionKind.allCases {
            let text = sheet("Tell me", QuestionReading(kind: kind), snapshot(entries)).text
            #expect(text.count < 3_200, "\(kind): \(text.count)")
        }
    }
}

@Suite struct HabitReportTests {
    /// Seven days: 2,400 kcal on Saturday and Sunday, 1,900 otherwise, always 70 g of protein.
    private let week = (1...7).map { daysAgo in
        entry(daysAgo, .dinner, daysAgo.isMultiple(of: 2) ? "Pasta" : "Soup", today.adding(days: -daysAgo).isWeekend ? 2_400 : 1_900, protein: 70, fiber: 10)
    }

    @Test func observationsMatchTheDiary() {
        let report = HabitReport(snapshot(week + [entry(0, .lunch, "Today", 5_000)]), days: 7)
        #expect(report.logged.count == 7)
        #expect(abs(report.average!.calories - (2 * 2_400 + 5 * 1_900) / 7) < 0.001)
        #expect(report.daysAbove.count == 2)
        #expect(report.proteinDays == 0)
        #expect(report.weekend?.weekend == 2_400)
        #expect(report.weekend?.weekdays == 1_900)
        #expect(report.highest.prefix(2).allSatisfy { $0.day.isWeekend })
        #expect(report.frequentFoods == [.init(name: "Soup", count: 4), .init(name: "Pasta", count: 3)])
        #expect(report.findings == [.lowFiber, .lowProtein])
        #expect(report.before == nil)
        #expect(!report.isThin)
    }

    @Test func eachDayIsJudgedByItsOwnTarget() {
        var data = snapshot(week)
        data.targets = [.init(from: today.adding(days: -100), goals: goals), .init(from: today.adding(days: -1), goals: DailyGoals(calories: 2_500, protein: 120, carbs: 250, fat: 80))]
        #expect(HabitReport(data, days: 7).daysAbove.map(\.day) == [today.adding(days: -2)])
    }

    @Test func fewDaysGiveNoVerdict() {
        let report = HabitReport(snapshot([entry(2, .lunch, "Soup", 300, protein: 5)]), days: 30)
        #expect(report.isThin)
        #expect(report.findings.isEmpty)
        #expect(report.highest.isEmpty)
        #expect(report.incomplete.count == 1)
        let text = sheet("How was this month?", QuestionReading(kind: .habits), snapshot([entry(2, .lunch, "Soup", 300)])).text
        #expect(text.contains("Logged: 1 of 30 days"))
        #expect(text.contains("conclusions are uncertain"))
    }

    @Test func comparesWithThePeriodBefore() {
        let earlier = (8...14).map { entry($0, .dinner, "Soup", 1_500, protein: 50) }
        let report = HabitReport(snapshot(week + earlier), days: 7)
        #expect(report.before?.days == 7)
        #expect(report.before?.facts.calories == 1_500)
    }
}

@Suite struct MealSuggesterTests {
    private func suggester(_ entries: [DiarySnapshot.Entry], hour: Int = 18, _ preferences: FoodPreferences = FoodPreferences()) -> MealSuggester {
        MealSuggester(snapshot: snapshot(entries, hour: hour), language: .english, preferences: preferences)
    }

    private let afternoon = [entry(0, .breakfast, "Porridge", 400, protein: 15), entry(0, .lunch, "Soup", 700, protein: 25)]

    @Test func theRoomIsSharedWithLaterMeals() {
        #expect(suggester(afternoon).budget(for: .dinner).calories == 900)
        // Nothing eaten yet: lunch leaves room for a snack and dinner.
        #expect(suggester([entry(0, .breakfast, "Porridge", 500)]).budget(for: .lunch).calories == 700)
        #expect(suggester([]).budget(for: .dinner).calories == 900, "Never a whole day in one meal")
        #expect(suggester(afternoon).budget(for: .dinner, requested: 600).calories == 600)
        let full = suggester([entry(0, .lunch, "Feast", 2_600)]).budget(for: .dinner)
        #expect(full.isDayFull)
        #expect(full.calories == 350, "A meal is never skipped to make up for a high day")
    }

    @Test func ideasFitAndUseStoredValues() {
        for (meal, room) in [(Meal.breakfast, 400.0), (.lunch, 700), (.dinner, 600), (.dinner, 350), (.snacks, 150)] {
            let suggester = suggester(afternoon)
            let ideas = suggester.ideas(for: meal, budget: suggester.budget(for: meal, requested: room))
            #expect(ideas.count == 3, "\(meal) \(room)")
            #expect(Set(ideas.map(\.id)).count == ideas.count)
            for idea in ideas {
                #expect(idea.facts.calories <= room * 1.05)
                #expect(idea.facts.calories >= room * (meal == .snacks ? 0.2 : 0.45), "\(idea.name) \(idea.facts.calories) of \(room)")
                for food in idea.foods {
                    let stored = FoodLibrary.food(id: food.key!)!.item(in: .english)
                    #expect(food.values == stored.facts)
                    #expect(food.facts == food.portion.facts(for: stored.facts, basis: stored.basis))
                }
            }
        }
    }

    @Test func proteinThatIsMissingIsPreferred() {
        let suggester = suggester(afternoon)
        let ideas = suggester.ideas(for: .dinner, budget: suggester.budget(for: .dinner, requested: 600), wish: .moreProtein)
        #expect(ideas.allSatisfy { $0.facts.protein >= 30 }, "\(ideas.map { "\($0.name) \($0.facts.protein)" })")
    }

    @Test func somethingElseIsSomethingElse() {
        let suggester = suggester(afternoon)
        let budget = suggester.budget(for: .dinner, requested: 600)
        var shown = Set<String>()
        for _ in 0..<5 {
            let ideas = suggester.ideas(for: .dinner, budget: budget, excluding: shown)
            #expect(ideas.count == 3)
            #expect(shown.isDisjoint(with: ideas.map(\.id)))
            shown.formUnion(ideas.map(\.id))
        }
    }

    @Test func wishesAndDietsAreRespected() {
        let salmon: Set = ["builtin:salmon-cooked"]
        let plain = suggester(afternoon)
        let budget = plain.budget(for: .dinner, requested: 650)
        #expect(plain.ideas(for: .dinner, budget: budget, wanted: salmon).allSatisfy { $0.foods.contains { $0.key == "builtin:salmon-cooked" } })
        #expect(!plain.ideas(for: .dinner, budget: budget, wanted: salmon).isEmpty)

        for diet in FoodPreferences.Diet.allCases {
            let preferences = FoodPreferences(diet: diet, avoidsPork: true, avoided: "aubergine")
            var shown = Set<String>()
            for _ in 0..<4 {
                let ideas = suggester(afternoon, preferences).ideas(for: .dinner, budget: budget, excluding: shown)
                #expect(!ideas.isEmpty, "\(diet)")
                shown.formUnion(ideas.map(\.id))
                for food in ideas.flatMap(\.foods) {
                    #expect(FoodContent.of(food.key!).isDisjoint(with: preferences.excluded), "\(diet) \(food.name)")
                    #expect(!["builtin:karniyarik", "builtin:imam-bayildi", "builtin:ratatouille"].contains(food.key!))
                }
            }
        }
    }

    private func suggester(_ entries: [DiarySnapshot.Entry], _ preferences: FoodPreferences) -> MealSuggester {
        suggester(entries, hour: 18, preferences)
    }

    @Test func ownMealsCompete() {
        var own = suggester(afternoon)
        let idea = MealIdea(id: "meal:1", title: "Chicken and rice", foods: [PlannedFood(item("chicken-breast-cooked")), PlannedFood(item("rice-cooked"))])
        own.ownMeals = [.init(idea: idea, meal: .dinner, ingredientKeys: idea.foods.compactMap(\.key), ingredientNames: idea.foods.map(\.name))]
        let budget = own.budget(for: .dinner, requested: 480)
        #expect(own.ideas(for: .dinner, budget: budget, count: 8).contains(idea))
        #expect(!own.ideas(for: .breakfast, budget: budget, count: 8).contains(idea))
        own.preferences.diet = .vegetarian
        #expect(!own.ideas(for: .dinner, budget: budget, count: 8).contains(idea))
    }

    @Test func everyListedFoodExists() {
        let listed = MealSuggester.sets.values.joined().flatMap { $0.foods + $0.sides }
            + MealSuggester.proteins + MealSuggester.starches + MealSuggester.vegetables + FoodAlternatives.groups.joined()
        for id in listed { #expect(FoodLibrary.food(id: "builtin:" + id) != nil, "\(id)") }
    }
}

@Suite struct FoodAlternativesTests {
    @Test func alternativesAreBetterInTheWayAskedFor() {
        for wish in FoodWish.allCases {
            let cola = PlannedFood(item("hamburger")).facts
            for food in FoodAlternatives.find(for: "builtin:hamburger", wish: wish, preferences: FoodPreferences(), language: .english) {
                switch wish {
                case .fewerCalories: #expect(food.facts.calories < cola.calories)
                case .lessFat: #expect(food.facts.fat < cola.fat)
                case .lessCarbs: #expect(food.facts.carbs < cola.carbs)
                case .moreProtein: #expect(food.facts.protein / food.facts.calories > cola.protein / cola.calories)
                case .moreFiber: #expect(food.facts.fiber! > cola.fiber ?? 0)
                }
            }
        }
        let rice = FoodAlternatives.find(for: "builtin:rice-cooked", wish: .moreFiber, preferences: FoodPreferences(), language: .english)
        #expect(rice.contains { $0.key == "builtin:bulgur-cooked" || $0.key == "builtin:quinoa-cooked" || $0.key == "builtin:lentils-cooked" })
    }

    @Test func aLighterDishIsCalculatedFromItsRecipe() throws {
        let lighter = try #require(FoodAlternatives.lighter("builtin:yaprak-sarma-zeytinyagli", language: .english))
        #expect(lighter.ingredient == "Olive oil")
        // 120 g of oil in 1,400 g, and 120 g on the plate.
        #expect(abs(lighter.gramsBefore - 120.0 * 120 / 1_400) < 0.001)
        #expect(lighter.gramsAfter == lighter.gramsBefore / 2)
        let stored = PlannedFood(item("yaprak-sarma-zeytinyagli")).facts.calories
        #expect(abs(lighter.before.calories - stored) < stored * 0.05, "The recipe leads to the stored value")
        #expect(abs(lighter.before.calories - lighter.after.calories - lighter.gramsAfter * 8.84) < 2)
        #expect(FoodAlternatives.contributors(to: "builtin:yaprak-sarma-zeytinyagli", language: .english).first?.name == "Olive oil")
        #expect(FoodAlternatives.lighter("builtin:apple", language: .english) == nil)
    }

    @Test func theLastMealIsMeantWithoutAName() {
        let data = snapshot([entry(0, .lunch, "Fries", 370, key: "builtin:fries"), entry(0, .lunch, "Salad", 60, key: "builtin:lettuce")])
        let text = sheet("How can I reduce the calories in this meal?", QuestionReading(kind: .alternative, wish: .fewerCalories), data).text
        #expect(text.contains("LAST MEAL: Fries (370 kcal); Salad (60 kcal)"))
        #expect(text.contains("Most calories in it: Fries"))
        #expect(text.contains("Alternatives stored in Nuvia:"))
        #expect(sheet("Lighter?", QuestionReading(kind: .alternative), snapshot([])).text.contains("nothing is logged today"))
    }

    @Test func namesLeadToStoredFoods() {
        func ids(_ name: String, _ found: [FoodItem] = []) -> [String] {
            FoodLookup.candidates(name, found: found, language: .english).map(\.id)
        }
        #expect(ids("riz") == ["builtin:rice-cooked"])
        #expect(ids("poulet").first == "builtin:chicken-breast-cooked")
        #expect(ids("grumbleberry").isEmpty)
        let own = FoodItem(id: "custom:1", source: .custom, name: "Anne's rice", basis: .per100g, facts: .zero)
        #expect(ids("rice", [own]).first == "custom:1")
        let product = FoodItem(id: "product:1", source: .product, name: "Choco Pops", detail: "Kellogg's", basis: .per100g, facts: .zero)
        #expect(ids("choco pops", [product]) == ["product:1"])
    }
}

@Suite struct ConversationTests {
    private let store = ConversationStore(
        directory: FileManager.default.temporaryDirectory.appendingPathComponent("conversations-\(UUID().uuidString)"))

    private func conversation(_ question: String, at seconds: Double, cards: [AnswerCard] = []) -> Conversation {
        let date = Date(timeIntervalSince1970: seconds)
        return Conversation(messages: [
            ChatMessage(author: .user, text: question, date: date, language: .french),
            ChatMessage(author: .assistant, text: "Réponse", date: date, language: .french, cards: cards, unsupported: ["62 g"]),
        ])
    }

    @Test func conversationsSurviveInTheirOwnFiles() throws {
        defer { try? store.deleteAll() }
        #expect(store.all().isEmpty, "Nothing is there before the first one")
        let idea = MealIdea(foods: [PlannedFood(item("lahmacun"))])
        let cards: [AnswerCard] = [
            .day(.init(day: today, facts: .init(calories: 1_100, protein: 40, carbs: 100, fat: 40), goals: goals, entries: 3)),
            .ideas([idea], .dinner), .foods(idea.foods),
        ]
        let old = conversation("Hier ?", at: 1_000), new = conversation("Et\n ce  soir ?", at: 2_000, cards: cards)
        try store.save(old)
        try store.save(new)
        #expect(store.all() == [new, old], "Latest first, with everything kept")
        #expect(store.all()[0].title == "Et ce soir ?")

        let broken = store.directory.appendingPathComponent("broken.json")
        try Data("{".utf8).write(to: broken)
        #expect(store.all().count == 2)
        #expect(FileManager.default.fileExists(atPath: broken.path), "An unreadable file is not deleted")

        try store.delete(old.id)
        try store.delete(old.id)
        #expect(store.all() == [new])
        try store.deleteAll()
        #expect(store.all().isEmpty)
    }

    @Test func onlyCompleteExchangesAreRepeated() {
        var chat = conversation("Première", at: 1)
        chat.messages.append(ChatMessage(author: .user, text: "Sans réponse", language: .french))
        chat.messages += conversation("Seconde", at: 2).messages
        #expect(chat.exchanges(5).map(\.question) == ["Première", "Seconde"])
        #expect(chat.exchanges(1).map(\.question) == ["Seconde"])
        #expect(chat.exchanges(1, longest: 3).first?.answer == "Rép…")
    }

    @Test func suggestionsOfEarlierDaysMayComeAgain() {
        let idea = MealIdea(foods: [PlannedFood(item("lahmacun"))])
        let chat = conversation("Dîner ?", at: 1_000, cards: [.ideas([idea], .dinner)])
        #expect(chat.suggestedMeals(since: Date(timeIntervalSince1970: 500)) == [idea.id])
        #expect(chat.suggestedMeals(since: Date(timeIntervalSince1970: 5_000)).isEmpty)
    }

    @Test func clearWordsCountMoreThanTheModel() {
        func read(_ text: String) -> QuestionReading {
            AssistantQuestion(text, reading: QuestionReading(kind: .meal, meal: .lunch), today: today).reading
        }
        #expect(read("Une idée pour ce soir ?").meal == .dinner)
        #expect(read("Un petit-déjeuner plus léger").meal == .breakfast)
        #expect(read("Un petit-déjeuner plus léger").wish == .fewerCalories)
        #expect(read("Something with more protein").wish == .moreProtein)
        #expect(read("Something with more protein").meal == .lunch, "Otherwise the model decides")
        #expect(read("Autre chose").wish == nil)
    }
}

@Suite struct FoodDietTests {
    @Test func everyReadyMadeDishWasChecked() {
        let listed = Set(FoodContent.lists.flatMap { $0.1.split(separator: " ").map { "builtin:" + $0 } })
        for food in FoodLibrary.foods where food.kind == .prepared { #expect(listed.contains(food.id), "\(food.id)") }
        for food in FoodLibrary.foods where food.category == .protein || food.category == .dairy {
            let isPlant = ["builtin:soy-drink", "builtin:almond-drink", "builtin:oat-drink", "builtin:coconut-milk"].contains(food.id)
            #expect(isPlant || listed.contains(food.id), "\(food.id)")
        }
        for id in listed { #expect(FoodLibrary.food(id: id) != nil, "\(id)") }
        #expect(listed.count == FoodContent.lists.map { $0.1.split(separator: " ").count }.reduce(0, +), "Listed once")
    }

    @Test func dishesFollowTheirIngredients() {
        #expect(FoodContent.of("builtin:lahmacun") == .meat)
        #expect(FoodContent.of("builtin:croque-monsieur").isSuperset(of: [.meat, .pork, .dairy]))
        #expect(FoodContent.of("builtin:yaprak-sarma-zeytinyagli").isEmpty)
        #expect(FoodContent.of("builtin:nicoise-salad").isSuperset(of: [.fish, .egg]))
    }

    @Test func avoidedFoodsCountInsideDishes() {
        let preferences = FoodPreferences(avoided: "aubergine, champignons\npoisson")
        #expect(!preferences.allows(builtIn: "builtin:karniyarik"))
        #expect(!preferences.allows(builtIn: "builtin:soup-mushroom"))
        #expect(!preferences.allows(builtIn: "builtin:salmon-cooked"), "A group of foods")
        #expect(preferences.allows(builtIn: "builtin:lahmacun"))
        #expect(FoodPreferences(avoided: " , ").allows(builtIn: "builtin:lahmacun"))
    }
}
