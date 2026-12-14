import CoreGraphics
import Foundation
import FoundationModels
import NuviaCore

// The answers of Apple's model. Their names and texts are part of what the model reads, so a
// change here changes the results.

@Generable(description: "What kind of photo this is")
enum PhotoContent: Equatable {
    case noFood
    case oneDish
    case separateFoods
}

@Generable(description: "A food that can be seen in the photo")
struct SeenFood: Equatable {
    @Guide(description: "Short name of the food")
    var name: String
    @Guide(description: "false when the food is hard to recognize in the photo")
    var isCertain: Bool
}

/// The answer of Apple's model in the second stage. The order matters: the model writes the
/// properties from top to bottom, so the kind of photo is settled before the lists.
@Generable(description: "What a photo of a meal shows")
struct PhotoReading: Equatable {
    var content: PhotoContent
    @Guide(description: "Number of the suggested name that fits the dish in the photo, 0 when none fits", .range(0...5))
    var suggestion: Int
    @Guide(description: "Name of the dish when no suggested name fits")
    var otherDish: String?
    @Guide(description: "Ingredients of the dish that are visible in the photo", .maximumCount(12))
    var ingredients: [SeenFood]
    @Guide(description: "Visible foods that are not part of the dish", .maximumCount(12))
    var separateFoods: [SeenFood]
}

@Generable(description: "How large the portion looks")
enum PortionSize: Equatable {
    case small
    case usual
    case large
    case unclear
}

@Generable(description: "The visible amount of one food")
struct SeenPortion: Equatable {
    @Guide(description: "Number of the food in the list")
    var food: Int
    @Guide(description: "How many pieces of it are visible, 0 when it does not come in pieces or they cannot be counted", .range(0...20))
    var pieces: Int
    @Guide(description: "Size compared with a usual portion for one person")
    var size: PortionSize
}

@Generable(description: "The visible amounts of the foods in a photo")
struct PortionReading: Equatable {
    @Guide(description: "One answer for each food in the list", .maximumCount(16))
    var portions: [SeenPortion]
}

extension LibraryLanguage {
    fileprivate var promptLocale: Locale { Locale(identifier: self == .french ? "fr_FR" : "en_US") }

    var readingInstructions: String {
        switch self {
        case .french:
            """
            The person's locale is fr_FR.
            Tu décris le repas visible sur une photo. Tu DOIS répondre en français.
            Décide d'abord ce que montre la photo : aucun aliment, un seul plat préparé, ou des aliments séparés.
            Un plat préparé réunit ses ingrédients : mélangés, garnis, farcis, roulés ou cuits ensemble. \
            Des aliments posés côte à côte sont des aliments séparés, sans nom de plat.
            Un autre programme propose des noms de plats. Il en propose toujours cinq, même quand aucun n'est juste. \
            Compare-les à la photo : ne les accepte pas et ne les rejette pas sans regarder.
            Donne seulement les ingrédients et les aliments que tu vois. N'ajoute pas les ingrédients habituels \
            d'une recette s'ils ne sont pas visibles.
            Signale comme incertain ce que tu reconnais mal. Ne donne ni quantité ni calories.
            """
        case .english:
            """
            You describe the meal visible in a photo. You MUST respond in English.
            First decide what the photo shows: no food, one prepared dish, or separate foods.
            A prepared dish unites its ingredients: mixed, topped, stuffed, rolled or cooked together. \
            Foods lying side by side are separate foods, without the name of a dish.
            Another program suggests names of dishes. It always suggests five, even when none is right. \
            Compare them with the photo: do not accept or reject them without looking.
            Give only the ingredients and foods that you see. Do not add the usual ingredients of a recipe \
            when they are not visible.
            Mark what you recognize poorly as uncertain. Do not give quantities or calories.
            """
        }
    }

    func readingPrompt(suggestions: [String]) -> String {
        let list = suggestions.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        return switch self {
        case .french:
            suggestions.isEmpty
                ? "Décris le repas visible sur cette photo. Il n'y a aucun nom proposé."
                : "Décris le repas visible sur cette photo. Noms proposés :\n\(list)"
        case .english:
            suggestions.isEmpty
                ? "Describe the meal visible in this photo. There are no suggested names."
                : "Describe the meal visible in this photo. Suggested names:\n\(list)"
        }
    }

    /// Pieces and a rough size only: studies show that weights read from a photo are far off.
    fileprivate var portionInstructions: String {
        switch self {
        case .french:
            """
            The person's locale is fr_FR.
            Tu observes les quantités d'aliments sur une photo. Les aliments sont déjà identifiés.
            Pour chaque aliment, compte les pièces visibles quand c'est possible, puis compare la portion \
            à une portion habituelle pour une personne. Sers-toi de l'assiette et des couverts comme repère.
            Choisis unclear quand la photo ne permet pas de juger. Ne donne ni poids ni calories.
            """
        case .english:
            """
            You look at the amounts of food in a photo. The foods are already identified.
            For each food, count the visible pieces when possible, then compare the portion with a usual \
            portion for one person. Use the plate and the cutlery as a reference.
            Choose unclear when the photo does not allow a judgement. Do not give weights or calories.
            """
        }
    }

    fileprivate func portionPrompt(foods: [String]) -> String {
        let list = foods.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
        return switch self {
        case .french: "Quelles quantités vois-tu sur cette photo ? Aliments :\n\(list)"
        case .english: "What amounts do you see in this photo? Foods:\n\(list)"
        }
    }
}

/// Uses Apple's on-device model only. `SystemLanguageModel` is named explicitly and there is no
/// other model to fall back to: when it cannot run, the caller gets a failure.
@available(iOS 27, *)
@MainActor
enum AppleRecognizer {
    private static var model: SystemLanguageModel { .default }

    /// Why the model cannot run now, or nil when it is ready.
    static var unavailable: RecognitionFailure? {
        switch model.availability {
        case .available:
            nil
        case .unavailable(.deviceNotEligible):
            RecognitionFailure(
                title: String.app("Not supported on this iPhone"),
                detail: String.app("iOS reports that this iPhone cannot run Apple’s on-device model."))
        case .unavailable(.appleIntelligenceNotEnabled):
            RecognitionFailure(
                title: String.app("Apple Intelligence is off"),
                detail: String.app("Turn it on in Settings. The iPhone and Siri must use the same language."))
        case .unavailable(.modelNotReady):
            RecognitionFailure(
                title: String.app("Apple’s model is not ready"),
                detail: String.app("iOS may still be downloading it. Connect to Wi-Fi and power, then try again later."))
        case .unavailable(let reason):
            RecognitionFailure(title: String.app("Apple’s model is unavailable"), detail: String(describing: reason))
        }
    }

    static func reading(
        of image: CGImage, suggestions: [String], language: LibraryLanguage
    ) async throws(RecognitionFailure) -> ScanReading {
        let answer = try await Self.answer(
            PhotoReading.self, about: image, instructions: language.readingInstructions,
            prompt: language.readingPrompt(suggestions: suggestions), language: language)
        func foods(_ seen: [SeenFood]) -> [ScannedFood] { seen.map { ScannedFood($0.name, isCertain: $0.isCertain) } }
        let content: ScanReading.Content = switch answer.content {
        case .noFood: .noFood
        case .oneDish: .oneDish
        case .separateFoods: .separateFoods
        }
        return ScanReading(
            content: content, suggestion: answer.suggestion, otherDish: answer.otherDish,
            ingredients: foods(answer.ingredients), separateFoods: foods(answer.separateFoods))
    }

    static func portions(of foods: [String], in image: CGImage, language: LibraryLanguage) async -> [PortionHint?] {
        guard let answer = try? await Self.answer(
            PortionReading.self, about: image, instructions: language.portionInstructions,
            prompt: language.portionPrompt(foods: foods), language: language)
        else { return [] }
        return foods.indices.map { index in
            answer.portions.first { $0.food == index + 1 }.map { portion in
                let size: PortionHint.Size? = switch portion.size {
                case .small: .small
                case .usual: .usual
                case .large: .large
                case .unclear: nil
                }
                return PortionHint(count: portion.pieces > 0 ? portion.pieces : nil, size: size)
            }
        }
    }

    private static func answer<Answer: Generable & Sendable>(
        _ type: Answer.Type, about image: CGImage, instructions: String, prompt: String, language: LibraryLanguage
    ) async throws(RecognitionFailure) -> Answer {
        if let unavailable { throw unavailable }
        guard model.supportsLocale(language.promptLocale) else {
            throw RecognitionFailure(
                title: String.app("Language not supported"),
                detail: String.app("Apple’s model does not support the language of the app."))
        }
        // A new session each time, so no earlier photo influences the answer or stays in memory.
        let session = LanguageModelSession(model: model, instructions: instructions)
        do {
            let response = try await session.respond(
                generating: type,
                // The same photo should give the same answer.
                options: GenerationOptions(samplingMode: .greedy)
            ) {
                prompt
                Attachment(image)
            }
            return response.content
        } catch {
            throw failure(for: error)
        }
    }

    private static func failure(for error: any Error) -> RecognitionFailure {
        if let error = error as? LanguageModelError {
            switch error {
            case .guardrailViolation(let context):
                return RecognitionFailure(title: String.app("Blocked by Apple’s safety filter"), detail: context.debugDescription)
            case .refusal(let context):
                return RecognitionFailure(title: String.app("Apple’s model refused to answer"), detail: context.debugDescription)
            case .contextSizeExceeded(let context):
                return RecognitionFailure(
                    title: String.app("The photo is too large for Apple’s model"),
                    detail: "\(context.tokenCount) of \(context.contextSize) tokens.")
            case .rateLimited(let context):
                return RecognitionFailure(title: String.app("Too many requests. Wait a moment."), detail: context.debugDescription)
            case .timeout(let context):
                return RecognitionFailure(title: String.app("Apple’s model took too long"), detail: context.debugDescription)
            case .unsupportedLanguageOrLocale(let context):
                return RecognitionFailure(title: String.app("Language not supported"), detail: context.debugDescription)
            default:
                break
            }
        }
        if case .assetsUnavailable(let context) = error as? SystemLanguageModel.Error {
            return RecognitionFailure(title: String.app("Apple’s model is not ready"), detail: context.debugDescription)
        }
        return RecognitionFailure(title: String.app("Apple’s model could not read the photo"), detail: error.localizedDescription)
    }
}
