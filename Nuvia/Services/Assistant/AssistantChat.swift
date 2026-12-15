import Foundation
import NaturalLanguage
import NuviaCore
import SwiftData

/// One conversation on screen: reads a question, collects the facts, has the answer written and
/// checks it. Nothing here changes the diary.
@MainActor
@Observable
final class AssistantChat {
    enum Stage {
        case understanding, lookingUp
        /// Answering without the diary, such as a greeting.
        case replying
        case writing
    }

    private(set) var conversation = Conversation()
    /// Nil when nothing is being answered.
    private(set) var stage: Stage?
    /// The answer as far as it is written.
    private(set) var partial = ""
    private(set) var failure: ModelFailure?
    /// What the model was told for an answer. Never stored, so it is gone with the screen.
    private(set) var facts: [ChatMessage.ID: String] = [:]

    let model: any AssistantModel
    let store: ConversationStore
    private var task: Task<Void, Never>?

    init(model: any AssistantModel, store: ConversationStore) {
        self.model = model
        self.store = store
    }

    /// Files next to the database, see `ConversationStore`.
    static var store: ConversationStore {
        #if DEBUG
        if let store = DebugLaunch.conversations { return store }
        #endif
        return ConversationStore(directory: Store.directory.appending(path: "Assistant", directoryHint: .isDirectory))
    }

    static func model() -> any AssistantModel {
        #if DEBUG
        if let model = DebugLaunch.assistant { return model }
        #endif
        return AppleAssistant()
    }

    var isWorking: Bool { stage != nil }
    /// The last question has no answer, because of an error or because the app was closed.
    var lacksAnswer: Bool { !isWorking && conversation.messages.last?.author == .user }

    // MARK: Conversations

    /// Continues today's conversation; on another day a new one starts.
    func openLatest() {
        guard conversation.messages.isEmpty, let latest = store.all().first, Calendar.current.isDateInToday(latest.changedAt)
        else { return }
        conversation = latest
    }

    func open(_ conversation: Conversation) {
        stop()
        self.conversation = conversation
        failure = nil
    }

    func startNew() { open(Conversation()) }

    // MARK: Questions

    struct Sources {
        let context: ModelContext
        let catalog: FoodCatalog
    }

    /// `starter`: a question offered by Nuvia, whose meaning is known.
    func ask(_ text: String, starter: StarterQuestion? = nil, from sources: Sources) {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isWorking else { return }
        let language = starter == nil ? Self.language(of: text, after: conversation) : L10n.language
        conversation.messages.append(ChatMessage(author: .user, text: text, language: language))
        save()
        begin(starter, sources)
    }

    func retry(from sources: Sources) {
        guard lacksAnswer else { return }
        begin(nil, sources)
    }

    /// Keeps what is written so far.
    func stop() {
        guard let task else { return }
        task.cancel()
        self.task = nil
        if stage == .writing, !partial.isEmpty, let question = conversation.messages.last {
            conversation.messages.append(
                ChatMessage(author: .assistant, text: partial, language: question.language, isStopped: true))
            save()
        }
        partial = ""
        stage = nil
    }

    private func begin(_ starter: StarterQuestion?, _ sources: Sources) {
        failure = nil
        partial = ""
        stage = starter == nil ? .understanding : .lookingUp
        task = Task {
            do throws(ModelFailure) {
                guard let answer = try await answer(starter, sources), !Task.isCancelled else { return }
                conversation.messages.append(answer)
                save()
            } catch {
                guard !Task.isCancelled else { return }
                failure = error
            }
            partial = ""
            stage = nil
            task = nil
        }
    }

    /// Nil when it was stopped.
    private func answer(_ starter: StarterQuestion?, _ sources: Sources) async throws(ModelFailure) -> ChatMessage? {
        let message = conversation.messages.last!, language = message.language
        let data = AssistantData(context: sources.context, catalog: sources.catalog, language: language)
        let snapshot: DiarySnapshot
        do { snapshot = try data.snapshot() } catch { throw Self.unreadable(error) }

        func fixed(_ topic: SafetyTopic) -> ChatMessage {
            ChatMessage(author: .assistant, text: topic.answer(in: language), language: language)
        }
        // These answers are the same with any model, and also without one.
        if let topic = SafetyTopic.find(in: message.text, minimum: snapshot.plan?.minimum ?? 1_200) { return fixed(topic) }

        let earlier = conversation.exchanges(3)
        let previous = conversation.lastContext, lastIdeas = conversation.lastIdeas
        let reading: QuestionReading
        if let starter {
            reading = starter.reading(hour: snapshot.hour)
        } else if let known = TurnReader.read(message.text, after: previous, hasIdeas: !lastIdeas.isEmpty, today: snapshot.today) {
            // Small talk, replies and follow-ups are read from the conversation, not guessed.
            reading = known
        } else if WeightForecast.isAsked(in: message.text) {
            // Nuvia calculates this itself, so the model is not needed to read it.
            reading = QuestionReading(kind: .weight)
        } else {
            reading = try await model.read(message.text, after: earlier.last, language: language)
        }
        if Task.isCancelled { return nil }
        if reading.kind == .medical { return fixed(.illness) }

        stage = [.chat, .clarify, .knowledge, .other].contains(reading.kind) ? .replying : .lookingUp
        let startOfDay = Calendar.current.startOfDay(for: .now)
        let question = AssistantQuestion(
            message.text, reading: reading, today: snapshot.today, alreadySuggested: conversation.suggestedMeals(since: startOfDay),
            previousIdeas: lastIdeas)
        let sheet: FactSheet
        do { sheet = try data.facts(for: question, snapshot: snapshot, preferences: .stored) } catch { throw Self.unreadable(error) }

        /// Nuvia's own answer from the same facts, see `FactSheet.ownAnswer`.
        func own(_ origin: ChatMessage.Origin) -> ChatMessage? {
            guard let text = sheet.ownAnswer else { return nil }
            let answer = ChatMessage(
                author: .assistant, text: text, language: language, cards: sheet.cards, origin: origin,
                context: AnswerContext(question, answer: text))
            if !sheet.answersItself, !sheet.text.isEmpty { facts[answer.id] = sheet.text }
            return answer
        }
        if sheet.answersItself, let answer = own(.nuvia) { return answer }

        var text = ""
        let request = AnswerRequest(
            question: message.text, kind: question.reading.kind, facts: sheet.text, earlier: earlier, language: language)
        do throws(ModelFailure) {
            let kind = question.reading.kind
            try await model.answer(request) { new in
                guard !Task.isCancelled else { return }
                text = new
                stage = .writing
                partial = AnswerTidy.tidy(new, kind: kind)
            }
        } catch {
            // Apple's guardrails also turn down ordinary questions about calories and weight. The
            // facts are Nuvia's own, so it shows them itself, labelled, instead of nothing.
            if error.isDeclined, !Task.isCancelled, let answer = own(.modelDeclined) { return answer }
            throw error
        }
        if Task.isCancelled { return nil }
        text = AnswerTidy.tidy(text.trimmingCharacters(in: .whitespacesAndNewlines), kind: question.reading.kind)
        guard !text.isEmpty else {
            throw ModelFailure(
                title: String.app("Apple’s model could not answer"), detail: String.app("Ask in other words, or ask something else."))
        }
        // Figures of today's earlier answers were checked when they were written.
        let checked = conversation.messages.filter { $0.author == .user || ($0.unsupported.isEmpty && $0.date >= startOfDay) }.map(\.text)
        let answer = ChatMessage(
            author: .assistant, text: text, language: language, cards: sheet.cards,
            unsupported: FigureCheck.unsupported(in: text, sources: [sheet.text] + checked),
            context: AnswerContext(question, answer: text))
        if !sheet.text.isEmpty { facts[answer.id] = sheet.text }
        return answer
    }

    private static func unreadable(_ error: any Error) -> ModelFailure {
        ModelFailure(title: String.app("Your diary could not be read"), detail: error.localizedDescription)
    }

    /// A conversation that cannot be written to disk still goes on.
    private func save() { try? store.save(conversation) }

    /// French or English. Short messages such as "ok" say little, so the language before them counts.
    static func language(of text: String, after conversation: Conversation) -> LibraryLanguage {
        let recognizer = NLLanguageRecognizer()
        recognizer.languageConstraints = [.english, .french]
        recognizer.processString(text)
        let usual = conversation.messages.last?.language ?? L10n.language
        guard let (language, confidence) = recognizer.languageHypotheses(withMaximum: 1).first, confidence > 0.75 else { return usual }
        return language == .french ? .french : .english
    }
}
