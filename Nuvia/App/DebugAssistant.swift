#if DEBUG
import Foundation
import NuviaCore

/// Stands in for Apple's model in interface tests and screenshots, because that model does not
/// answer in the simulator. Not part of release builds: the app itself has no prepared answers.
@MainActor
final class DebugAssistant: AssistantModel {
    /// "off": unavailable, "fail": every answer fails, "decline": Apple's guardrails turn every
    /// answer down.
    private let kind: String

    init(kind: String) { self.kind = kind }

    var unavailable: ModelFailure? {
        guard kind == "off" else { return nil }
        return ModelFailure(
            title: String.app("Apple Intelligence is off"),
            detail: String.app("Turn it on in Settings. The iPhone and Siri must use the same language."))
    }

    func prepare(_ language: LibraryLanguage) {}

    func read(
        _ question: String, after earlier: Conversation.Exchange?, language: LibraryLanguage
    ) async throws(ModelFailure) -> QuestionReading {
        func has(_ words: String...) -> Bool { words.contains { question.localizedCaseInsensitiveContains($0) } }
        if has("yesterday", "hier") { return QuestionReading(kind: .day) }
        if has("week", "semaine") { return QuestionReading(kind: .habits) }
        if has("lighter", "léger") { return QuestionReading(kind: .alternative, foods: ["lahmacun"]) }
        if has("eat for", "puis-je manger") { return QuestionReading(kind: .meal) }
        return QuestionReading(kind: has("fiber", "fibres") ? .knowledge : .today)
    }

    func answer(_ request: AnswerRequest, update: (String) -> Void) async throws(ModelFailure) {
        try? await Task.sleep(for: .milliseconds(600))
        if kind == "fail" { throw ModelFailure(title: "Test failure", detail: "Made for the tests.") }
        if kind == "decline" {
            throw ModelFailure(title: String.app("Blocked by Apple’s safety filter"), detail: "Made for the tests.", isDeclined: true)
        }
        var text = ""
        for word in Self.text(for: request).split(separator: " ", omittingEmptySubsequences: false) {
            if Task.isCancelled { return }
            text += (text.isEmpty ? "" : " ") + word
            update(text)
            try? await Task.sleep(for: .milliseconds(15))
        }
    }

    /// Figures are copied from the facts, so that they fit the demo diary.
    private static func text(for request: AnswerRequest) -> String {
        let french = request.language == .french
        let lines = request.facts.split(separator: "\n").map(String.init)
        if request.question.contains("invent") { return "You ate 999 g of protein today." }
        func line(_ start: String) -> String { lines.first { $0.hasPrefix(start) } ?? "" }
        func bullets(_ starts: String...) -> String {
            starts.map(line).filter { !$0.isEmpty }.map { "- " + $0 }.joined(separator: "\n")
        }
        return switch request.kind {
        case .chat:
            french ? "Bonjour ! Que puis-je faire pour vous ?" : "Hi! How can I help?"
        case .clarify:
            french ? "Que voulez-vous que je fasse ?" : "What would you like me to do?"
        case .profile:
            line(french ? "Objectif quotidien" : "Daily target") + "."
        case .app:
            french
                ? "Nuvia calcule vos totaux à partir de ses valeurs enregistrées. Je les mets seulement en mots."
                : "Nuvia calculates your totals from its stored values. I only put them into words."
        case .suggestion:
            String(line("1.").dropFirst(3))
        case .meal where request.facts.contains("CHANGED") || request.facts.contains("MODIFIÉ"):
            french ? "J’ai augmenté la portion de protéines et réduit l’accompagnement." : "I made the protein portion bigger and the side smaller."
        case .meal:
            french
                ? "La première idée convient le mieux : elle apporte beaucoup de **protéines**, et c’est ce qui manque le plus aujourd’hui. Les deux autres restent de bons choix si vous préférez quelque chose de plus simple."
                : "The first idea fits best: it brings a lot of **protein**, which is what is missing most today. The other two are good choices if you want something simpler."
        case .habits:
            french
                ? "\(line("Jours notés")). Vos repas notés sont réguliers.\n\n\(bullets("Protéines", "Fibres"))\n\nLes fibres sont peut-être basses parce que peu de légumes secs sont notés. Un bol de lentilles par semaine serait un bon début."
                : "\(line("Logged")). Your logged meals are steady.\n\n\(bullets("Protein", "Fiber"))\n\nFiber may be low because few legumes are logged. One bowl of lentils a week would be a good start."
        case .alternative:
            french
                ? "Le lahmacun est déjà assez léger. La première option apporte un peu moins de calories pour une portion du même genre."
                : "Lahmacun is already fairly light. The first option has slightly fewer calories for a similar serving."
        case .knowledge:
            french
                ? "Les fibres nourrissent les bactéries de l’intestin et calent plus longtemps. On en trouve surtout dans les légumes secs, les légumes, les fruits et les céréales complètes."
                : "Fiber feeds the bacteria in your gut and keeps you full for longer. Legumes, vegetables, fruit and whole grains have the most."
        default:
            french
                ? "Votre journée est bien partie. \(line("Calories")). \(line("Protéines")).\n\nUn repas avec du poisson, du poulet ou des lentilles aiderait le plus. Voulez-vous une idée de repas ?"
                : "Your day is going well. \(line("Calories")). \(line("Protein")).\n\nA meal with fish, chicken or lentils would help most. Would you like a meal idea?"
        }
    }
}

extension DebugLaunch {
    /// `-assistant off`, `fail`, `decline` or `apple`. Runs with demo data otherwise get prepared answers.
    static var assistant: (any AssistantModel)? {
        guard usesDemoData || startsEmpty else { return nil }
        let kind = UserDefaults.standard.string(forKey: "assistant")
            ?? (screen == "assistantOff" ? "off" : screen == "assistantWeight" ? "decline" : "fixed")
        return kind == "apple" ? nil : DebugAssistant(kind: kind)
    }

    /// Asked as soon as the assistant opens.
    static var question: String? {
        let french = L10n.language == .french
        return switch screen {
        case "assistantToday": french ? "Comment se passe ma journée ?" : "How is my day going?"
        case "assistantMeal": french ? "Que puis-je manger ce soir ?" : "What could I eat for dinner?"
        case "assistantWeek": french ? "Que penser de ma semaine ?" : "What stands out in my last week?"
        case "assistantLighter": french ? "Un lahmacun plus léger ?" : "Is there a lighter lahmacun?"
        case "assistantWeight":
            french
                ? "Combien de poids je perdrais en 30 jours avec 1560 kcal par jour ?"
                : "In 30 days, how much weight would I lose if I eat 1560 kcal every day?"
        default: nil
        }
    }

    /// A folder for runs with demo data, emptied at every launch except with `-conversations keep`.
    static var conversations: ConversationStore? { usesDemoData || startsEmpty ? demoConversations : nil }

    private static let demoConversations: ConversationStore = {
        let store = ConversationStore(directory: .temporaryDirectory.appending(path: "DemoConversations", directoryHint: .isDirectory))
        guard UserDefaults.standard.string(forKey: "conversations") != "keep" else { return store }
        try? store.deleteAll()
        let french = L10n.language == .french
        for (daysAgo, question, answer) in [
            (1, french ? "Pourquoi les fibres sont-elles utiles ?" : "Why is fiber good for me?",
                french ? "Les fibres nourrissent les bactéries de l’intestin et calent plus longtemps." : "Fiber feeds the bacteria in your gut and keeps you full for longer."),
            (4, french ? "Quelle collation sans sucre ajouté ?" : "Which snack has no added sugar?",
                french ? "Un yaourt nature avec un fruit convient bien." : "Plain yogurt with a piece of fruit works well."),
        ] {
            let date = Date.now.addingTimeInterval(Double(-daysAgo) * 86_400)
            try? store.save(
                Conversation(messages: [
                    ChatMessage(author: .user, text: question, date: date, language: L10n.language),
                    ChatMessage(author: .assistant, text: answer, date: date, language: L10n.language),
                ]))
        }
        return store
    }()
}
#endif
