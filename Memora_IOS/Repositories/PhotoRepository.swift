//
//  PhotoRepository.swift
//  Photos in Cloud Storage (items 34–35). Firestore only ever stores photo IDs; paths come from
//  StoragePaths. Uploads are resized JPEGs with metadata stripped, tagged with their conversation.
//  Images are read through the Storage SDK as the signed-in user — never via public URLs.
//

import Foundation
import UIKit
import FirebaseStorage

protocol PhotoRepository {
    /// Resizes, strips EXIF/GPS, uploads original + thumbnail. Returns the new photo ID.
    func upload(_ image: UIImage, uid: String, conversationId: String) async throws -> String
    func image(uid: String, photoId: String, thumbnail: Bool) async throws -> UIImage
    /// Sign out: drop cached images.
    func clearCache()
}

enum PhotoError: Error {
    case encodingFailed
    case tooLarge
    case unreadable
}

enum ImageProcessing {
    /// Redraws the image (which drops all metadata) with its long edge ≤ maxPixels, as JPEG.
    static func jpeg(_ image: UIImage, maxPixels: Int, quality: Double = StorageLimits.jpegQuality) -> Data? {
        let pixelW = image.size.width * image.scale
        let pixelH = image.size.height * image.scale
        guard pixelW > 0, pixelH > 0 else { return nil }
        let ratio = min(1, CGFloat(maxPixels) / max(pixelW, pixelH))
        let target = CGSize(width: floor(pixelW * ratio), height: floor(pixelH * ratio))
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let rendered = UIGraphicsImageRenderer(size: target, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: target))
        }
        return rendered.jpegData(compressionQuality: quality)
    }
}

final class FirebasePhotoRepository: PhotoRepository {
    private let storage: Storage
    private let cache = NSCache<NSString, UIImage>()

    init(storage: Storage) {
        self.storage = storage
        cache.countLimit = 150
    }

    func upload(_ image: UIImage, uid: String, conversationId: String) async throws -> String {
        guard let full = ImageProcessing.jpeg(image, maxPixels: StorageLimits.photoMaxPixels),
              let thumb = ImageProcessing.jpeg(image, maxPixels: StorageLimits.thumbMaxPixels) else {
            throw PhotoError.encodingFailed
        }
        guard full.count <= StorageLimits.maxPhotoBytes, thumb.count <= StorageLimits.maxThumbBytes else {
            throw PhotoError.tooLarge
        }
        let photoId = StoragePaths.newPhotoId()
        let metadata = StorageMetadata()
        metadata.contentType = StoragePaths.contentType
        metadata.customMetadata = [StoragePaths.conversationMetadataKey: conversationId]

        // Thumbnail first so lists can show it as soon as the message is sent.
        _ = try await storage.reference(withPath: StoragePaths.thumb(uid, photoId)).putDataAsync(thumb, metadata: metadata)
        _ = try await storage.reference(withPath: StoragePaths.photo(uid, photoId)).putDataAsync(full, metadata: metadata)

        if let t = UIImage(data: thumb) { cache.setObject(t, forKey: key(photoId, thumbnail: true)) }
        if let f = UIImage(data: full) { cache.setObject(f, forKey: key(photoId, thumbnail: false)) }
        return photoId
    }

    func image(uid: String, photoId: String, thumbnail: Bool) async throws -> UIImage {
        let k = key(photoId, thumbnail: thumbnail)
        if let cached = cache.object(forKey: k) { return cached }
        let path = thumbnail ? StoragePaths.thumb(uid, photoId) : StoragePaths.photo(uid, photoId)
        let limit = Int64(thumbnail ? StorageLimits.maxThumbBytes : StorageLimits.maxPhotoBytes)
        let data = try await storage.reference(withPath: path).data(maxSize: limit)
        guard let image = UIImage(data: data) else { throw PhotoError.unreadable }
        cache.setObject(image, forKey: k)
        return image
    }

    func clearCache() { cache.removeAllObjects() }

    private func key(_ id: String, thumbnail: Bool) -> NSString { "\(id)-\(thumbnail ? "t" : "f")" as NSString }
}
