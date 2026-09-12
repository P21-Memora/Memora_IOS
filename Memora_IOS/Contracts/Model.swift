//
//  Model.swift
//  Memora — Firestore document models. MIRROR of functions/src/contracts/model.ts
//  Spec: docs/contracts/01-data-model.md · Check: node scripts/check-contracts.mjs
//
//  Read-only on the client: all writes go through Cloud Functions.
//  Property names must match the TS *_FIELDS lists exactly (the check enforces it).
//  Firestore Timestamps decode as `Date`. Document IDs are attached by repositories
//  (item 9 adds `@DocumentID` once the Firebase SDK is in the project).
//

import Foundation

nonisolated enum FirestoreCollection: String, CaseIterable, Sendable {
    case users, conversations, messages, memories, monthlyInsights, operations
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
    let lifeAreas: [LifeArea]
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
    let lifeAreas: [LifeArea]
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
    /// Keyed by LifeArea raw value.
    let lifeAreas: [String: Int]

    func count(_ e: Emotion) -> Int { emotions[e.rawValue] ?? 0 }
    func count(_ a: LifeArea) -> Int { lifeAreas[a.rawValue] ?? 0 }
}

nonisolated struct InsightsNarrative: Codable, Hashable, Sendable {
    let summaryTitle: String
    let summaryBody: String
    let emotionalSummary: EvidencedText
    let comparison: EvidencedText?
    /// Keyed by LifeArea raw value; only areas with ≥ 1 memory.
    let areaSummaries: [String: EvidencedText]

    func summary(for area: LifeArea) -> EvidencedText? { areaSummaries[area.rawValue] }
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
