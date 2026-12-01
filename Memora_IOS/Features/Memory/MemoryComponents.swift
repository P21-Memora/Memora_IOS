//
//  MemoryComponents.swift
//  Shared pieces for showing a memory (Preview, Detail, lists).
//

import SwiftUI

/// Generic sheet/cover target by document ID.
struct SheetTarget: Identifiable, Hashable {
    let id: String
}

/// Title, date, body, photos and labels of a memory.
struct MemoryContentView: View {
    let memory: Memory

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text(memory.experienceDate.dateForDisplay().formatted(date: .long, time: .omitted))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(memory.title)
                    .font(.title2.bold())
            }
            Text(memory.body)
                .font(.body)
                .lineSpacing(3)
                .textSelection(.enabled)
            // The first photo is the cover above (MemoryCoverPhoto); a single photo isn't repeated here.
            if memory.photoIds.count > 1 {
                VStack(alignment: .leading, spacing: 8) {
                    Label("Photos", systemImage: "photo.on.rectangle")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .textCase(.uppercase)
                    PhotoGrid(photoIds: memory.photoIds, size: 120)
                        .frame(height: 120)
                }
            }
            if !memory.emotions.isEmpty {
                LabelGroup(title: "Emotions", labels: memory.emotions.map(\.displayName), systemImage: "heart")
            }
            if !memory.tags.isEmpty {
                LabelGroup(title: "Tags", labels: memory.tags.map(MemoryTag.display), systemImage: "number")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Full-width cover at the top of Memory Detail and the draft Preview: the memory's first photo.
/// Tap opens the full-screen viewer with all its photos. Shows nothing when there are no photos.
struct MemoryCoverPhoto: View {
    let photoIds: [String]
    var height: CGFloat = 300
    @State private var viewing: SheetTarget?

    var body: some View {
        if let cover = photoIds.first {
            StoragePhotoView(photoId: cover, thumbnail: false)
                .frame(height: height)
                .frame(maxWidth: .infinity)
                .clipped()
                .contentShape(Rectangle())
                .onTapGesture { viewing = SheetTarget(id: cover) }
                .accessibilityLabel("Cover photo")
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("Opens the photos")
                .fullScreenCover(item: $viewing) { target in
                    PhotoViewer(photoIds: photoIds, startAt: target.id)
                }
        }
    }
}

struct LabelGroup: View {
    let title: String
    let labels: [String]
    let systemImage: String

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: systemImage)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .textCase(.uppercase)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 110), spacing: 8)], alignment: .leading, spacing: 8) {
                ForEach(labels, id: \.self) { label in
                    Text(label)
                        .font(.subheadline.weight(.medium))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .frame(maxWidth: .infinity)
                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title): \(labels.joined(separator: ", "))")
    }
}
