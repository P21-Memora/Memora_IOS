//
//  InsightsRepository.swift
//  users/{uid}/monthlyInsights/{YYYY-MM} and users/{uid}/periodInsights/{id} (week/year/all).
//  Screens render from the streams; `refresh` asks the backend to bring counts up to date and
//  (if needed) generate the narrative once.
//

import Foundation
import FirebaseFirestore

protocol InsightsRepository {
    /// nil when the month has never had a saved memory.
    func insightsStream(uid: String, month: MonthKey) -> AsyncThrowingStream<MonthlyInsights?, Error>
    func refresh(month: MonthKey, requestId: String) async throws -> GetMonthlyInsightsResponse
    /// nil until getPeriodInsights has run once for the period.
    func periodStream(uid: String, id: String) -> AsyncThrowingStream<PeriodInsights?, Error>
    func refreshPeriod(kind: InsightsPeriodKind, start: CalendarDate?, requestId: String) async throws -> GetPeriodInsightsResponse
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

    func periodStream(uid: String, id: String) -> AsyncThrowingStream<PeriodInsights?, Error> {
        FirestoreStreams.document(db.document(FirestorePath.periodInsights(uid, id)), as: PeriodInsights.self)
    }

    func refreshPeriod(kind: InsightsPeriodKind, start: CalendarDate?, requestId: String) async throws -> GetPeriodInsightsResponse {
        try await callables.call(.getPeriodInsights, GetPeriodInsightsRequest(requestId: requestId, kind: kind, start: start),
                                 as: GetPeriodInsightsResponse.self)
    }
}
