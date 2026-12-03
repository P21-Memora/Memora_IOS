//
//  Model.swift
//  Memora — Firestore document models. MIRROR of Memora_backend/functions/src/contracts/model.ts
//  Spec: docs/contracts/01-data-model.md
//
//  Read-only on the client: all writes go through Cloud Functions.
//  Property names must match the TS *_FIELDS lists exactly (compare by hand when changing).
//  Firestore Timestamps decode as `Date`. Document IDs are attached by repositories
//  (item 9 adds `@DocumentID` once the Firebase SDK is in the project).
//

import Foundation

nonisolated enum FirestoreCollection: String, CaseIterable, Sendable {
    case users, conversations, messages, memories, monthlyInsights, periodInsights, operations
}

nonisolated enum FirestorePath {
    static func user(_ uid: String) -> String { "users/\(uid)" }
    static func conversations(_ uid: String) -> String { "users/\(uid)/conversations" }
    static func conversation(_ uid: String, _ cid: String) -> String { "users/\(uid)/conversations/\(cid)" }
    static func messages(_ uid: String, _ cid: String) -> String { "users/\(uid)/conversations/\(cid)/messages" }
    static func memories(_ uid: String) -> String { "users/\(uid)/memories" }
    static func memory(_ uid: String, _ id: String) -> String { "users/\(uid)/memories/\(id)" }
    static func monthlyInsightsCollection(_ uid: String) -> String { "users/\(uid)/monthlyInsights" }
    static func monthlyInsights(_ uid: String, _ month: MonthKey) -> String { "users/\(uid)/monthlyInsights/\(month)" }
    /// id: week-YYYY-MM-DD, year-YYYY, all
    static func periodInsights(_ uid: String, _ id: String) -> String { "users/\(uid)/periodInsights/\(id)" }
}

// MARK: - Shared sub-objects

nonisolated struct Lease: Codable, Hashable, Sendable {
    let operationId: String
    let expiresAt: Date
}

nonisolated struct EvidencedText: Codable, Hashable, Sendable {
    let text: String
    let evidenceMemoryIds: [String]
}

// MARK: - users/{uid}

nonisolated struct UserDemographics: Codable, Hashable, Sendable {
    let ageRange: AgeRange?
    let gender: Gender?
    let genderSelfDescription: String?
    let situations: [Situation]
    let relationshipStatus: RelationshipStatus?
}

nonisolated struct UserProfile: Codable, Hashable, Sendable {
    let schemaVersion: Int
    let displayName: String?
    let avatarPhotoId: String?
    let timezone: String
    let goals: [Goal]
    let responseStyle: ResponseStyle
    let demographics: UserDemographics
    let onboardingState: OnboardingState
    let onboardingStep: Int
    let profileVersion: Int
    let onboardingCompletedAt: Date?
    let currentStreak: Int
    let longestStreak: Int
    let lastReflectionDate: CalendarDate?
    /// UserAgreement.version the user accepted; nil = not yet (also missing on older profiles).
    let acceptedAgreementVersion: String?
    let agreementAcceptedAt: Date?
    let createdAt: Date
    let updatedAt: Date
}

// MARK: - users/{uid}/conversations/{cid}

nonisolated struct Conversation: Codable, Hashable, Sendable {
    let schemaVersion: Int
    let status: ConversationStatus
    let title: String?
    let startedOn: CalendarDate
    let messageRevision: Int
    let lastMessageAt: Date?
    let linkedMemoryId: String?
    let currentDraftId: String?
    let replyLease: Lease?
    let runningSummary: String?
    let summaryThroughSequence: Int?
    let createdAt: Date
    let updatedAt: Date
}

// MARK: - users/{uid}/conversations/{cid}/messages/{mid}

nonisolated struct Message: Codable, Hashable, Sendable {
    let schemaVersion: Int
    let role: MessageRole
    let text: String
    let photoIds: [String]
    let sequence: Int
    let deliveryState: DeliveryState
    let failureCode: String?
    let requestId: String
    let createdAt: Date
}

// MARK: - users/{uid}/memories/{id}

nonisolated struct MemoryAISuggestion: Codable, Hashable, Sendable {
    let title: String
    let body: String
    let emotions: [Emotion]
    let tags: [String]
    /// Memora's reflection as proposed (nil = none). Missing on older drafts → nil.
    let reflection: String?
    /// One question about the most important missing detail (nil = story feels complete).
    let followUpQuestion: String?
}

nonisolated struct GenerationInfo: Codable, Hashable, Sendable {
    let modelId: String
    let promptVersion: String
    let schemaVersion: String
    let generatedAt: Date
    let evidenceMessageIds: [String]
}

nonisolated struct Memory: Codable, Hashable, Sendable {
    let schemaVersion: Int
    let status: MemoryStatus
    let title: String
    let body: String
    let experienceDate: CalendarDate
    let experienceMonth: MonthKey
    let emotions: [Emotion]
    /// Stored form (Tag.swift), user order, ≤ MemoryTag.maxPerMemory.
    let tags: [String]
    /// Memora's reflection as the user kept it; nil = none, removed, or a memory from before Dec 2026.
    let reflection: String?
    let photoIds: [String]
    let isFavorite: Bool
    let revision: Int
    let sourceConversationId: String
    let sourceMessageRevision: Int
    let replacesMemoryId: String?
    let aiSuggestion: MemoryAISuggestion?
    let generation: GenerationInfo?
    let savedAt: Date?
    let createdAt: Date
    let updatedAt: Date
}

// MARK: - users/{uid}/monthlyInsights/{YYYY-MM}

nonisolated struct InsightsCounts: Codable, Hashable, Sendable {
    let sourceRevision: Int
    let savedMemoryCount: Int
    /// Keyed by Emotion raw value.
    let emotions: [String: Int]
    /// Tag → number of this month's kept memories with it; only used tags.
    let tags: [String: Int]

    func count(_ e: Emotion) -> Int { emotions[e.rawValue] ?? 0 }
    func count(tag: String) -> Int { tags[tag] ?? 0 }

    private enum CodingKeys: String, CodingKey { case sourceRevision, savedMemoryCount, emotions, tags }

    init(sourceRevision: Int, savedMemoryCount: Int, emotions: [String: Int], tags: [String: Int]) {
        self.sourceRevision = sourceRevision
        self.savedMemoryCount = savedMemoryCount
        self.emotions = emotions
        self.tags = tags
    }

    /// `tags` may be missing on counts written before tags existed; the backend rewrites them on the next refresh.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sourceRevision = try c.decode(Int.self, forKey: .sourceRevision)
        savedMemoryCount = try c.decode(Int.self, forKey: .savedMemoryCount)
        emotions = try c.decode([String: Int].self, forKey: .emotions)
        tags = try c.decodeIfPresent([String: Int].self, forKey: .tags) ?? [:]
    }
}

nonisolated struct InsightsNarrative: Codable, Hashable, Sendable {
    let summaryTitle: String
    let summaryBody: String
    let emotionalSummary: EvidencedText
    let comparison: EvidencedText?
}

nonisolated struct MonthlyInsights: Codable, Hashable, Sendable {
    let schemaVersion: Int
    let month: MonthKey
    let evidenceRevision: Int
    let generationStatus: InsightsStatus
    let generationLease: Lease?
    let sourceRevision: Int?
    let previousMonthRevision: Int?
    let promptVersion: String?
    let modelId: String?
    let generatedAt: Date?
    let counts: InsightsCounts?
    let narrative: InsightsNarrative?
    let failureCode: String?
    let updatedAt: Date
}

// MARK: - users/{uid}/periodInsights/{week-YYYY-MM-DD | year-YYYY | all}

/// Insights for a week, a year or all time. The narrative is stamped with a fingerprint of the
/// memories it was written from; getPeriodInsights regenerates when they change.
nonisolated struct PeriodInsights: Codable, Hashable, Sendable {
    let schemaVersion: Int
    let kind: InsightsPeriodKind
    let start: CalendarDate?
    let end: CalendarDate?
    let generationStatus: InsightsStatus
    let generationLease: Lease?
    let fingerprint: String?
    let promptVersion: String?
    let modelId: String?
    let generatedAt: Date?
    let counts: InsightsCounts?
    let narrative: InsightsNarrative?
    let failureCode: String?
    let updatedAt: Date
}
