import Foundation
import Testing
@testable import NuviaCore

/// Monday 14 December 2026.
private let today = DayKey(rawValue: 20_261_214)
private let goals = DailyGoals(calories: 1_900, protein: 120, carbs: 200, fat: 60, fiber: 28)

private func item(_ id: String) -> FoodItem { FoodLibrary.food(id: "builtin:" + id)!.item(in: .english) }

private func entry(_ daysAgo: Int, _ meal: Meal, _ id: String) -> DiarySnapshot.Entry {
    let food = PlannedFood(item(id))
    return .init(day: today.adding(days: -daysAgo), meal: meal, name: food.name, foodKey: food.key, amount: "1 × portion", facts: food.facts)
}

private let profile = BodyProfile(
    birthDay: DayKey(rawValue: 19_910_101), sex: .female, heightCm: 168, activity: .light, objective: .lose, weeklyRate: 0.5)

private let snapshot = DiarySnapshot(
    today: today, hour: 18, entries: [entry(0, .breakfast, "porridge"), entry(0, .lunch, "lahmacun"), entry(1, .dinner, "karniyarik")],
    targets: [.init(from: today.adding(days: -60), goals: goals)], profile: profile, kilograms: 80)

private func read(_ text: String, after previous: AnswerContext? = nil, hasIdeas: Bool = false) -> QuestionReading? {
    TurnReader.read(text, after: previous, hasIdeas: hasIdeas, today: today)
}

/// Foods a question names, as Nuvia's search would find them.
private func found(_ names: [String]) -> [FactBuilder.Found] {
    let ids = ["chicken": "chicken-breast-cooked", "salmon": "salmon-cooked", "couscous": "couscous-cooked", "poulet": "chicken-breast-cooked"]
    return names.map { FactBuilder.Found(asked: $0, items: ids[$0].map { [item($0)] } ?? []) }
}

private func sheet(
    _ text: String, _ reading: QuestionReading, preferences: FoodPreferences = FoodPreferences(), previousIdeas: [MealIdea] = [],
    language: LibraryLanguage = .english
) -> FactSheet {
    FactBuilder(
        question: AssistantQuestion(text, reading: reading, today: today, previousIdeas: previousIdeas),
        suggester: MealSuggester(snapshot: snapshot, language: language, preferences: preferences), found: found(reading.foods),
        portionText: { "\($0.quantity) × \($0.unit.label)" }
    ).sheet()
}

@Suite struct TurnReaderTests {
    @Test func smallTalkReadsNoData() {
        for text in ["Hello", "Hello!", "Hi, how are you?", "How are you?", "Thanks.", "Thank you so much", "Okay.", "Bonjour", "Salut, ça va ?", "Merci beaucoup !", "No thanks", "Bye"] {
            #expect(read(text)?.kind == .chat, "\(text)")
        }
        #expect(read("Hello, what can I eat for dinner?") == nil, "More than a greeting")
        let facts = sheet("Hello", QuestionReading(kind: .chat), preferences: FoodPreferences(avoidsPork: true, avoidsAlcohol: true))
        #expect(facts.lines.isEmpty)
        #expect(facts.cards.isEmpty)
    }

    @Test func yesFollowsTheOffer() {
        let offered = AnswerContext(kind: .today, offer: AnswerContext.offer(in: "You have 900 kcal left. Would you like a dinner idea?"))
        #expect(offered.offer == .init(kind: .meal, meal: .dinner))
        #expect(read("Yes", after: offered)?.kind == .meal)
        #expect(read("Yes please", after: offered)?.meal == .dinner)
        #expect(read("Oui, volontiers", after: offered)?.kind == .meal)
        #expect(read("Okay", after: offered)?.kind == .meal)
        #expect(read("No thanks", after: offered)?.kind == .chat)

        #expect(read("Yes")?.kind == .clarify, "Nothing was offered")
        let unclear = AnswerContext(kind: .today, offer: AnswerContext.offer(in: "That is all for today. Anything else?"))
        #expect(read("Yes", after: unclear)?.kind == .clarify)
        #expect(read("Okay", after: AnswerContext(kind: .today))?.kind == .chat)
    }

    @Test func readsOffersInBothLanguages() {
        #expect(AnswerContext.offer(in: "Voulez-vous une version plus légère ?")?.kind == .alternative)
        #expect(AnswerContext.offer(in: "Shall I look at your week?")?.kind == .habits)
        #expect(AnswerContext.offer(in: "Voulez-vous une idée de collation ?") == .init(kind: .meal, meal: .snacks))
        #expect(AnswerContext.offer(in: "Lentils have a lot of fiber.") == nil)
    }

    @Test func followUpsKeepTheSubject() {
        let day = AnswerContext(kind: .today)
        #expect(read("What about yesterday?", after: day)?.kind == .today)
        #expect(read("Et hier ?", after: day)?.kind == .today)
        #expect(read("And this week?", after: day)?.kind == .today)
        #expect(read("What should I eat tonight?", after: day) == nil, "A new subject goes to the model")
        let question = AssistantQuestion("What about yesterday?", reading: read("What about yesterday?", after: day)!, today: today)
        #expect(question.reading.kind == .day)
        #expect(question.time == .day(today.adding(days: -1)))

        let meal = AnswerContext(kind: .meal, meal: .dinner, calories: 600)
        #expect(read("Can you make it higher in protein?", after: meal, hasIdeas: true)?.edit == .wish(.moreProtein))
        #expect(read("Can you make it higher in protein?", after: meal, hasIdeas: true)?.calories == 600, "The 600 kcal still count")
        #expect(read("Make it cheaper", after: meal, hasIdeas: true)?.edit == .cheaper)
        #expect(read("Replace the beef with chicken", after: meal, hasIdeas: true)?.edit == .replace("beef", with: "chicken"))
        #expect(read("Remplace le bœuf par du poulet", after: meal, hasIdeas: true)?.edit == .replace("boeuf", with: "poulet"))
        #expect(read("Can you replace the beef?", after: meal, hasIdeas: true)?.edit == .replace("beef", with: nil))
        #expect(read("Mets du poulet à la place du bœuf", after: meal, hasIdeas: true)?.edit == .replace("boeuf", with: "poulet"))
        #expect(read("How many calories does that have?", after: meal, hasIdeas: true)?.kind == .suggestion)
        #expect(read("Calculate the new totals", after: meal, hasIdeas: true)?.kind == .suggestion)
        #expect(read("Something else", after: meal, hasIdeas: true).map { $0.kind == .meal && $0.edit == nil } == true)
        #expect(read("And for lunch?", after: meal, hasIdeas: true)?.meal == .lunch)

        let weight = AnswerContext(kind: .weight, question: "How much would I lose in 30 days at 1560 kcal a day?")
        let more = read("And in 60 days?", after: weight)
        #expect(more?.kind == .weight)
        #expect(more?.continues == weight.question)
    }

    @Test func questionsAboutTheAppAndTheProfile() {
        for text in [
            "Can you see my diary and profile?", "When calculating things, are you calculating through Nuvia or guessing?",
            "Are you using Nuvia's database or guessing?", "Where do the nutritional values come from?", "How do you calculate my calories?",
            "Who are you?", "What information do you know about my nutrition?", "Tu vois mon journal ?", "D'où viennent les valeurs ?",
        ] {
            #expect(read(text)?.kind == .app, "\(text)")
        }
        for text in ["What is my daily calorie target?", "What is my current goal?", "Quel est mon objectif ?"] {
            #expect(read(text)?.kind == .profile, "\(text)")
        }
        for text in ["Am I close to my calorie target?", "How many calories have I eaten?", "What is protein?", "Is couscous a good source of carbohydrates?"] {
            #expect(read(text) == nil, "\(text) is left to the model")
        }
    }
}

@Suite struct ContextualFactsTests {
    @Test func eachKindGetsOnlyItsData() {
        let preferences = FoodPreferences(avoidsPork: true, avoidsAlcohol: true)
        let today = sheet("How much have I eaten today?", QuestionReading(kind: .today), preferences: preferences).text
        #expect(today.contains("Calories: "))
        #expect(!today.contains("no pork"), "Preferences only matter for suggestions")
        #expect(!today.contains("Goal of the user"))
        #expect(sheet("What could I eat?", QuestionReading(kind: .meal), preferences: preferences).text.contains("no pork"))

        #expect(sheet("What is protein?", QuestionReading(kind: .knowledge)).lines.isEmpty, "General questions read no diary")
        let couscous = sheet("Is couscous a good source of carbohydrates?", QuestionReading(kind: .knowledge, foods: ["couscous"])).text
        #expect(couscous.contains("Couscous"))
        #expect(!couscous.contains("TODAY"))
    }

    @Test func profileFactsAreTheStoredOnes() {
        let facts = sheet("What is my daily calorie target?", QuestionReading(kind: .profile)).text
        #expect(facts.contains("Daily target: 1900 kcal, protein 120 g"))
        #expect(facts.contains("Goal: lose weight, 0.5 kg a week"))
        #expect(facts.contains("Current weight: 80 kg"))
        #expect(!facts.contains("Calories: "), "Not today's diary")
    }

    @Test func appFactsDescribeTheRealWork() {
        let facts = sheet("Can you see my diary?", QuestionReading(kind: .app)).text
        #expect(facts.contains("Nuvia’s own code adds up calories"))
        #expect(facts.contains("The language model does not calculate"))
        #expect(facts.contains("Diary: 3 entries on 2 days in the last 180 days, 2 today."))
        #expect(facts.contains("Daily calorie target today: 1900 kcal"))
        let empty = FactBuilder(
            question: AssistantQuestion("Tu vois mon journal ?", reading: QuestionReading(kind: .app), today: today),
            suggester: MealSuggester(snapshot: DiarySnapshot(today: today, hour: 9), language: .french, preferences: FoodPreferences()),
            portionText: { "\($0.quantity)" }
        ).sheet().text
        #expect(empty.contains("Journal : aucune entrée sur les 180 derniers jours."), "An empty diary is said to be empty, after looking")
        #expect(empty.contains("Aucun objectif quotidien n’est défini."))
    }
}

@Suite struct MealEditTests {
    private let suggester = MealSuggester(snapshot: snapshot, language: .english, preferences: FoodPreferences())
    private let plate = MealIdea(
        id: "plate", title: "Chicken and rice",
        foods: [PlannedFood(item("chicken-breast-cooked")), PlannedFood(item("rice-cooked")), PlannedFood(item("broccoli"))])

    @Test func moreProteinChangesTheSameMeal() throws {
        let changed = try #require(suggester.edited(plate, wish: .moreProtein, meal: .dinner))
        #expect(changed.facts.protein > plate.facts.protein + 3)
        #expect(changed.foods.map(\.name) == plate.foods.map(\.name), "Same foods, other amounts")
        #expect(changed.foods[1].portion.quantity == plate.foods[1].portion.quantity / 2)
        #expect(changed.facts == changed.foods.map(\.facts).total(), "Totals are recalculated")
    }

    @Test func replacingKeepsTheRestAndRecalculates() throws {
        let changed = try #require(suggester.replacing("chicken", in: plate, with: item("salmon-cooked")))
        #expect(changed.foods[0].name == item("salmon-cooked").name)
        #expect(changed.foods[1...] == plate.foods[1...])
        #expect(changed.facts.fat > plate.facts.fat)
        #expect(suggester.replacing("tofu", in: plate, with: item("salmon-cooked")) == nil, "Not part of it")
        let kofte = [PlannedFood(item("kofte-izgara")), PlannedFood(item("rice-cooked"))]
        #expect(MealSuggester.position(of: "beef", in: kofte) == 0, "Köfte is meat")
    }

    @Test func changedIdeaIsShownWithItsDifference() {
        let facts = sheet(
            "Can you make it higher in protein?", QuestionReading(kind: .meal, meal: .dinner, wish: .moreProtein, edit: .wish(.moreProtein)),
            previousIdeas: [plate])
        #expect(facts.text.contains("CHANGED, RECALCULATED BY NUVIA"))
        guard case .ideas(let ideas, .dinner)? = facts.cards.first else { Issue.record("No card"); return }
        #expect(ideas.count == 1 && ideas[0].facts.protein > plate.facts.protein)
        let cheaper = sheet("Make it cheaper", QuestionReading(kind: .meal, edit: .cheaper), previousIdeas: [plate])
        #expect(cheaper.text.contains("Nuvia has no food prices"))
    }
}

@Suite struct AnswerTidyTests {
    @Test func removesCheeringIdentityAndRepeats() {
        let answer = "You have 900 kcal left. You're doing great! Every small step helps you reach your goal.\n\nA dinner with fish would fit. Nuvia is a foundation model developed by Apple. You have 900 kcal left. Would you like an idea?"
        #expect(AnswerTidy.tidy(answer, kind: .today) == "You have 900 kcal left.\n\nA dinner with fish would fit. Would you like an idea?")
        #expect(AnswerTidy.tidy("Vous faites du bon travail ! Il vous reste 900 kcal.", kind: .today) == "Il vous reste 900 kcal.")
        #expect(AnswerTidy.tidy("I use Apple's on-device language model to write answers.", kind: .app).contains("language model"))
        #expect(AnswerTidy.tidy("Keep it up!", kind: .chat) == "Keep it up!", "Never empty")
        #expect(AnswerTidy.tidy("- Protein: 88 g\n- Fiber: 20 g", kind: .habits) == "- Protein: 88 g\n- Fiber: 20 g")
    }
}

/// A whole conversation, as the chat runs it: Nuvia reads what it can, the stand-in for Apple's
/// model reads the rest, and each answer keeps its context for the next message.
@Suite struct MultiTurnTests {
    private struct Chat {
        var conversation = Conversation()
        /// What Apple's model would make of the open questions.
        let model: [String: QuestionReading]

        mutating func say(_ text: String, answer: String = "Here you go.") -> (reading: QuestionReading, sheet: FactSheet) {
            conversation.messages.append(ChatMessage(author: .user, text: text, language: .english))
            let previous = conversation.lastContext, ideas = conversation.lastIdeas
            let reading = TurnReader.read(text, after: previous, hasIdeas: !ideas.isEmpty, today: today) ?? model[text] ?? QuestionReading(kind: .other)
            let question = AssistantQuestion(text, reading: reading, today: today, previousIdeas: ideas)
            let sheet = FactBuilder(
                question: question, suggester: MealSuggester(snapshot: snapshot, language: .english, preferences: FoodPreferences()),
                found: found(question.reading.foods), portionText: { "\($0.quantity) × \($0.unit.label)" }
            ).sheet()
            conversation.messages.append(
                ChatMessage(
                    author: .assistant, text: answer, language: .english, cards: sheet.cards, context: AnswerContext(question, answer: answer)))
            return (question.reading, sheet)
        }
    }

    @Test func eightMessagesBuildOnEachOther() throws {
        var chat = Chat(model: [
            "Suggest a dinner with chicken": QuestionReading(kind: .meal, foods: ["chicken"], meal: .dinner),
            "How much did I eat today?": QuestionReading(kind: .today),
        ])

        let hello = chat.say("Hello", answer: "Hi! How can I help?")
        #expect(hello.reading.kind == .chat && hello.sheet.lines.isEmpty)

        let dinner = chat.say("Suggest a dinner with chicken")
        guard case .ideas(let ideas, .dinner)? = dinner.sheet.cards.first else { Issue.record("No ideas"); return }
        let first = try #require(ideas.first)
        #expect(first.foods.contains { $0.name.contains("Chicken") })

        let protein = chat.say("Can you make it higher in protein?", answer: "I made the chicken portion bigger.")
        #expect(protein.reading.edit == .wish(.moreProtein))
        #expect(protein.reading.meal == .dinner, "Still dinner")
        guard case .ideas(let changed, _)? = protein.sheet.cards.first else { Issue.record("No changed idea"); return }
        #expect(changed[0].facts.protein > first.facts.protein)

        let calories = chat.say("How many calories does that have?")
        #expect(calories.reading.kind == .suggestion)
        #expect(calories.sheet.text.contains("Total: \(Int(changed[0].facts.calories.rounded())) kcal"), "\(calories.sheet.text)")

        let salmon = chat.say("Replace the chicken with salmon")
        #expect(salmon.reading.edit == .replace("chicken", with: "salmon"))
        guard case .ideas(let swapped, _)? = salmon.sheet.cards.first else { Issue.record("No swap"); return }
        #expect(swapped[0].foods.contains { $0.name.contains("Salmon") })
        #expect(!swapped[0].foods.contains { $0.name.contains("Chicken") })

        #expect(chat.say("Thanks").reading.kind == .chat)

        let day = chat.say("How much did I eat today?", answer: "You ate 820 kcal. Would you like a dinner idea?")
        #expect(day.sheet.text.contains("Porridge") || day.sheet.text.contains("Lahmacun"))

        let yesterday = chat.say("What about yesterday?")
        #expect(yesterday.reading.kind == .day)
        #expect(yesterday.sheet.text.contains("SUNDAY 13 DECEMBER"))
        #expect(yesterday.sheet.text.contains("Karnıyarık"))

        let yes = chat.say("Yes")
        #expect(yes.reading.kind == .clarify, "The last answer offered nothing")
    }

    @Test func contextSurvivesSavingAndLoading() throws {
        var chat = Chat(model: [:])
        _ = chat.say("How is my day?", answer: "You have 900 kcal left. Would you like a dinner idea?")
        let data = try JSONEncoder().encode(chat.conversation)
        var restored = Chat(conversation: try JSONDecoder().decode(Conversation.self, from: data), model: [:])
        #expect(restored.say("Yes").reading.kind == .meal, "The offer is kept with the conversation")
    }
}
