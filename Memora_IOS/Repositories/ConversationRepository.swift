//
//  ConversationRepository.swift
//  users/{uid}/conversations/{cid} and its messages.
//

import Foundation
import FirebaseFirestore

protocol ConversationRepository {
    func conversationStream(uid: String, conversationId: String) -> AsyncThrowingStream<Conversation?, Error>
    /// All messages in sequence order.
    func messagesStream(uid: String, conversationId: String) -> AsyncThrowingStream<[Identified<Message>], Error>
    /// The most recently updated conversation without a saved memory (Today → Continue), if any.
    func latestActiveConversationStream(uid: String) -> AsyncThrowingStream<Identified<Conversation>?, Error>

    /// Pass a requestId from `newRequestId()`; reuse the same one when retrying.
    func createConversation(requestId: String) async throws -> CreateConversationResponse
    /// Retry after a failed reply = call again with the SAME request.
    func sendMessage(_ request: SendMessageRequest) async throws -> SendMessageResponse
}

final class FirebaseConversationRepository: ConversationRepository {
    private let db: Firestore
    private let callables: any CallableClient

    init(db: Firestore, callables: any CallableClient) {
        self.db = db
        self.callables = callables
    }

    func conversationStream(uid: String, conversationId: String) -> AsyncThrowingStream<Conversation?, Error> {
        FirestoreStreams.document(db.document(FirestorePath.conversation(uid, conversationId)), as: Conversation.self)
    }

    func messagesStream(uid: String, conversationId: String) -> AsyncThrowingStream<[Identified<Message>], Error> {
        let query = db.collection(FirestorePath.messages(uid, conversationId)).order(by: "sequence")
        return FirestoreStreams.query(query, as: Message.self)
    }

    func latestActiveConversationStream(uid: String) -> AsyncThrowingStream<Identified<Conversation>?, Error> {
        let query = db.collection(FirestorePath.conversations(uid))
            .whereField("status", isEqualTo: ConversationStatus.active.rawValue)
            .order(by: "updatedAt", descending: true)
            .limit(to: 1)
        let source = FirestoreStreams.query(query, as: Conversation.self)
        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    for try await list in source { continuation.yield(list.first) }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    func createConversation(requestId: String) async throws -> CreateConversationResponse {
        try await callables.call(.createConversation, CreateConversationRequest(requestId: requestId),
                                 as: CreateConversationResponse.self)
    }

    func sendMessage(_ request: SendMessageRequest) async throws -> SendMessageResponse {
        try await callables.call(.sendMessage, request, as: SendMessageResponse.self)
    }
}
