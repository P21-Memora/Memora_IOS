//
//  ProfileRepository.swift
//  users/{uid} — read by listener, written only through callables.
//

import Foundation
import FirebaseFirestore

protocol ProfileRepository {
    /// nil until the backend has created the profile.
    func profileStream(uid: String) -> AsyncThrowingStream<UserProfile?, Error>
    func completeOnboarding(_ request: CompleteOnboardingRequest) async throws
    /// Onboarding progress and You → settings.
    func updateProfile(_ request: UpdateProfileRequest) async throws
    /// Deletes all of the user's data and their account (item 53).
    func deleteAccountData(requestId: String) async throws
}

final class FirebaseProfileRepository: ProfileRepository {
    private let db: Firestore
    private let callables: any CallableClient

    init(db: Firestore, callables: any CallableClient) {
        self.db = db
        self.callables = callables
    }

    func profileStream(uid: String) -> AsyncThrowingStream<UserProfile?, Error> {
        FirestoreStreams.document(db.document(FirestorePath.user(uid)), as: UserProfile.self)
    }

    func completeOnboarding(_ request: CompleteOnboardingRequest) async throws {
        _ = try await callables.call(.completeOnboarding, request, as: OkResponse.self)
    }

    func updateProfile(_ request: UpdateProfileRequest) async throws {
        _ = try await callables.call(.updateProfile, request, as: OkResponse.self)
    }

    func deleteAccountData(requestId: String) async throws {
        _ = try await callables.call(.deleteAccountData, DeleteAccountDataRequest(requestId: requestId), as: OkResponse.self)
    }
}
