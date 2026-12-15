import Foundation
import FoundationModels
import NuviaCore

/// Why a model could not do its work, in words for the user.
struct ModelFailure: Error, Equatable {
    let title: String
    let detail: String
    /// Apple's guardrails or the model itself turned the request down. Nothing is wrong with the
    /// model, so Nuvia may answer from its own calculation, saying so.
    var isDeclined = false
}

/// Apple's on-device model, shared by the food scanner and the assistant. `SystemLanguageModel` is
/// named explicitly and there is no other model to fall back to: when it cannot run, the caller
/// gets a failure.
@MainActor
enum AppleModel {
    static var model: SystemLanguageModel { .default }

    /// Why the model cannot run now, or nil when it is ready.
    static var unavailable: ModelFailure? {
        switch model.availability {
        case .available:
            nil
        case .unavailable(.deviceNotEligible):
            ModelFailure(
                title: String.app("Not supported on this iPhone"),
                detail: String.app("iOS reports that this iPhone cannot run Apple’s on-device model."))
        case .unavailable(.appleIntelligenceNotEnabled):
            ModelFailure(
                title: String.app("Apple Intelligence is off"),
                detail: String.app("Turn it on in Settings. The iPhone and Siri must use the same language."))
        case .unavailable(.modelNotReady):
            ModelFailure(
                title: String.app("Apple’s model is not ready"),
                detail: String.app("iOS may still be downloading it. Connect to Wi-Fi and power, then try again later."))
        case .unavailable(let reason):
            ModelFailure(title: String.app("Apple’s model is unavailable"), detail: String(describing: reason))
        }
    }

    /// Nil when the error is none of those that Apple documents.
    static func failure(for error: any Error) -> ModelFailure? {
        if let error = error as? LanguageModelError {
            switch error {
            case .guardrailViolation(let context):
                return ModelFailure(title: String.app("Blocked by Apple’s safety filter"), detail: context.debugDescription, isDeclined: true)
            case .refusal(let context):
                return ModelFailure(title: String.app("Apple’s model refused to answer"), detail: context.debugDescription, isDeclined: true)
            case .rateLimited(let context):
                return ModelFailure(title: String.app("Too many requests. Wait a moment."), detail: context.debugDescription)
            case .timeout(let context):
                return ModelFailure(title: String.app("Apple’s model took too long"), detail: context.debugDescription)
            case .unsupportedLanguageOrLocale(let context):
                return ModelFailure(title: String.app("Language not supported"), detail: context.debugDescription)
            default:
                break
            }
        }
        if case .assetsUnavailable(let context) = error as? SystemLanguageModel.Error {
            return ModelFailure(title: String.app("Apple’s model is not ready"), detail: context.debugDescription)
        }
        return nil
    }
}

extension LibraryLanguage {
    /// For Apple's model, which is told the language in this form.
    var promptLocale: Locale { Locale(identifier: self == .french ? "fr_FR" : "en_US") }
}
