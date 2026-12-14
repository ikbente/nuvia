import CoreGraphics
import Foundation

/// The approaches that can be compared. A method that cannot run reports why, and never hands the
/// photo to another method. Only Hybrid uses both models.
enum RecognitionMethod: String, CaseIterable, Identifiable {
    case apple, siglip, hybrid

    var id: Self { self }

    var title: String {
        switch self {
        case .apple: "Apple Foundation Models"
        case .siglip: "SigLIP 2"
        case .hybrid: "Hybrid"
        }
    }

    var shortTitle: String { self == .apple ? "Apple" : title }

    var summary: String {
        switch self {
        case .apple: "Names every food it sees"
        case .siglip: "Ranks the five closest dishes"
        case .hybrid: "Dish from SigLIP 2, ingredients from Apple"
        }
    }

    var symbol: String {
        switch self {
        case .apple: "sparkles"
        case .siglip: "list.number"
        case .hybrid: "arrow.triangle.merge"
        }
    }

    /// SigLIP 2 compares pictures with names, so a prompt language means nothing to it.
    var usesPrompt: Bool { self != .siglip }

    /// Orders Nuvia's foods by how well they fit, instead of naming what is in the photo.
    var ranks: Bool { self == .siglip }

    /// Why the method cannot run now, or nil when it is ready.
    @MainActor var unavailable: RecognitionFailure? {
        switch self {
        case .apple:
            FoodRecognizer.unavailable
        case .siglip:
            SigLIPRecognizer.unavailable
        case .hybrid:
            HybridRecognizer.unavailable
        }
    }

    /// Answers once, except for Hybrid, which also reports every finished stage.
    @MainActor
    func run(on image: CGImage, language: PromptLanguage, update: (Run) -> Void) async {
        func report(_ answer: Run.Answer) {
            update(Run(method: self, language: usesPrompt ? language : nil, answer: answer))
        }
        do throws(RecognitionFailure) {
            if let unavailable { throw unavailable }
            switch self {
            case .apple:
                report(.foods(try await FoodRecognizer.foods(in: image, language: language)))
            case .siglip:
                report(.foods(try await SigLIPRecognizer.shared.foods(in: image)))
            case .hybrid:
                await HybridRecognizer.run(on: image, language: language) { report(.hybrid($0)) }
            }
        } catch {
            report(.failed(error))
        }
    }
}

/// The answer of one method for the current photo.
struct Run: Identifiable {
    enum Answer {
        case foods(Recognition)
        case failed(RecognitionFailure)
        case hybrid(HybridResult)
    }

    let method: RecognitionMethod
    /// Nil for methods without a prompt.
    let language: PromptLanguage?
    var answer: Answer

    /// Running the same method again replaces its earlier answer.
    var id: String { "\(method.rawValue)-\(language?.rawValue ?? "")" }
}
