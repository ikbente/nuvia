import CoreGraphics
import Foundation
import FoundationModels

@Generable(description: "The foods visible in a photo")
struct FoodList {
    @Guide(description: "Short food names, empty when the photo shows no food", .maximumCount(15))
    var foods: [String]
}

enum PromptLanguage: String, CaseIterable, Identifiable {
    case french = "Français"
    case english = "English"

    var id: Self { self }

    var locale: Locale { Locale(identifier: self == .french ? "fr_FR" : "en_US") }

    /// No example dishes: naming one could make the model see it in the photo.
    var instructions: String {
        switch self {
        case .french:
            // Apple asks for the first sentence in English, word for word, for other languages.
            """
            The person's locale is fr_FR.
            Tu identifies les aliments visibles sur une photo. Tu DOIS répondre en français.
            Pour un plat composé, donne d'abord le nom du plat, puis les ingrédients clairement visibles.
            N'ajoute aucun aliment que tu ne vois pas. Ne donne ni quantité ni calories.
            """
        case .english:
            """
            You identify the foods visible in a photo. You MUST respond in English.
            For a mixed dish, give the name of the dish first, then the ingredients that are clearly visible.
            Do not add any food that you do not see. Do not give quantities or calories.
            """
        }
    }

    var prompt: String {
        switch self {
        case .french: "Liste tous les aliments visibles sur cette photo."
        case .english: "List all food items in this photo."
        }
    }
}

struct Recognition {
    let foods: [String]
    let duration: Duration
}

struct RecognitionFailure: Error {
    let title: String
    let detail: String
}

/// Uses Apple's on-device model only. `SystemLanguageModel` is named explicitly and there is no
/// other model to fall back to: when it cannot run, the caller gets a failure.
@MainActor
enum FoodRecognizer {
    private static var model: SystemLanguageModel { .default }

    static var modelName: String { model.variant.displayName }

    /// Why the model cannot run now, or nil when it is ready.
    static var unavailable: RecognitionFailure? {
        switch model.availability {
        case .available:
            nil
        case .unavailable(.deviceNotEligible):
            RecognitionFailure(
                title: "Not supported here",
                detail: "iOS reports that this device cannot run Apple's on-device model (deviceNotEligible).")
        case .unavailable(.appleIntelligenceNotEnabled):
            RecognitionFailure(
                title: "Apple Intelligence is off",
                detail: "Check in Settings that Apple Intelligence is on and that the iPhone and Siri use the "
                    + "same language (appleIntelligenceNotEnabled).")
        case .unavailable(.modelNotReady):
            RecognitionFailure(
                title: "The model is not ready",
                detail: "iOS may still be downloading it. Connect to Wi-Fi and power, then try again later "
                    + "(modelNotReady).")
        case .unavailable(let reason):
            RecognitionFailure(title: "The model is unavailable", detail: String(describing: reason))
        }
    }

    static func foods(in image: CGImage, language: PromptLanguage) async throws(RecognitionFailure) -> Recognition {
        let (list, duration) = try await answer(
            FoodList.self, about: image, instructions: language.instructions, prompt: language.prompt,
            language: language)
        return Recognition(foods: list.foods, duration: duration)
    }

    static func answer<Answer: Generable & Sendable>(
        _ type: Answer.Type, about image: CGImage, instructions: String, prompt: String, language: PromptLanguage
    ) async throws(RecognitionFailure) -> (Answer, Duration) {
        if let unavailable { throw unavailable }
        guard model.supportsLocale(language.locale) else {
            throw RecognitionFailure(
                title: "Language not supported", detail: "The model does not support \(language.locale.identifier).")
        }
        // A new session each time, so no earlier photo influences the answer or stays in memory.
        let session = LanguageModelSession(model: model, instructions: instructions)
        let clock = ContinuousClock()
        let start = clock.now
        do {
            let response = try await session.respond(
                generating: type,
                // The same photo should give the same answer.
                options: GenerationOptions(samplingMode: .greedy)
            ) {
                prompt
                Attachment(image)
            }
            return (response.content, clock.now - start)
        } catch {
            throw failure(for: error)
        }
    }

    private static func failure(for error: any Error) -> RecognitionFailure {
        if let error = error as? LanguageModelError {
            switch error {
            case .guardrailViolation(let context):
                return RecognitionFailure(title: "Blocked by Apple's safety filter", detail: context.debugDescription)
            case .refusal(let context):
                return RecognitionFailure(title: "The model refused to answer", detail: context.debugDescription)
            case .contextSizeExceeded(let context):
                return RecognitionFailure(
                    title: "The photo is too large for the model",
                    detail: "\(context.tokenCount) of \(context.contextSize) tokens.")
            case .rateLimited(let context):
                return RecognitionFailure(title: "Too many requests, wait a moment", detail: context.debugDescription)
            case .timeout(let context):
                return RecognitionFailure(title: "The model took too long", detail: context.debugDescription)
            case .unsupportedLanguageOrLocale(let context):
                return RecognitionFailure(title: "Language not supported", detail: context.debugDescription)
            default:
                break
            }
        }
        if case .assetsUnavailable(let context) = error as? SystemLanguageModel.Error {
            return RecognitionFailure(title: "The model is not ready", detail: context.debugDescription)
        }
        return RecognitionFailure(title: "The analysis failed", detail: error.localizedDescription)
    }
}
