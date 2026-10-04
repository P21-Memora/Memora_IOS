//
//  InsightsRepository.swift
//  users/{uid}/monthlyInsights/{YYYY-MM}. Screens render from the stream; `refresh` asks the
//  backend to bring counts up to date and (if needed) generate the narrative once.
//

import Foundation
import FirebaseFirestore

protocol InsightsRepository {
    /// nil when the month has never had a saved memory.
    func insightsStream(uid: String, month: MonthKey) -> AsyncThrowingStream<MonthlyInsights?, Error>
    func refresh(month: MonthKey, requestId: String) async throws -> GetMonthlyInsightsResponse
}

final class FirebaseInsightsRepository: InsightsRepository {
    private let db: Firestore
    private let callables: any CallableClient

    init(db: Firestore, callables: any CallableClient) {
        self.db = db
        self.callables = callables
    }

    func insightsStream(uid: String, month: MonthKey) -> AsyncThrowingStream<MonthlyInsights?, Error> {
        FirestoreStreams.document(db.document(FirestorePath.monthlyInsights(uid, month)), as: MonthlyInsights.self)
    }

    func refresh(month: MonthKey, requestId: String) async throws -> GetMonthlyInsightsResponse {
        try await callables.call(.getMonthlyInsights, GetMonthlyInsightsRequest(requestId: requestId, month: month),
                                 as: GetMonthlyInsightsResponse.self)
    }
}
