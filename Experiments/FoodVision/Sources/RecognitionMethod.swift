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
        case .apple: "Names every food it sees in the photo."
        case .siglip: "Ranks the five closest dishes from Nuvia's food list."
        case .hybrid: "SigLIP 2 suggests dishes, then Apple's model checks them against the photo."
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

    /// Why the method cannot run now, or nil when it is ready.
    @MainActor var unavailable: RecognitionFailure? {
        switch self {
        case .apple:
            FoodRecognizer.unavailable
        case .siglip:
            RecognitionFailure(
                title: "Not available yet",
                detail: "SigLIP 2 is not built into this version. No result is shown until it really runs on this iPhone.")
        case .hybrid:
            RecognitionFailure(
                title: "Not available yet",
                detail: "Hybrid needs SigLIP 2, which is not built into this version.")
        }
    }

    @MainActor
    func recognize(_ image: CGImage, language: PromptLanguage) async throws(RecognitionFailure) -> Recognition {
        if let unavailable { throw unavailable }
        switch self {
        case .apple:
            return try await FoodRecognizer.foods(in: image, language: language)
        case .siglip, .hybrid:
            throw RecognitionFailure(title: "Not available yet", detail: "\(title) cannot analyze photos in this version.")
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
