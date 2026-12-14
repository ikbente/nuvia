import CoreGraphics
import Foundation
import NuviaCore

/// Why a method could not read a photo, in words for the user.
struct RecognitionFailure: Error, Equatable {
    let title: String
    let detail: String
}

/// The ways to read a photo, all on the iPhone. A method that cannot run says why and never hands
/// the photo to another one. Only `hybrid` uses both models.
enum RecognitionMethod: String, CaseIterable, Identifiable {
    case hybrid, apple, siglip

    var id: Self { self }

    /// Apple's model reads pictures from iOS 27 on.
    static var standard: Self {
        if #available(iOS 27, *) { .hybrid } else { .siglip }
    }

    /// Product names stay as they are in every language.
    var title: String {
        switch self {
        case .hybrid: String.app("Hybrid")
        case .apple: "Apple Foundation Models"
        case .siglip: "SigLIP 2"
        }
    }

    var summary: String {
        switch self {
        case .hybrid: String.app("SigLIP 2 names the dish, Apple’s model reads the ingredients and the amounts.")
        case .apple: String.app("Apple’s model names everything it sees. It does not know Nuvia’s dishes.")
        case .siglip: String.app("Finds the closest dish in Nuvia’s list. It sees neither ingredients nor amounts.")
        }
    }

    /// Why the method cannot run now, or nil when it is ready.
    @MainActor var unavailable: RecognitionFailure? {
        if self != .apple, let failure = SigLIPRecognizer.unavailable { return failure }
        guard self != .siglip else { return nil }
        guard #available(iOS 27, *) else {
            return RecognitionFailure(
                title: String.app("Needs iOS 27"),
                detail: String.app("Apple’s model can read photos from iOS 27 on. SigLIP 2 works on this iPhone."))
        }
        return AppleRecognizer.unavailable
    }
}

/// Runs the chosen method. It returns names and hints about amounts; nutrition is never asked of
/// a model and comes from Nuvia's foods afterwards.
@MainActor
enum FoodScanner {
    enum Stage { case dish, foods, amounts }

    static func scan(
        _ image: CGImage, with method: RecognitionMethod, update: (Stage) -> Void
    ) async throws(RecognitionFailure) -> MealScan {
        if let failure = method.unavailable { throw failure }
        var suggestions: [DishSuggestion] = []
        if method != .apple {
            update(.dish)
            let result: Result<[DishSuggestion], RecognitionFailure> = await SigLIPRecognizer.shared.suggestions(in: image)
            // Both models at once could be too much for the memory.
            await SigLIPRecognizer.shared.release()
            suggestions = try result.get()
        }
        guard method != .siglip, #available(iOS 27, *) else { return MealScan(suggestions: suggestions) }
        update(.foods)
        let reading = try await AppleRecognizer.reading(
            of: image, suggestions: suggestions.map(\.name), language: L10n.language)
        return MealScan(suggestions: suggestions, reading: reading)
    }

    /// What the photo says about the amounts of `foods`, in the same order. A failure only means
    /// that nothing is known: then usual servings are used.
    static func portions(
        of foods: [String], in image: CGImage, with method: RecognitionMethod, update: (Stage) -> Void
    ) async -> [PortionHint?] {
        guard method != .siglip, !foods.isEmpty, #available(iOS 27, *) else { return [] }
        update(.amounts)
        return await AppleRecognizer.portions(of: foods, in: image, language: L10n.language)
    }
}
