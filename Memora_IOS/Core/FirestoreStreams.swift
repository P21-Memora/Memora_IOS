//
//  FirestoreStreams.swift
//  Firestore snapshot listeners as AsyncThrowingStreams. The listener is removed automatically
//  when the consuming Task is cancelled (e.g. SwiftUI `.task` when the view disappears).
//

import Foundation
import FirebaseFirestore

enum FirestoreStreams {
    /// Emits the decoded document on every change; `nil` when it does not exist.
    static func document<T: Decodable>(_ ref: DocumentReference, as type: T.Type) -> AsyncThrowingStream<T?, Error> {
        AsyncThrowingStream { continuation in
            let registration = ref.addSnapshotListener { snapshot, error in
                if let error {
                    continuation.finish(throwing: error)
                    return
                }
                guard let snapshot, snapshot.exists else {
                    continuation.yield(nil)
                    return
                }
                do {
                    continuation.yield(try snapshot.data(as: T.self))
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in registration.remove() }
        }
    }

    /// Emits the decoded result list on every change. Documents that fail to decode are skipped
    /// (and trip an assertion in DEBUG) so one bad record cannot blank a whole screen.
    static func query<T: Decodable>(_ query: Query, as type: T.Type) -> AsyncThrowingStream<[Identified<T>], Error> {
        AsyncThrowingStream { continuation in
            let registration = query.addSnapshotListener { snapshot, error in
                if let error {
                    continuation.finish(throwing: error)
                    return
                }
                guard let snapshot else { return }
                continuation.yield(decode(snapshot.documents, as: T.self))
            }
            continuation.onTermination = { _ in registration.remove() }
        }
    }

    static func decode<T: Decodable>(_ documents: [QueryDocumentSnapshot], as type: T.Type) -> [Identified<T>] {
        documents.compactMap { doc in
            do {
                return Identified(id: doc.documentID, value: try doc.data(as: T.self))
            } catch {
                assertionFailure("Contract drift: \(doc.reference.path) does not decode as \(T.self): \(error)")
                return nil
            }
        }
    }
}
