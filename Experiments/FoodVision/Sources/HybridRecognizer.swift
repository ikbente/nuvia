import CoreGraphics
import Foundation
import FoundationModels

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

    func pick(from suggestions: [String]) -> String? {
        suggestions.indices.contains(suggestion - 1) ? suggestions[suggestion - 1] : nil
    }
}

extension PromptLanguage {
    var hybridInstructions: String {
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

    func hybridPrompt(suggestions: [String]) -> String {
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
}

enum Stage<Value> {
    case waiting
    case running
    case done(Value, Duration)
    case failed(RecognitionFailure)

    var value: Value? {
        if case .done(let value, _) = self { value } else { nil }
    }
}

struct HybridResult {
    /// SigLIP 2's names in the language of the prompt, best first.
    var suggestions = Stage<[Suggestion]>.running
    var reading = Stage<PhotoReading>.waiting
    /// Nil while the analysis runs, and when Apple's model failed: then nothing can be combined.
    var meal: Meal?
    /// From the start to the combined result, including loading the models.
    var duration: Duration?

    struct Suggestion {
        let name: String
        let score: Float
    }
}

/// SigLIP 2 first, then Apple's model with the same photo and the five names. The stages fail on
/// their own: what the other one found stays visible.
@MainActor
enum HybridRecognizer {
    static var unavailable: RecognitionFailure? {
        if let failure = SigLIPRecognizer.unavailable { return failure }
        return FoodRecognizer.unavailable.map {
            RecognitionFailure(title: "Hybrid needs Apple's model: \($0.title)", detail: $0.detail)
        }
    }

    @discardableResult
    static func run(
        on image: CGImage, language: PromptLanguage, update: (HybridResult) -> Void = { _ in }
    ) async -> HybridResult {
        let clock = ContinuousClock()
        let start = clock.now
        var result = HybridResult()
        update(result)
        do throws(RecognitionFailure) {
            let closest = try await SigLIPRecognizer.shared.suggestions(in: image)
            result.suggestions = .done(
                closest.map { .init(name: $0.food.name(in: language), score: $0.score) }, clock.now - start)
        } catch {
            result.suggestions = .failed(error)
        }
        // Both models at once could be too much for the memory.
        await SigLIPRecognizer.shared.release()
        result.reading = .running
        update(result)

        let suggestions = result.suggestions.value ?? []
        do throws(RecognitionFailure) {
            let (reading, duration) = try await FoodRecognizer.answer(
                PhotoReading.self, about: image, instructions: language.hybridInstructions,
                prompt: language.hybridPrompt(suggestions: suggestions.map(\.name)), language: language)
            result.reading = .done(reading, duration)
            result.meal = Meal(suggestions: suggestions, reading: reading)
        } catch {
            result.reading = .failed(error)
        }
        result.duration = clock.now - start
        update(result)
        return result
    }
}
