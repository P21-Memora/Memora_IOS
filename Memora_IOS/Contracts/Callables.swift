//
//  Callables.swift
//  Memora — Cloud Function request/response types. MIRROR of Memora_backend/functions/src/contracts/callables.ts
//  Spec: docs/contracts/03-callables.md
//
//  Requests: optional fields left nil are omitted from the payload (= "unchanged").
//  A double optional (`String??`) means: nil = omit, .some(nil) = set to null.
//  The backend validates everything again; client-side checks are for UX only.
//

import Foundation

nonisolated enum TextLimits {
    static let messageMaxChars = 4000
    static let memoryTitleMaxChars = 120
    static let memoryBodyMaxChars = 10000
    static let memoryReflectionMaxChars = 300
    static let followUpQuestionMaxChars = 160
    static let displayNameMaxChars = 50
    static let genderSelfDescriptionMaxChars = 40
}

/// New idempotency key. Create ONE per user action and reuse it for retries of that action.
nonisolated func newRequestId() -> String { UUID().uuidString.lowercased() }

// MARK: - Shared

nonisolated struct DemographicsInput: Codable, Hashable, Sendable {
    var ageRange: AgeRange?
    var gender: Gender?
    var genderSelfDescription: String?
    var situations: [Situation]
    var relationshipStatus: RelationshipStatus?

    /// Demographics are always sent whole, so nil values must be encoded as null, not omitted.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(ageRange, forKey: .ageRange)
        try c.encode(gender, forKey: .gender)
        try c.encode(genderSelfDescription, forKey: .genderSelfDescription)
        try c.encode(situations.canonical, forKey: .situations)
        try c.encode(relationshipStatus, forKey: .relationshipStatus)
    }
}

nonisolated struct MemoryPatch: Codable, Hashable, Sendable {
    var title: String? = nil
    var body: String? = nil
    var experienceDate: CalendarDate? = nil
    var emotions: [Emotion]? = nil
    /// Stored-form tags (use `.canonicalTags`).
    var tags: [String]? = nil
    /// Memora's reflection: `.some("text")` edits it, `.some(nil)` removes it (sent as null), nil leaves it.
    var reflection: String?? = nil
    var photoIds: [String]? = nil
}

nonisolated struct OkResponse: Codable, Hashable, Sendable {
    let ok: Bool
}

// MARK: - A. Profile

nonisolated struct CompleteOnboardingRequest: Codable, Hashable, Sendable {
    var goals: [Goal]
    var responseStyle: ResponseStyle
    var demographics: DemographicsInput
    var timezone: String
}

nonisolated struct UpdateProfileRequest: Codable, Hashable, Sendable {
    var displayName: String?? = nil
    var avatarPhotoId: String?? = nil
    var timezone: String? = nil
    var goals: [Goal]? = nil
    var responseStyle: ResponseStyle? = nil
    var demographics: DemographicsInput? = nil
    var onboardingStep: Int? = nil
    /// Accept the User Agreement: always UserAgreement.version.
    var acceptedAgreementVersion: String? = nil
}

// MARK: - B. Conversation

nonisolated struct CreateConversationRequest: Codable, Hashable, Sendable {
    var requestId: String
}

nonisolated struct CreateConversationResponse: Codable, Hashable, Sendable {
    let conversationId: String
    let startedOn: CalendarDate
}

/// Retry after a failed reply: resend the SAME request (same requestId).
nonisolated struct SendMessageRequest: Codable, Hashable, Sendable {
    var requestId: String
    var conversationId: String
    var text: String
    var photoIds: [String]
}

nonisolated struct SendMessageResponse: Codable, Hashable, Sendable {
    let userMessageId: String
    let assistantMessageId: String
    let messageRevision: Int
}

// MARK: - C. Memory workflow

nonisolated struct GenerateMemoryDraftRequest: Codable, Hashable, Sendable {
    var requestId: String
    var conversationId: String
    var experienceDate: CalendarDate? = nil
    var replaceDraftId: String? = nil
    var expectedDraftRevision: Int? = nil
    var overwriteEdits: Bool? = nil
}

nonisolated struct GenerateMemoryDraftResponse: Codable, Hashable, Sendable {
    let draftId: String
    let revision: Int
    let sourceMessageRevision: Int
    let replacesMemoryId: String?
}

nonisolated struct SaveMemoryRequest: Codable, Hashable, Sendable {
    var requestId: String
    var draftId: String
    var expectedRevision: Int
    var confirmReplace: Bool
}

nonisolated struct SaveMemoryResponse: Codable, Hashable, Sendable {
    let memoryId: String
    let revision: Int
}

// MARK: - D. Archive

nonisolated struct UpdateMemoryRequest: Codable, Hashable, Sendable {
    var requestId: String
    var memoryId: String
    var expectedRevision: Int
    var patch: MemoryPatch
}

nonisolated struct UpdateMemoryResponse: Codable, Hashable, Sendable {
    let revision: Int
}

nonisolated struct SetFavoriteRequest: Codable, Hashable, Sendable {
    var memoryId: String
    var isFavorite: Bool
}

nonisolated struct SetFavoriteResponse: Codable, Hashable, Sendable {
    let isFavorite: Bool
}

nonisolated struct DeleteMemoryRequest: Codable, Hashable, Sendable {
    var requestId: String
    var memoryId: String
}

// MARK: - F. Insights

nonisolated struct GetMonthlyInsightsRequest: Codable, Hashable, Sendable {
    var requestId: String
    var month: MonthKey
}

nonisolated struct GetMonthlyInsightsResponse: Codable, Hashable, Sendable {
    let month: MonthKey
    let generationStatus: InsightsStatus
    let evidenceRevision: Int
}

/// week: start = first day of the week; year: start = Jan 1; all: start = nil (sent as null).
nonisolated struct GetPeriodInsightsRequest: Codable, Hashable, Sendable {
    var requestId: String
    var kind: InsightsPeriodKind
    var start: CalendarDate?

    private enum CodingKeys: String, CodingKey { case requestId, kind, start }

    init(requestId: String, kind: InsightsPeriodKind, start: CalendarDate?) {
        self.requestId = requestId
        self.kind = kind
        self.start = start
    }

    /// `start` must be present even when nil (the backend requires the key).
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(requestId, forKey: .requestId)
        try c.encode(kind, forKey: .kind)
        try c.encode(start, forKey: .start)
    }
}

nonisolated struct GetPeriodInsightsResponse: Codable, Hashable, Sendable {
    let kind: InsightsPeriodKind
    let start: CalendarDate?
    let generationStatus: InsightsStatus
}

// MARK: - G. Account

nonisolated struct DeleteAccountDataRequest: Codable, Hashable, Sendable {
    var requestId: String
}
