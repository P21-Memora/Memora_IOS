//
//  MemoryComponents.swift
//  Shared pieces for showing a memory (Preview, Detail, lists).
//

import SwiftUI

/// Generic sheet/cover target by document ID.
struct SheetTarget: Identifiable, Hashable {
    let id: String
}

/// Title, date, body, photos, emotions and tags of a memory (Afterglow type and chips).
struct MemoryContentView: View {
    let memory: Memory
    /// The draft Preview shows the date in its own header row.
    var showsDate = true

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 6) {
                if showsDate {
                    Text(memory.experienceDate.dateForDisplay().formatted(date: .long, time: .omitted))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.inkSoft)
                }
                Text(memory.title)
                    .font(.title.weight(.heavy))
                    .foregroundStyle(Theme.ink)
            }
            Text(memory.body)
                .font(.body)
                .lineSpacing(4)
                .foregroundStyle(Theme.ink)
                .textSelection(.enabled)
            if let reflection = memory.reflection, !reflection.isEmpty {
                ReflectionBlock(text: reflection)
            }
            // The cover is drawn by the caller (MemoryCoverPhoto); a single photo isn't repeated here.
            if memory.photoIds.count > 1 {
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(title: "Photos")
                    PhotoGrid(photoIds: memory.photoIds, size: 120)
                        .frame(height: 120)
                }
            }
            if !memory.emotions.isEmpty || !memory.tags.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    if !memory.emotions.isEmpty {
                        FlowLayout(spacing: 6) {
                            ForEach(memory.emotions, id: \.self) { EmotionChip(emotion: $0) }
                        }
                        .accessibilityElement(children: .combine)
                        .accessibilityLabel("Emotions: \(memory.emotions.map(\.displayName).joined(separator: ", "))")
                    }
                    if !memory.tags.isEmpty {
                        Text(memory.tags.map(MemoryTag.display).joined(separator: " "))
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Theme.plumInk)
                            .accessibilityLabel("Tags: \(memory.tags.joined(separator: ", "))")
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Memora's reflection under a memory: its own voice, labelled and visually apart from the user's words.
struct ReflectionBlock: View {
    let text: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                MemoraOrb(size: 16)
                Text("Memora's reflection")
                    .font(.caption.weight(.heavy))
                    .foregroundStyle(Theme.plumInk)
                    .textCase(.uppercase)
            }
            Text(text)
                .font(.callout)
                .italic()
                .lineSpacing(3)
                .foregroundStyle(Theme.ink)
                .textSelection(.enabled)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.plumTint.opacity(0.7), in: RoundedRectangle(cornerRadius: 18))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Memora's reflection: \(text)")
    }
}

/// Small heavy caption over a group ("PHOTOS").
struct SectionLabel: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.caption.weight(.heavy))
            .foregroundStyle(Theme.inkSoft)
            .textCase(.uppercase)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Full-width cover at the top of Memory Detail and the draft Preview: the memory's first photo.
/// Tap opens the full-screen viewer with all its photos. Shows nothing when there are no photos.
struct MemoryCoverPhoto: View {
    let photoIds: [String]
    var height: CGFloat = 300
    /// 0 = edge to edge; the draft Preview rounds it inside its card.
    var cornerRadius: CGFloat = 0
    /// Memory Detail fades the bottom of the photo into the page background.
    var fadesInto: Color? = nil
    @State private var viewing: SheetTarget?

    var body: some View {
        if let cover = photoIds.first {
            StoragePhotoView(photoId: cover, thumbnail: false)
                .frame(height: height)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .bottom) {
                    if let fadesInto {
                        LinearGradient(colors: [fadesInto.opacity(0), fadesInto], startPoint: .top, endPoint: .bottom)
                            .frame(height: height * 0.4)
                            .allowsHitTesting(false)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: cornerRadius))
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
