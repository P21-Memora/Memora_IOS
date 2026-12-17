//
//  MemoraError.swift
//  Memora — callable error codes. MIRROR of ERROR_CODES (enums.ts) and errors.ts
//  The backend puts { code, retryable, field?, reason? } in HttpsError.details.
//  Item 9 maps FunctionsErrorDetailsKey → MemoraErrorDetails in the callable client.
//

import Foundation

nonisolated enum CallableName: String, CaseIterable, Sendable {
    case completeOnboarding, updateProfile, createConversation, sendMessage, generateMemoryDraft
    case saveMemory, updateMemory, setFavorite, deleteMemory, getMonthlyInsights, getPeriodInsights
    case deleteAccountData
}

nonisolated enum MemoraErrorCode: String, Codable, CaseIterable, Sendable {
    case unauthenticated, invalidArgument, notFound, requestIdReused, operationInProgress
    case revisionConflict, replyInProgress, notEnoughContent, draftHasEdits, replaceNotConfirmed
    case onboardingIncomplete, photoInvalid, rateLimited, aiUnavailable, aiRefused, aiInvalidOutput
    case accountDeletionInProgress, emailNotVerified, `internal`
}

nonisolated struct MemoraErrorDetails: Codable, Hashable, Sendable {
    let code: MemoraErrorCode
    let retryable: Bool
    let field: String?
    let reason: String?
}

nonisolated struct MemoraError: Error, Hashable, Sendable {
    let details: MemoraErrorDetails

    var code: MemoraErrorCode { details.code }
    var isRetryable: Bool { details.retryable }

    /// Unknown/undecodable server errors and network failures.
    static func unknown(retryable: Bool = true) -> MemoraError {
        MemoraError(details: .init(code: .internal, retryable: retryable, field: nil, reason: nil))
    }

    /// Default user-facing copy. Screens may override for context (e.g. the conversation screen).
    var userMessage: String {
        switch code {
        case .unauthenticated: "Please sign in again."
        case .invalidArgument: "Something in this request isn't valid. Please check and try again."
        case .notFound: "This item no longer exists."
        case .requestIdReused, .internal: "Something went wrong. Please try again."
        case .operationInProgress: "Still working on it…"
        case .revisionConflict: "This memory was changed somewhere else. Reload to see the latest version."
        case .replyInProgress: "Memora is still replying. Please wait a moment."
        case .notEnoughContent: "Tell Memora a bit more about your experience before creating a memory."
        case .draftHasEdits: "Regenerating will replace your edits."
        case .replaceNotConfirmed: "Keeping this draft will update your saved memory."
        case .onboardingIncomplete: "Please finish setting up your profile first."
        case .photoInvalid: "One of the photos couldn't be used. Remove it and try again."
        case .rateLimited: "You've reached the limit for now. Please try again later."
        case .aiUnavailable: "Memora couldn't respond right now. Your message is saved — try again."
        case .aiRefused: "Memora can't help with that request."
        case .aiInvalidOutput: "Memora couldn't produce a good result. Please try again."
        case .accountDeletionInProgress: "Your account is being deleted."
        case .emailNotVerified: "Please verify your email address first."
        }
    }
}
