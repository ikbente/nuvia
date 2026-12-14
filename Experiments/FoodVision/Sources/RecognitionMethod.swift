import CoreGraphics
import Foundation

/// The approaches that can be compared. Each one runs only itself: a method that cannot run
/// reports why, and never hands the photo to another method.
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
        case .hybrid: "SigLIP 2 suggests, Apple checks"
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
            RecognitionFailure(
                title: "Not available yet",
                detail: "Hybrid is not built yet. SigLIP 2 is tested on its own first.")
        }
    }

    @MainActor
    func recognize(_ image: CGImage, language: PromptLanguage) async throws(RecognitionFailure) -> Recognition {
        if let unavailable { throw unavailable }
        switch self {
        case .apple:
            return try await FoodRecognizer.foods(in: image, language: language)
        case .siglip:
            return try await SigLIPRecognizer.shared.foods(in: image)
        case .hybrid:
            throw RecognitionFailure(title: "Not available yet", detail: "Hybrid cannot analyze photos in this version.")
        }
    }
}

/// The answer of one method for the current photo.
struct Run: Identifiable {
    let method: RecognitionMethod
    /// Nil for methods without a prompt.
    let language: PromptLanguage?
    let outcome: Result<Recognition, RecognitionFailure>

    /// Running the same method again replaces its earlier answer.
    var id: String { "\(method.rawValue)-\(language?.rawValue ?? "")" }
}
