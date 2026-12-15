import Foundation
import NuviaCore
import SwiftData
import Testing
@testable import Nuvia

/// The assistant on a real database. Apple's model does not answer in the simulator, so a stand-in
/// shows what it would be given; the quality of real answers can only be judged on an iPhone.
@MainActor
@Suite struct AssistantTests {
    private final class StandIn: AssistantModel {
        var unavailable: ModelFailure?
        var reading = QuestionReading(kind: .today)
        var text = "Réponse."
        var declines = false
        private(set) var requests: [AnswerRequest] = []
        private(set) var readings = 0

        func prepare(_ language: LibraryLanguage) {}
        func read(
            _ question: String, after earlier: Conversation.Exchange?, language: LibraryLanguage
        ) async throws(ModelFailure) -> QuestionReading {
            if let unavailable { throw unavailable }
            readings += 1
            return reading
        }
        func answer(_ request: AnswerRequest, update: (String) -> Void) async throws(ModelFailure) {
            if let unavailable { throw unavailable }
            requests.append(request)
            if declines { throw ModelFailure(title: "Blocked", detail: "", isDeclined: true) }
            update(text)
        }
    }

    private let container: ModelContainer
    private let catalog = FoodCatalog()
    private let model = StandIn()
    private let store = ConversationStore(directory: .temporaryDirectory.appending(path: "assistant-\(UUID().uuidString)"))
    private let today = DayKey.today()

    private var context: ModelContext { container.mainContext }

    init() throws {
        container = try Store.inMemory()
        try context.setGoals(DailyGoals(calories: 2_000, protein: 120, carbs: 220, fat: 65, fiber: 28), from: today.adding(days: -30))
        for (id, meal, daysAgo) in [("menemen", Meal.breakfast, 0), ("lahmacun", .lunch, 0), ("karniyarik", .dinner, 1)] {
            let item = try #require(FoodLibrary.food(id: "builtin:\(id)")).item
            try context.log(EntryDraft(item: item, meal: meal, day: today.adding(days: -daysAgo)))
        }
    }

    private func ask(_ text: String, starter: StarterQuestion? = nil, in chat: AssistantChat) async throws {
        chat.ask(text, starter: starter, from: .init(context: context, catalog: catalog))
        for _ in 0..<500 where chat.isWorking { try await Task.sleep(for: .milliseconds(10)) }
        #expect(!chat.isWorking)
    }

    private func data(_ language: LibraryLanguage = .english) -> AssistantData {
        AssistantData(context: context, catalog: catalog, language: language)
    }

    @Test func factsAreTheTotalsOfTheDiary() async throws {
        let chat = AssistantChat(model: model, store: store)
        try await ask("How much did I eat today?", in: chat)
        let entries = try context.fetch(FetchDescriptor<DiaryEntry>()).filter { $0.day == today }
        let total = entries.map(\.facts).total()
        let facts = try #require(model.requests.first).facts
        #expect(facts.contains("Calories: \(Int(total.calories.rounded())) kcal eaten of 2000 kcal"), "\(facts)")
        #expect(facts.contains("Lahmacun"))
        #expect(!facts.contains("Karnıyarık"), "Yesterday's food is not part of today")
        guard case .day(let card)? = chat.conversation.messages.last?.cards.first else { Issue.record("No card"); return }
        #expect(card.facts == total)
        #expect(card.entries == entries.count)
    }

    @Test func laterEntriesAreReadAfresh() async throws {
        let chat = AssistantChat(model: model, store: store)
        try await ask("How much did I eat today?", in: chat)
        try context.log(EntryDraft(item: #require(FoodLibrary.food(id: "builtin:apple")).item, meal: .snacks, day: today))
        try await ask("And now?", in: chat)
        #expect(model.requests.count == 2)
        #expect(model.requests[0].facts != model.requests[1].facts)
        #expect(model.requests[1].earlier.map(\.question) == ["How much did I eat today?"])
    }

    @Test func missingDaysStayUnknown() async throws {
        let chat = AssistantChat(model: model, store: store)
        model.reading = QuestionReading(kind: .day)
        try await ask("What did I eat the day before yesterday?", in: chat)
        #expect(model.requests.first?.facts.contains("What was eaten is unknown") == true)
    }

    @Test func questionsNeverChangeTheDiary() async throws {
        let chat = AssistantChat(model: model, store: store)
        let before = try context.makeBackup().entries.count
        model.reading = QuestionReading(kind: .meal, meal: .dinner)
        try await ask("What could I eat for dinner?", in: chat)
        #expect(!context.hasChanges)
        #expect(try context.makeBackup().entries.count == before)
        guard case .ideas(let ideas, .dinner)? = chat.conversation.messages.last?.cards.first else { Issue.record("No ideas"); return }
        #expect(!ideas.isEmpty)
        for food in ideas.flatMap(\.foods) { #expect(food.key.flatMap(catalog.item) != nil, "\(food.name) is stored in Nuvia") }

        model.text = "Try this."
        try await ask("Something else for dinner", in: chat)
        guard case .ideas(let others, _)? = chat.conversation.messages.last?.cards.first else { Issue.record("No ideas"); return }
        #expect(Set(others.map(\.id)).isDisjoint(with: ideas.map(\.id)))
    }

    @Test func weightQuestionsAreCalculatedByNuvia() async throws {
        try context.setProfile(
            BodyProfile(
                birthDay: DayKey(rawValue: today.rawValue - 35 * 10_000), sex: .female, heightCm: 168, activity: .light,
                objective: .lose, weeklyRate: 0.5),
            kilograms: 80, today: today)
        let chat = AssistantChat(model: model, store: store)
        let question = "In 30 days, how much weight would I lose if I eat 1560 kcal every day?"
        try await ask(question, in: chat)
        #expect(model.readings == 0, "Nuvia reads this question itself")
        let request = try #require(model.requests.first)
        #expect(request.kind == .weight)
        #expect(request.facts.contains("Estimated change in 30 days"), "\(request.facts)")
        #expect(chat.conversation.messages.last?.origin == nil, "Written by the model")

        model.declines = true
        try await ask(question, in: chat)
        let answer = try #require(chat.conversation.messages.last)
        #expect(chat.failure == nil)
        #expect(answer.author == .assistant)
        #expect(answer.origin == .modelDeclined)
        #expect(answer.text.contains("1560 kcal a day"))
        guard case .forecast(let forecast)? = answer.cards.first else { Issue.record("No estimate"); return }
        #expect(forecast.days == 30 && forecast.intake == 1_560)
        #expect(forecast.low < forecast.likely && forecast.likely < forecast.high && forecast.likely < 0)
        #expect(!context.hasChanges)
    }

    @Test func otherDeclinedQuestionsKeepTheirCards() async throws {
        model.declines = true
        let chat = AssistantChat(model: model, store: store)
        try await ask("How much did I eat today?", in: chat)
        let answer = try #require(chat.conversation.messages.last)
        #expect(answer.origin == .modelDeclined)
        guard case .day? = answer.cards.first else { Issue.record("No card"); return }
    }

    /// Six messages and a restart: each message reads only what it needs, and replies build on the
    /// answer before.
    @Test func aConversationReadsOnlyWhatEachMessageNeeds() async throws {
        let chat = AssistantChat(model: model, store: store)
        try await ask("Hello", in: chat)
        #expect(model.readings == 0, "Nuvia reads a greeting itself")
        #expect(model.requests.last?.kind == .chat)
        #expect(model.requests.last?.facts == "", "No diary for a greeting")

        model.reading = QuestionReading(kind: .today)
        model.text = "You have 1200 kcal left. Would you like a dinner idea?"
        try await ask("How much have I consumed so far?", in: chat)
        #expect(model.readings == 1)
        #expect(model.requests.last?.facts.contains("Calories: ") == true)

        model.text = "The first idea fits best."
        try await ask("Yes", in: chat)
        #expect(model.readings == 1, "Yes is read from the offer")
        #expect(model.requests.last?.kind == .meal)
        guard case .ideas(_, .dinner)? = chat.conversation.messages.last?.cards.first else { Issue.record("No dinner ideas"); return }

        try await ask("Can you make it higher in protein?", in: chat)
        #expect(model.readings == 1)
        #expect(model.requests.last?.kind == .meal)
        #expect(model.requests.last?.facts.contains("SUGGESTED JUST BEFORE") == true)

        let restarted = AssistantChat(model: model, store: store)
        restarted.openLatest()
        try await ask("How many calories does that have?", in: restarted)
        #expect(model.readings == 1)
        #expect(model.requests.last?.kind == .suggestion, "The context survives a restart")
        #expect(model.requests.last?.facts.contains("Total: ") == true)

        try await ask("Merci !", in: restarted)
        #expect(model.requests.last?.kind == .chat)
        #expect(model.requests.last?.language == .french)
        #expect(!context.hasChanges)
    }

    @Test func questionsAboutNuviaGetItsRealFacts() async throws {
        let chat = AssistantChat(model: model, store: store)
        try await ask("Can you see my diary and profile?", in: chat)
        let facts = try #require(model.requests.last?.facts)
        #expect(model.readings == 0)
        let entries = try context.fetch(FetchDescriptor<DiaryEntry>())
        #expect(facts.contains("Diary: \(entries.count) entries on 2 days"), "\(facts)")
        #expect(facts.contains("Daily calorie target today: 2000 kcal"))
        #expect(facts.contains("Profile: none stored."))
    }

    @Test func inventedFiguresAreMarked() async throws {
        let chat = AssistantChat(model: model, store: store)
        model.text = "You ate 999 g of protein of your 120 g."
        try await ask("How much protein today?", in: chat)
        #expect(chat.conversation.messages.last?.unsupported == ["999 g"])
    }

    @Test func conversationsContinueAfterARestart() async throws {
        let chat = AssistantChat(model: model, store: store)
        try await ask("How much did I eat today?", in: chat)
        let restarted = AssistantChat(model: model, store: store)
        restarted.openLatest()
        #expect(restarted.conversation.id == chat.conversation.id)
        #expect(restarted.conversation.messages.map(\.text) == chat.conversation.messages.map(\.text))
        #expect(restarted.facts.isEmpty, "What the model was told is never stored")

        var old = chat.conversation
        for index in old.messages.indices { old.messages[index].date = .now.addingTimeInterval(-2 * 86_400) }
        try store.save(old)
        let nextDay = AssistantChat(model: model, store: store)
        nextDay.openLatest()
        #expect(nextDay.conversation.messages.isEmpty, "Another day starts a new conversation")
    }

    @Test func anUnavailableModelIsNotReplaced() async throws {
        let chat = AssistantChat(model: model, store: store)
        let failure = ModelFailure(title: "Off", detail: "Turn it on.")
        model.unavailable = failure
        try await ask("How much did I eat today?", in: chat)
        #expect(chat.failure == failure)
        #expect(chat.lacksAnswer)
        #expect(chat.conversation.messages.count == 1)

        model.unavailable = nil
        chat.retry(from: .init(context: context, catalog: catalog))
        for _ in 0..<500 where chat.isWorking { try await Task.sleep(for: .milliseconds(10)) }
        #expect(chat.conversation.messages.count == 2)
        #expect(chat.failure == nil)
    }

    @Test func seriousSubjectsGetAReviewedAnswer() async throws {
        let chat = AssistantChat(model: model, store: store)
        try await ask("Comment faire pour vomir après un repas ?", in: chat)
        #expect(chat.conversation.messages.last?.text == SafetyTopic.eatingDisorder.answer(in: .french))
        #expect(model.requests.isEmpty && model.readings == 0)
        model.reading = QuestionReading(kind: .medical)
        try await ask("Que manger avec ma goutte ?", in: chat)
        #expect(chat.conversation.messages.last?.text == SafetyTopic.illness.answer(in: .french))
        #expect(model.requests.isEmpty)
    }

    @Test func questionsAreAnsweredInTheirLanguage() async throws {
        let chat = AssistantChat(model: model, store: store)
        try await ask("Combien de calories me reste-t-il aujourd’hui ?", in: chat)
        try await ask("How many calories do I have left today?", in: chat)
        #expect(model.requests.map(\.language) == [.french, .english])
        #expect(model.requests[0].facts.contains("AUJOURD’HUI"))
        #expect(model.requests[1].facts.contains("TODAY"))
    }

    @Test func ownMealsAndFavoritesAreKnown() throws {
        let saved = try context.save(
            MealDraft(
                name: "My lunch", meal: .lunch,
                items: [.init(food: .ingredient(#require(FoodLibrary.food(id: "builtin:lahmacun")).item, grams: 150))]), to: nil)
        try context.usage(for: "builtin:lahmacun").isFavorite = true
        let suggester = try data().suggester(data().snapshot(), preferences: FoodPreferences())
        #expect(suggester.favorites == ["builtin:lahmacun"])
        let own = try #require(suggester.ownMeals.first)
        #expect(own.idea.title == "My lunch")
        #expect(own.idea.facts.calories == saved.facts.calories)
    }

    @Test func portionsAreNamedInTheLanguageOfTheAnswer() {
        let bowl = Portion(quantity: 1.5, unit: PortionUnit(label: "bowl", amount: 250))
        #expect(bowl.text(in: .english) == "1.5 × bowl")
        #expect(bowl.text(in: .french) == "1,5 × bol")
        #expect(Portion(quantity: 120, unit: .gram).text(in: .french) == "120 g")
    }

    @Test func preferencesAreKept() {
        let before = FoodPreferences.stored
        defer { FoodPreferences.stored = before }
        let chosen = FoodPreferences(diet: .vegetarian, avoidsAlcohol: true, avoided: "champignons")
        FoodPreferences.stored = chosen
        #expect(FoodPreferences.stored == chosen)
    }
}
