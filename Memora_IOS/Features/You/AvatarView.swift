//
//  AvatarView.swift
//  The user's profile picture (users/{uid}/avatar/{id}.jpg), or the shared default from Storage
//  when the profile has no avatarPhotoId. Falls back to a system symbol if neither can load.
//

import SwiftUI

struct AvatarView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    let photoId: String?
    var size: CGFloat = 72

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            } else if failed {
                Image(systemName: "person.crop.circle.fill")
                    .resizable()
                    .scaledToFit()
                    .foregroundStyle(.tint)
            } else {
                Circle().fill(Color(.tertiarySystemFill))
                ProgressView()
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .task(id: photoId ?? "default") {
            guard let uid = session.uid else { return }
            failed = false
            do {
                image = try await deps.photos.avatar(uid: uid, photoId: photoId)
            } catch {
                image = nil
                failed = true
            }
        }
        .accessibilityLabel(photoId == nil ? "Default profile picture" : "Profile picture")
    }
}
