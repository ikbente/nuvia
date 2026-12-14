import Foundation
import NuviaCore

/// What an answer is written from.
struct AnswerRequest {
    let question: String
    let kind: QuestionKind
    /// Finished results from Nuvia's data.
    let facts: String
    /// Earlier questions and answers of the conversation, oldest first.
    let earlier: [Conversation.Exchange]
    let language: LibraryLanguage
}

/// The language model behind the assistant. It reads questions and writes answers; it never looks
/// up or calculates anything.
@MainActor
protocol AssistantModel: AnyObject {
    /// Why the model cannot run now, or nil when it is ready.
    var unavailable: ModelFailure? { get }
    /// Loads the model, so that the first answer comes sooner.
    func prepare(_ language: LibraryLanguage)
    func read(_ question: String, after earlier: Conversation.Exchange?, language: LibraryLanguage) async throws(ModelFailure) -> QuestionReading
    /// `update` gets the whole text so far. Stops when the task is cancelled.
    func answer(_ request: AnswerRequest, update: (String) -> Void) async throws(ModelFailure)
}
