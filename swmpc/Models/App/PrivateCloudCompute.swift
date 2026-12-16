//
//  PrivateCloudCompute.swift
//  swmpc
//
//  Created by Camille Scholtz on 12/07/2026.
//

import Foundation
import FoundationModels

/// Status, quota, and error helpers for Apple's server-side foundation model
/// on Private Cloud Compute.
///
/// Generation itself goes through the shared session path in
/// `IntelligenceManager` (see `IntelligenceProvider.makeModel()`).
///
/// Requires the `com.apple.developer.private-cloud-compute` entitlement and a
/// device that supports Apple Intelligence. No API token is needed.
nonisolated enum PrivateCloudCompute {
    /// Whether Private Cloud Compute can serve a request right now.
    enum Status {
        case available
        /// The device does not support Apple Intelligence.
        case deviceNotEligible
        /// Apple Intelligence is turned off, or its assets are not ready yet.
        case systemNotReady
        /// The daily request quota is used up until `resetDate`.
        case quotaReached(resetDate: Date?)
    }

    private static let model = PrivateCloudComputeLanguageModel()

    /// The current availability of the model, including its quota.
    static var status: Status {
        switch model.availability {
        case .available:
            let quota = model.quotaUsage
            return quota.isLimitReached ? .quotaReached(resetDate: quota.resetDate) : .available
        case .unavailable(.deviceNotEligible):
            return .deviceNotEligible
        case .unavailable:
            return .systemNotReady
        }
    }

    /// Whether the device and system are ready, and quota remains.
    static var isAvailable: Bool {
        if case .available = status {
            true
        } else {
            false
        }
    }

    /// The size of the model's context window, in tokens.
    static var contextSize: Int {
        get async throws {
            try await model.contextSize
        }
    }

    /// Shows the system's offer to raise the request quota, when there is
    /// one.
    @MainActor
    static func suggestLimitIncrease() {
        model.quotaUsage.limitIncreaseSuggestion?.show()
    }

    /// Whether the system currently offers a way to raise the request quota.
    static var canSuggestLimitIncrease: Bool {
        model.quotaUsage.limitIncreaseSuggestion != nil
    }

    /// Translates a FoundationModels error into an `IntelligenceManagerError`
    /// whose message tells the user what went wrong.
    ///
    /// - Parameter error: An error thrown while generating.
    /// - Returns: The matching `IntelligenceManagerError`, or `nil` when the
    ///            error is not a FoundationModels error this app handles.
    ///            Errors from `ChatCompletionsLanguageModel` are translated
    ///            by `IntelligenceManagerError.translate(_:)`.
    static func translate(_ error: any Error) -> IntelligenceManagerError? {
        switch error {
        case let error as PrivateCloudComputeLanguageModel.Error:
            switch error {
            case .networkFailure:
                .network
            case let .quotaLimitReached(info):
                .quotaReached(resetDate: info.resetDate)
            case .serviceUnavailable:
                .serviceUnavailable
            @unknown default:
                nil
            }
        case let error as LanguageModelError:
            switch error {
            case let .contextSizeExceeded(info):
                .contextSizeExceeded(contextSize: info.contextSize, tokenCount: info.tokenCount)
            case .rateLimited:
                .rateLimited
            case .guardrailViolation, .refusal:
                .refused
            case .unsupportedLanguageOrLocale:
                .unsupportedLanguage
            case .timeout:
                .timeout
            default:
                nil
            }
        default:
            nil
        }
    }
}
