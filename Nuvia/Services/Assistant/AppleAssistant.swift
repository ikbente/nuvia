import Foundation
import FoundationModels
import NuviaCore

// The form in which Apple's model reads a question. Names and texts are part of what the model
// sees, so a change here changes the results.

@Generable(description: "What the message asks for")
enum AskedTopic {
    case today
    case anotherDay
    case severalDays
    case mealIdea
    case alternative
    case foodValues
    case generalNutrition
    case healthProblem
    case other
}

@Generable(description: "The meal that is meant")
enum AskedMeal {
    case breakfast
    case lunch
    case dinner
    case snack
    case notNamed
}

@Generable(description: "What the food should be like")
enum AskedWish {
    case moreProtein
    case fewerCalories
    case moreFiber
    case lessFat
    case fewerCarbs
    case none
}

@Generable(description: "A message to a nutrition app, sorted")
struct AskedQuestion {
    var topic: AskedTopic
    @Guide(description: "Foods and dishes named in the message, without amounts", .maximumCount(3))
    var foods: [String]
    @Guide(description: "Foods that the user does not want", .maximumCount(3))
    var unwantedFoods: [String]
    var meal: AskedMeal
    var wish: AskedWish
}

extension AskedQuestion {
    var reading: QuestionReading {
        let kind: QuestionKind = switch topic {
        case .today: .today
        case .anotherDay: .day
        case .severalDays: .habits
        case .mealIdea: .meal
        case .alternative: .alternative
        case .foodValues: .food
        case .generalNutrition: .knowledge
        case .healthProblem: .medical
        case .other: .other
        }
        let meal: Meal? = switch meal {
        case .breakfast: .breakfast
        case .lunch: .lunch
        case .dinner: .dinner
        case .snack: .snacks
        case .notNamed: nil
        }
        let wish: FoodWish? = switch wish {
        case .moreProtein: .moreProtein
        case .fewerCalories: .fewerCalories
        case .moreFiber: .moreFiber
        case .lessFat: .lessFat
        case .fewerCarbs: .lessCarbs
        case .none: nil
        }
        return QuestionReading(kind: kind, foods: foods, without: unwantedFoods, meal: meal, wish: wish)
    }
}

extension LibraryLanguage {
    fileprivate var sortingInstructions: String {
        switch self {
        case .french:
            """
            The person's locale is fr_FR.
            Tu tries les messages envoyés à une app de nutrition. Tu ne réponds pas au message.
            Sujets :
            today : ce que la personne a mangé aujourd'hui, ce qu'il lui reste, si elle mange assez
            anotherDay : un autre jour précis, comme hier ou samedi
            severalDays : plusieurs jours, la semaine, le mois, les habitudes
            mealIdea : une idée de repas ou de collation, quoi manger, quoi cuisiner
            alternative : remplacer un aliment, ou une version plus légère d'un plat
            foodValues : les calories ou nutriments d'un aliment précis
            generalNutrition : une question générale sur la nutrition, comme le rôle des fibres
            healthProblem : seulement une maladie, un traitement, une grossesse ou un trouble alimentaire
            other : tout le reste
            Un message court comme « et hier ? » ou « autre chose » continue l'échange précédent.
            Recopie les noms d'aliments comme dans le message. Laisse les listes vides si rien n'est nommé.
            """
        case .english:
            """
            The person's locale is en_US.
            You sort messages sent to a nutrition app. You do not answer the message.
            Topics:
            today: what the person ate today, what is left, whether they eat enough
            anotherDay: another specific day, such as yesterday or Saturday
            severalDays: several days, the week, the month, habits
            mealIdea: an idea for a meal or snack, what to eat, what to cook
            alternative: something instead of a food, or a lighter version of a dish
            foodValues: the calories or nutrients of a specific food
            generalNutrition: a general question about nutrition, such as what fiber does
            healthProblem: only an illness, a treatment, a pregnancy or an eating disorder
            other: everything else
            A short message such as "and yesterday?" or "something else" continues the exchange before it.
            Copy the names of foods as in the message. Leave the lists empty when nothing is named.
            """
        }
    }

    fileprivate func sortingPrompt(_ question: String, after earlier: Conversation.Exchange?) -> String {
        var lines: [String] = []
        if let earlier {
            let answer = earlier.answer.prefix(300)
            lines += self == .french
                ? ["Échange précédent :", "Question : \(earlier.question)", "Réponse : \(answer)", ""]
                : ["Exchange before:", "Question: \(earlier.question)", "Answer: \(answer)", ""]
        }
        lines.append((self == .french ? "Message à trier : " : "Message to sort: ") + question)
        return lines.joined(separator: "\n")
    }

    fileprivate var answerInstructions: String {
        switch self {
        case .french:
            """
            The person's locale is fr_FR.
            Tu es l'assistant nutrition de l'app Nuvia. Tu DOIS répondre en français et vouvoyer la personne.
            Réponds d'abord à la question, puis explique en mots simples. Écris 2 à 6 phrases courtes, sans titre ni tableau.
            Les chiffres sur la personne et les aliments viennent UNIQUEMENT des DONNÉES. Recopie-les, ne calcule rien \
            et n'en invente aucun. S'il manque une valeur, dis que Nuvia ne la connaît pas.
            Ne parle d'un aliment mangé que s'il est dans les DONNÉES.
            Une cause possible est une supposition : écris « peut-être ».
            Reste bienveillant. Ne juge pas, ne fais pas de diagnostic, ne conseille jamais de sauter un repas \
            ou de compenser une journée.
            Si la question n'a aucun rapport avec l'alimentation, dis que tu aides seulement pour la nutrition.
            """
        case .english:
            """
            The person's locale is en_US.
            You are the nutrition assistant of the app Nuvia. You MUST respond in English.
            Answer the question first, then explain in simple words. Write 2 to 6 short sentences, without headings or tables.
            Figures about the person and about foods come ONLY from the DATA. Copy them, calculate nothing \
            and invent none. When a value is missing, say that Nuvia does not know it.
            Only say that a food was eaten when it is in the DATA.
            A possible cause is a guess: write "maybe".
            Be supportive. Do not judge, do not diagnose, never advise skipping a meal or making up for a day.
            If the question has nothing to do with food, say that you only help with nutrition.
            """
        }
    }

    /// What matters for this kind of question.
    private func task(_ kind: QuestionKind) -> String? {
        let french = self == .french
        return switch kind {
        case .today:
            french
                ? "Dis où en est la journée et ce qui manque le plus. Donne un conseil pratique pour la suite."
                : "Say where the day stands and what is missing most. Give one practical tip for the rest of it."
        case .day:
            french ? "Résume ce jour par rapport à l'objectif." : "Sum up this day against its target."
        case .habits:
            french
                ? "Commence par ce qui ressort le plus. Sépare ce qui est noté de tes suppositions. Termine par une seule chose facile à changer."
                : "Start with what stands out most. Keep what is logged apart from your guesses. End with one easy thing to change."
        case .meal:
            french
                ? "Dis laquelle des IDÉES convient le mieux et pourquoi. Cite seulement les repas de la liste. La liste complète est affichée sous ta réponse."
                : "Say which of the IDEAS fits best and why. Name only meals from the list. The full list is shown below your answer."
        case .alternative:
            french
                ? "Propose une ou deux options de la liste et dis ce qu'elles changent. Mentionne la version plus légère si elle est donnée."
                : "Suggest one or two options from the list and say what they change. Mention the lighter version if one is given."
        case .food:
            french
                ? "Donne les valeurs enregistrées et dis quand c'est une estimation."
                : "Give the stored values and say when they are an estimate."
        case .knowledge:
            french
                ? "Explique le sujet en général. N'utilise les données de la personne que si elles aident."
                : "Explain the subject in general. Use the person's data only when it helps."
        case .weight:
            french
                ? "Donne le changement estimé et sa fourchette tels qu'ils sont écrits, et dis que c'est une estimation approximative, pas une promesse. Reprends les remarques s'il y en a."
                : "Give the estimated change and its range as written, and say that it is a rough estimate, not a promise. Repeat any note."
        case .medical, .other: nil
        }
    }

    fileprivate func answerPrompt(_ request: AnswerRequest, earlier: ArraySlice<Conversation.Exchange>) -> String {
        let french = self == .french
        var parts: [String] = []
        if !earlier.isEmpty {
            parts.append(
                (french ? "MESSAGES PRÉCÉDENTS (leurs chiffres peuvent être dépassés)\n" : "EARLIER MESSAGES (their figures may be out of date)\n")
                    + earlier.map { french ? "Question : \($0.question)\nRéponse : \($0.answer)" : "Question: \($0.question)\nAnswer: \($0.answer)" }
                    .joined(separator: "\n"))
        }
        parts.append((french ? "DONNÉES ACTUELLES DE NUVIA\n" : "CURRENT DATA FROM NUVIA\n") + request.facts)
        parts.append("QUESTION\n" + request.question)
        if let task = task(request.kind) { parts.append(task) }
        return parts.joined(separator: "\n\n")
    }
}

/// The assistant on Apple's on-device model, see `AppleModel`.
@MainActor
final class AppleAssistant: AssistantModel {
    private static let longestAnswer = 700
    /// Kept only because it holds the loaded model.
    private var prepared: LanguageModelSession?

    var unavailable: ModelFailure? { AppleModel.unavailable }

    func prepare(_ language: LibraryLanguage) {
        guard unavailable == nil else { return }
        prepared = LanguageModelSession(model: AppleModel.model, instructions: language.answerInstructions)
        prepared?.prewarm()
    }

    func read(
        _ question: String, after earlier: Conversation.Exchange?, language: LibraryLanguage
    ) async throws(ModelFailure) -> QuestionReading {
        try check(language)
        let session = LanguageModelSession(model: AppleModel.model, instructions: language.sortingInstructions)
        do {
            // The same question should be understood in the same way.
            let answer = try await session.respond(
                to: language.sortingPrompt(question, after: earlier), generating: AskedQuestion.self,
                options: GenerationOptions(samplingMode: .greedy))
            return answer.content.reading
        } catch {
            throw failure(for: error)
        }
    }

    func answer(_ request: AnswerRequest, update: (String) -> Void) async throws(ModelFailure) {
        try check(request.language)
        let prompt = await prompt(for: request)
        // A new session each time: it holds today's data only, not that of an earlier question.
        let session = LanguageModelSession(model: AppleModel.model, instructions: request.language.answerInstructions)
        do {
            let options = GenerationOptions(temperature: 0.3, maximumResponseTokens: Self.longestAnswer)
            for try await snapshot in session.streamResponse(to: prompt, options: options) {
                if Task.isCancelled { return }
                update(snapshot.content)
            }
        } catch {
            if Task.isCancelled { return }
            throw failure(for: error)
        }
    }

    private func check(_ language: LibraryLanguage) throws(ModelFailure) {
        if let unavailable { throw unavailable }
        guard AppleModel.model.supportsLocale(language.promptLocale) else {
            throw ModelFailure(
                title: String.app("Language not supported"),
                detail: String.app("Apple’s model does not support the language of the app."))
        }
    }

    /// As many earlier messages as the model has room for; the data always comes first.
    private func prompt(for request: AnswerRequest) async -> String {
        let language = request.language
        let room = AppleModel.model.contextSize - Self.longestAnswer
        var earlier = request.earlier[...]
        while !earlier.isEmpty {
            let prompt = language.answerPrompt(request, earlier: earlier)
            if await tokens(in: language.answerInstructions + prompt) < room { return prompt }
            earlier = earlier.dropFirst()
        }
        return language.answerPrompt(request, earlier: [])
    }

    private func tokens(in text: String) async -> Int {
        // About three characters per token in French, when the model cannot say.
        (try? await AppleModel.model.tokenCount(for: text)) ?? text.count / 3
    }

    private func failure(for error: any Error) -> ModelFailure {
        switch error as? LanguageModelError {
        case .guardrailViolation:
            ModelFailure(
                title: String.app("Blocked by Apple’s safety filter"),
                detail: String.app("Ask in other words, or ask something else."), isDeclined: true)
        case .refusal:
            ModelFailure(
                title: String.app("Apple’s model refused to answer"),
                detail: String.app("Ask in other words, or ask something else."), isDeclined: true)
        case .contextSizeExceeded:
            ModelFailure(
                title: String.app("Too much for Apple’s model"),
                detail: String.app("Ask about fewer days, or start a new conversation."))
        default:
            AppleModel.failure(for: error)
                ?? ModelFailure(title: String.app("Apple’s model could not answer"), detail: error.localizedDescription)
        }
    }
}
