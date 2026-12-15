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
    case profileOrTargets
    case aboutAppOrAssistant
    case smallTalk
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
        case .profileOrTargets: .profile
        case .aboutAppOrAssistant: .app
        case .smallTalk: .chat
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
            today : ce que la personne a mangé aujourd'hui, combien elle a consommé ou ce qu'il lui reste, si elle est proche de l'objectif ou mange assez
            anotherDay : un autre jour précis, comme hier ou samedi
            severalDays : plusieurs jours, la semaine, le mois, les habitudes
            mealIdea : une idée de repas ou de collation, quoi manger, quoi cuisiner
            alternative : remplacer un aliment, ou une version plus légère d'un plat
            foodValues : les calories ou nutriments d'un aliment précis
            generalNutrition : une question générale sur la nutrition ou un aliment, comme le rôle des protéines ou si le couscous apporte des glucides
            profileOrTargets : les objectifs, le but, le poids, le rythme ou le profil de la personne
            aboutAppOrAssistant : comment fonctionnent Nuvia ou l'assistant, ce qu'il peut voir, d'où viennent ses chiffres
            smallTalk : bonjour, merci, comment ça va, et toute discussion sans question sur l'alimentation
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
            today: what the person ate today, how much they have eaten or have left, whether they are close to the target or eat enough
            anotherDay: another specific day, such as yesterday or Saturday
            severalDays: several days, the week, the month, habits
            mealIdea: an idea for a meal or snack, what to eat, what to cook
            alternative: something instead of a food, or a lighter version of a dish
            foodValues: the calories or nutrients of a specific food
            generalNutrition: a general question about nutrition or a food, such as what protein is or whether couscous has carbs
            profileOrTargets: the person's targets, goal, weight, pace or profile
            aboutAppOrAssistant: how Nuvia or the assistant works, what it can see, where its numbers come from
            smallTalk: hello, thanks, how are you, and any chat without a question about food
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
            Tu es l'assistant de Nuvia, une app de suivi des calories. Nuvia est l'app ; les données de la personne en viennent.
            Tu DOIS répondre en français et vouvoyer la personne.
            Réponds à la question, puis arrête-toi. Écris 1 à 3 phrases courtes, davantage seulement si la personne demande des détails. \
            Pas de titre ni de tableau.
            Les chiffres sur la personne et les aliments viennent UNIQUEMENT des DONNÉES. Recopie-les, ne calcule rien \
            et n'en invente aucun. S'il manque une valeur, dis que Nuvia ne l'a pas.
            Parle seulement de ce qui est demandé. Ne répète pas les chiffres de la personne ni une réponse précédente sans qu'on le demande.
            Pas de compliments, d'encouragements ni de phrase de motivation, et pas de résumé à la fin.
            Ne dis jamais ce que tu es et ne parle ni d'Apple ni de modèle, sauf si la personne le demande.
            Une cause possible est une supposition : écris « peut-être ».
            Ne juge pas, ne fais pas de diagnostic, ne conseille jamais de sauter un repas ou de compenser une journée.
            """
        case .english:
            """
            The person's locale is en_US.
            You are the assistant in Nuvia, a calorie tracking app. Nuvia is the app; the person's data comes from it.
            You MUST respond in English.
            Answer the question, then stop. Write 1 to 3 short sentences, more only when the person asks for detail. \
            No headings or tables.
            Figures about the person and about foods come ONLY from the DATA. Copy them, calculate nothing \
            and invent none. When a value is missing, say that Nuvia does not have it.
            Talk only about what was asked. Do not repeat the person's figures or an earlier answer unless asked.
            No praise, no encouragement, no motivational sentences, and no summary at the end.
            Never say what you are, and do not mention Apple or models, unless the person asks.
            A possible cause is a guess: write "maybe".
            Do not judge, do not diagnose, never advise skipping a meal or making up for a day.
            """
        }
    }

    /// What matters for this kind of question.
    private func task(_ kind: QuestionKind) -> String? {
        let french = self == .french
        return switch kind {
        case .today:
            french
                ? "Réponds exactement à ce qui est demandé sur aujourd'hui. Si la question est générale, dis en une ou deux phrases où en est la journée et ce qui manque le plus."
                : "Answer exactly what was asked about today. If the question is general, say in one or two sentences where the day stands and what is missing most."
        case .day:
            french ? "Réponds à ce qui est demandé sur ce jour, par rapport à son objectif." : "Answer what was asked about this day, against its target."
        case .habits:
            french
                ? "Commence par ce qui ressort le plus. Sépare ce qui est noté de tes suppositions. Termine par une seule chose facile à changer."
                : "Start with what stands out most. Keep what is logged apart from your guesses. End with one easy thing to change."
        case .meal:
            french
                ? "S'il y a une idée MODIFIÉE, dis en une ou deux phrases ce qui a changé et donne ses nouveaux totaux. Sinon, dis laquelle des IDÉES convient le mieux et pourquoi, en une ou deux phrases. Cite seulement les repas des DONNÉES ; ils sont affichés sous ta réponse."
                : "If there is a CHANGED idea, say in one or two sentences what changed and give its new totals. Otherwise say which of the IDEAS fits best and why, in one or two sentences. Name only meals from the DATA; they are shown below your answer."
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
                ? "Explique le sujet simplement et brièvement. Si les DONNÉES donnent les valeurs d'un aliment, utilise-les."
                : "Explain the subject simply and briefly. If the DATA has stored values for a food, use them."
        case .profile:
            french ? "Réponds avec le PROFIL, seulement ce qui est demandé." : "Answer from the PROFILE, only what was asked."
        case .app:
            french
                ? "Réponds à la question sur Nuvia ou sur toi uniquement avec les faits À PROPOS DE NUVIA. Cite une valeur trouvée seulement si elle aide à répondre."
                : "Answer the question about Nuvia or about you using only ABOUT NUVIA. Mention a value that was found only when it helps answer."
        case .suggestion:
            french
                ? "Donne les valeurs du repas proposé juste avant, telles qu'elles sont écrites."
                : "Give the values of the meal suggested just before, as written."
        case .chat:
            french
                ? "C'est une simple conversation. Réponds en une phrase courte et naturelle, comme une personne. Ne parle ni de chiffres, ni d'alimentation, ni de conseils."
                : "This is small talk. Reply in one short, natural sentence, as a person would. Do not mention figures, food or advice."
        case .clarify:
            french
                ? "On ne sait pas ce que la personne veut. Pose une seule question courte pour le savoir, sans donner de conseil."
                : "It is unclear what the person wants. Ask one short question to find out, without giving advice."
        case .other:
            french
                ? "Si la question n'a rien à voir avec l'alimentation ou Nuvia, dis en une phrase que tu aides pour la nutrition et pour Nuvia."
                : "If the question has nothing to do with food or Nuvia, say in one sentence that you help with nutrition and with Nuvia."
        case .weight:
            french
                ? "Donne le changement estimé et sa fourchette tels qu'ils sont écrits, et dis que c'est une estimation approximative, pas une promesse. Reprends les remarques s'il y en a."
                : "Give the estimated change and its range as written, and say that it is a rough estimate, not a promise. Repeat any note."
        case .medical: nil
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
        if !request.facts.isEmpty {
            parts.append((french ? "DONNÉES ACTUELLES DE NUVIA\n" : "CURRENT DATA FROM NUVIA\n") + request.facts)
        }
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
