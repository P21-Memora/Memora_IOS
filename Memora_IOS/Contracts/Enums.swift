//
//  Enums.swift
//  Memora — shared contract MIRROR.
//
//  Source of truth: Memora_backend/functions/src/contracts/enums.ts
//  Raw values must match exactly.
//  Display labels live in Enums+Display.swift.
//

import Foundation

// MARK: - Classification

nonisolated enum Emotion: String, Codable, CaseIterable, Sendable {
    case joyful, proud, hopeful, calm, grateful, relieved
    case anxious, stressed, sad, frustrated, uncertain
}

// MARK: - Records

nonisolated enum MemoryStatus: String, Codable, CaseIterable, Sendable {
    case draft, saved, discarded
}

nonisolated enum ConversationStatus: String, Codable, CaseIterable, Sendable {
    case active, memorySaved
}

nonisolated enum MessageRole: String, Codable, CaseIterable, Sendable {
    case user, assistant
}

/// `pending` is client-only (optimistic UI) and never stored.
nonisolated enum DeliveryState: String, Codable, CaseIterable, Sendable {
    case pending, sent, failed
}

// MARK: - Onboarding & profile

nonisolated enum OnboardingState: String, Codable, CaseIterable, Sendable {
    case notStarted, inProgress, completed
}

nonisolated enum Goal: String, Codable, CaseIterable, Sendable {
    case rememberMoments, understandMyself, reflectEmotions, reflectGoals, exploreIdeas
}

nonisolated enum ResponseStyle: String, Codable, CaseIterable, Sendable {
    case gentleSupportive, thoughtfulCurious, briefDirect
}

// MARK: - Backend state (read-only on client)

nonisolated enum OperationType: String, Codable, CaseIterable, Sendable {
    case createConversation, sendMessage, generateMemoryDraft, saveMemory
    case updateMemory, deleteMemory, generateMonthlyInsights, generatePeriodInsights, deleteAccountData
}

nonisolated enum OperationStatus: String, Codable, CaseIterable, Sendable {
    case inProgress, succeeded, failed
}

/// Insights periods besides a month (periodInsights docs; backend contracts/periods.ts).
nonisolated enum InsightsPeriodKind: String, Codable, CaseIterable, Sendable {
    case week, year, all
}

nonisolated enum InsightsStatus: String, Codable, CaseIterable, Sendable {
    case generating, ready, outdated, failed
}

// MARK: - Constants

nonisolated enum SharedConstants {
    static let functionsRegion = "us-central1"
    static let maxGoals = 3
    static let defaultResponseStyle: ResponseStyle = .thoughtfulCurious
}
