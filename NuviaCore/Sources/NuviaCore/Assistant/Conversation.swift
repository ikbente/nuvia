import Foundation

/// One message of a conversation with the assistant.
public struct ChatMessage: Codable, Hashable, Identifiable, Sendable {
    public enum Author: String, Codable, Sendable { case user, assistant }

    /// Who wrote an answer that does not come from Apple's model.
    public enum Origin: String, Codable, Sendable {
        /// Nuvia's own text, by design.
        case nuvia
        /// Apple's model declined, so Nuvia answered from its own calculation.
        case modelDeclined
    }

    public var id: UUID
    public var author: Author
    public var text: String
    public var date: Date
    /// Language of the text, "en" or "fr".
    public var language: LibraryLanguage
    /// Values at the time of the answer. They are never updated and never used as current data.
    public var cards: [AnswerCard]
    /// Figures in the text that do not come from Nuvia.
    public var unsupported: [String]
    /// The user stopped the answer before it was complete.
    public var isStopped: Bool
    /// Nil for answers of the model, for questions and in files written before 1.5.
    public var origin: Origin?
    /// What an answer was about, for the message after it. Nil for questions and fixed texts.
    public var context: AnswerContext?

    public init(
        id: UUID = UUID(), author: Author, text: String, date: Date = .now, language: LibraryLanguage,
        cards: [AnswerCard] = [], unsupported: [String] = [], isStopped: Bool = false, origin: Origin? = nil,
        context: AnswerContext? = nil
    ) {
        self.id = id
        self.author = author
        self.text = text
        self.date = date
        self.language = language
        self.cards = cards
        self.unsupported = unsupported
        self.isStopped = isStopped
        self.origin = origin
        self.context = context
    }
}

public struct Conversation: Codable, Hashable, Identifiable, Sendable {
    /// A question with its answer.
    public struct Exchange: Hashable, Sendable {
        public var question: String
        public var answer: String

        public init(question: String, answer: String) {
            self.question = question
            self.answer = answer
        }
    }

    public var id: UUID
    public var messages: [ChatMessage]

    public init(id: UUID = UUID(), messages: [ChatMessage] = []) {
        self.id = id
        self.messages = messages
    }

    /// The first question, on one line.
    public var title: String {
        (messages.first { $0.author == .user }?.text ?? "").split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }

    public var changedAt: Date { messages.last?.date ?? .distantPast }

    /// The last complete exchanges, oldest first, with long answers cut.
    public func exchanges(_ count: Int, longest: Int = 600) -> [Exchange] {
        zip(messages, messages.dropFirst())
            .filter { $0.author == .user && $1.author == .assistant && !$1.text.isEmpty }
            .suffix(count)
            .map { Exchange(question: $0.text, answer: $1.text.count > longest ? $1.text.prefix(longest) + "…" : $1.text) }
    }

    /// The last answer before the newest question.
    private var lastAnswer: ChatMessage? {
        let beforeQuestion = messages.last?.author == .user ? messages.dropLast() : messages[...]
        return beforeQuestion.last { $0.author == .assistant }
    }

    /// What the last answer was about, for a follow-up.
    public var lastContext: AnswerContext? { lastAnswer?.context }

    /// The meal ideas that "make it higher in protein" changes: those of the last answer, or of the
    /// one before when the last only gave their values.
    public var lastIdeas: [MealIdea] {
        let beforeQuestion = messages.last?.author == .user ? messages.dropLast() : messages[...]
        for answer in beforeQuestion.filter({ $0.author == .assistant }).suffix(2).reversed() {
            let ideas = answer.cards.flatMap { card -> [MealIdea] in
                guard case .ideas(let ideas, _) = card else { return [] }
                return ideas
            }
            if !ideas.isEmpty { return ideas }
            guard answer.context?.kind == .suggestion else { return [] }
        }
        return []
    }

    /// Meals that were suggested since `date`, so that "something else" brings new ones.
    public func suggestedMeals(since date: Date) -> Set<String> {
        Set(
            messages.filter { $0.date >= date }.flatMap(\.cards).flatMap { card -> [String] in
                guard case .ideas(let ideas, _) = card else { return [] }
                return ideas.map(\.id)
            })
    }
}

/// Keeps conversations as files of their own, apart from the diary: one file each, on this device only.
public struct ConversationStore: Sendable {
    public let directory: URL

    public init(directory: URL) { self.directory = directory }

    private func file(_ id: UUID) -> URL { directory.appendingPathComponent(id.uuidString).appendingPathExtension("json") }

    /// Latest first. A file that cannot be read is left alone and not listed.
    public func all() -> [Conversation] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }
            .compactMap { try? JSONDecoder().decode(Conversation.self, from: Data(contentsOf: $0)) }
            .sorted { $0.changedAt > $1.changedAt }
    }

    public func save(_ conversation: Conversation) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var options: Data.WritingOptions = .atomic
        #if os(iOS)
        // Readable after the first unlock, like the diary's database.
        options.insert(.completeFileProtectionUntilFirstUserAuthentication)
        #endif
        try JSONEncoder().encode(conversation).write(to: file(conversation.id), options: options)
    }

    public func delete(_ id: UUID) throws {
        let file = file(id)
        guard FileManager.default.fileExists(atPath: file.path) else { return }
        try FileManager.default.removeItem(at: file)
    }

    public func deleteAll() throws {
        guard FileManager.default.fileExists(atPath: directory.path) else { return }
        try FileManager.default.removeItem(at: directory)
    }
}
