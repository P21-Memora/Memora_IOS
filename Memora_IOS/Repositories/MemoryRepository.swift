//
//  MemoryRepository.swift
//  users/{uid}/memories/{id} — drafts and saved memories. Archive queries always filter status == saved.
//

import Foundation
import FirebaseFirestore

/// Opaque pagination position. Pass it back to load the next page.
struct MemoryPageCursor {
    fileprivate let snapshot: DocumentSnapshot
}

struct MemoryPage {
    let items: [Identified<Memory>]
    /// nil when there are no more pages.
    let next: MemoryPageCursor?
}

struct MemoryArchiveFilter: Equatable {
    var favoritesOnly = false
    var from: CalendarDate? = nil
    var through: CalendarDate? = nil
}

/// A tag and how many memories have it.
nonisolated struct TagCount: Hashable, Sendable, Identifiable {
    let tag: String
    let count: Int
    var id: String { tag }

    /// Counts each memory once per tag; most used first, ties alphabetical (= backend tagUsage).
    static func usage(_ tagLists: [[String]]) -> [TagCount] {
        var counts: [String: Int] = [:]
        for list in tagLists { for t in Set(list) { counts[t, default: 0] += 1 } }
        return counts.map { TagCount(tag: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.tag < $1.tag }
    }
}

protocol MemoryRepository {
    /// One memory (draft or saved); nil when it does not exist.
    func memoryStream(uid: String, memoryId: String) -> AsyncThrowingStream<Memory?, Error>
    /// Saved memories, newest experience date first, ties broken by ID.
    func savedMemories(uid: String, filter: MemoryArchiveFilter, limit: Int, after: MemoryPageCursor?) async throws -> MemoryPage
    /// Most recently kept memories (Today).
    func recentSavedStream(uid: String, limit: Int) -> AsyncThrowingStream<[Identified<Memory>], Error>
    /// Saved memories of a month (Calendar, Insights).
    func savedMemories(uid: String, month: MonthKey) async throws -> [Identified<Memory>]
    /// Every saved memory with an experience date in [from, through] (either end open when nil), newest first.
    func savedMemories(uid: String, from: CalendarDate?, through: CalendarDate?) async throws -> [Identified<Memory>]
    /// Every tag on the user's kept memories with its count, most used first (tag suggestions).
    func tagUsage(uid: String) async throws -> [TagCount]

    func generateDraft(_ request: GenerateMemoryDraftRequest) async throws -> GenerateMemoryDraftResponse
    func save(_ request: SaveMemoryRequest) async throws -> SaveMemoryResponse
    func update(_ request: UpdateMemoryRequest) async throws -> UpdateMemoryResponse
    func setFavorite(memoryId: String, isFavorite: Bool) async throws
    func delete(memoryId: String, requestId: String) async throws
}

final class FirebaseMemoryRepository: MemoryRepository {
    private let db: Firestore
    private let callables: any CallableClient

    init(db: Firestore, callables: any CallableClient) {
        self.db = db
        self.callables = callables
    }

    private func saved(_ uid: String) -> Query {
        db.collection(FirestorePath.memories(uid)).whereField("status", isEqualTo: MemoryStatus.saved.rawValue)
    }

    func memoryStream(uid: String, memoryId: String) -> AsyncThrowingStream<Memory?, Error> {
        FirestoreStreams.document(db.document(FirestorePath.memory(uid, memoryId)), as: Memory.self)
    }

    func savedMemories(uid: String, filter: MemoryArchiveFilter, limit: Int, after: MemoryPageCursor?) async throws -> MemoryPage {
        var query = saved(uid)
        if filter.favoritesOnly { query = query.whereField("isFavorite", isEqualTo: true) }
        if let from = filter.from { query = query.whereField("experienceDate", isGreaterThanOrEqualTo: from.description) }
        if let through = filter.through { query = query.whereField("experienceDate", isLessThanOrEqualTo: through.description) }
        query = query
            .order(by: "experienceDate", descending: true)
            .order(by: FieldPath.documentID(), descending: true)
            .limit(to: limit)
        if let after { query = query.start(afterDocument: after.snapshot) }

        let snapshot = try await query.getDocuments()
        let items = FirestoreStreams.decode(snapshot.documents, as: Memory.self)
        let next = snapshot.documents.count == limit ? snapshot.documents.last.map(MemoryPageCursor.init(snapshot:)) : nil
        return MemoryPage(items: items, next: next)
    }

    func recentSavedStream(uid: String, limit: Int) -> AsyncThrowingStream<[Identified<Memory>], Error> {
        FirestoreStreams.query(saved(uid).order(by: "savedAt", descending: true).limit(to: limit), as: Memory.self)
    }

    func savedMemories(uid: String, month: MonthKey) async throws -> [Identified<Memory>] {
        let query = saved(uid).whereField("experienceMonth", isEqualTo: month.description)
        let snapshot = try await query.order(by: "experienceDate", descending: true).getDocuments()
        return FirestoreStreams.decode(snapshot.documents, as: Memory.self)
    }

    func savedMemories(uid: String, from: CalendarDate?, through: CalendarDate?) async throws -> [Identified<Memory>] {
        var query = saved(uid)
        if let from { query = query.whereField("experienceDate", isGreaterThanOrEqualTo: from.description) }
        if let through { query = query.whereField("experienceDate", isLessThanOrEqualTo: through.description) }
        let snapshot = try await query.order(by: "experienceDate", descending: true).getDocuments()
        return FirestoreStreams.decode(snapshot.documents, as: Memory.self)
    }

    func tagUsage(uid: String) async throws -> [TagCount] {
        let snapshot = try await saved(uid).getDocuments()
        return TagCount.usage(snapshot.documents.map { ($0.data()["tags"] as? [String]) ?? [] })
    }

    func generateDraft(_ request: GenerateMemoryDraftRequest) async throws -> GenerateMemoryDraftResponse {
        try await callables.call(.generateMemoryDraft, request, as: GenerateMemoryDraftResponse.self)
    }

    func save(_ request: SaveMemoryRequest) async throws -> SaveMemoryResponse {
        try await callables.call(.saveMemory, request, as: SaveMemoryResponse.self)
    }

    func update(_ request: UpdateMemoryRequest) async throws -> UpdateMemoryResponse {
        try await callables.call(.updateMemory, request, as: UpdateMemoryResponse.self)
    }

    func setFavorite(memoryId: String, isFavorite: Bool) async throws {
        _ = try await callables.call(.setFavorite, SetFavoriteRequest(memoryId: memoryId, isFavorite: isFavorite),
                                     as: SetFavoriteResponse.self)
    }

    func delete(memoryId: String, requestId: String) async throws {
        _ = try await callables.call(.deleteMemory, DeleteMemoryRequest(requestId: requestId, memoryId: memoryId),
                                     as: OkResponse.self)
    }
}
