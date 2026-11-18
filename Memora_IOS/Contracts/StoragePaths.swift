//
//  StoragePaths.swift
//  Memora — Cloud Storage convention. MIRROR of Memora_backend/functions/src/contracts/storage.ts
//  Spec: docs/contracts/07-storage.md
//

import Foundation

/// Values must match STORAGE_LIMITS. Write plain literals.
nonisolated enum StorageLimits {
    static let maxPhotosPerMessage = 4
    static let maxPhotosPerMemory = 6
    static let maxPhotoBytes = 10_485_760
    static let maxThumbBytes = 1_048_576
    static let photoMaxPixels = 2048
    static let thumbMaxPixels = 400
    static let jpegQuality = 0.8
    static let maxPhotosPerAIRequest = 4
}

nonisolated enum StoragePaths {
    static let contentType = "image/jpeg"
    /// Custom metadata key every chat/memory photo upload must set.
    static let conversationMetadataKey = "conversationId"

    static func newPhotoId() -> String { UUID().uuidString.lowercased() }

    static func photo(_ uid: String, _ photoId: String) -> String { "users/\(uid)/photos/\(photoId).jpg" }
    static func thumb(_ uid: String, _ photoId: String) -> String { "users/\(uid)/thumbs/\(photoId).jpg" }
    static func avatar(_ uid: String, _ photoId: String) -> String { "users/\(uid)/avatar/\(photoId).jpg" }
    /// Shared default profile picture, used when the profile's avatarPhotoId is nil.
    static func defaultAvatar() -> String { "defaults/avatar.jpg" }
}
