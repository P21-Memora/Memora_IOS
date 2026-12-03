//
//  MemoryShareView.swift
//  Memory Detail → "…" → Share as Image. Renders the memory, with all its photos, as one picture card (with the user's
//  picture, name and the time it's shared, unless switched off) on device and
//  hands it to the iOS share sheet (Messages, Instagram, Save Image…). Nothing goes to the backend
//  and no link is created. Change the card's look in MemoryShareCard only.
//

import SwiftUI

/// The picture that gets shared. Always rendered in light mode so it looks the same everywhere.
struct MemoryShareCard: View {
    let memory: Memory
    /// The memory's photos in order, already loaded (ImageRenderer can't wait for async views).
    let photos: [UIImage]
    /// Who shared it; nil hides the header row.
    var author: Author? = nil
    /// Memora's reflection, only when the user switches it on (off by default).
    var reflection: String? = nil

    struct Author {
        let name: String
        let avatar: UIImage?
        /// When the card was made for sharing.
        let sharedAt: Date
    }

    static let width: CGFloat = 360
    static let bodyLines = 9

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let author {
                authorRow(author).padding(.bottom, 14)
            }
            if !photos.isEmpty {
                photoGrid.padding(.bottom, 18)
            }
            Text(memory.experienceDate.dateForDisplay().formatted(date: .long, time: .omitted))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
            Text(memory.title)
                .font(.title2.weight(.heavy))
                .foregroundStyle(Theme.ink)
                .padding(.top, 4)
            Text(memory.body)
                .font(.body)
                .lineSpacing(3)
                .foregroundStyle(Theme.ink)
                .lineLimit(Self.bodyLines)
                .padding(.top, 10)
            if let reflection {
                ReflectionBlock(text: reflection)
                    .padding(.top, 12)
            }
            if !labels.isEmpty {
                Text(labels)
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Theme.plumInk)
                    .lineLimit(2)
                    .padding(.top, 14)
            }
            HStack(spacing: 6) {
                MemoraOrb(size: 14)
                Text("Memora")
            }
            .font(.caption.weight(.heavy))
            .foregroundStyle(Theme.inkSoft)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, 18)
        }
        .padding(16)
        .frame(width: Self.width, alignment: .leading)
        .background(
            // The Afterglow sky, always in its light colours (the card is rendered in light mode).
            LinearGradient(stops: [.init(color: Theme.skyTop, location: 0), .init(color: Theme.skyMid, location: 0.3),
                                   .init(color: Theme.mist, location: 0.7)],
                           startPoint: .top, endPoint: .bottom)
        )
        .environment(\.colorScheme, .light)
    }

    /// Avatar, name, and when it was shared ("Shared Nov 30, 2026, 8:00 PM").
    private func authorRow(_ author: Author) -> some View {
        HStack(spacing: 10) {
            Group {
                if let avatar = author.avatar {
                    Image(uiImage: avatar).resizable().aspectRatio(contentMode: .fill)
                } else {
                    Image(systemName: "person.crop.circle.fill").resizable().foregroundStyle(Theme.inkSoft)
                }
            }
            .frame(width: 40, height: 40)
            .clipShape(Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(author.name).font(.subheadline.weight(.heavy)).foregroundStyle(Theme.ink).lineLimit(1)
                Text("Shared " + author.sharedAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption).foregroundStyle(Theme.inkSoft).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Photos

    static let gap: CGFloat = 4

    /// Photos per row: 1 → [1], 2 → [2], 3 → [1, 2], 4 → [2, 2], 5 → [2, 3], 6 → [3, 3].
    static func rows(for count: Int) -> [Int] {
        switch count {
        case 0: []
        case 1: [1]
        case 2: [2]
        case 3: [1, 2]
        case 4: [2, 2]
        case 5: [2, 3]
        default: [3, 3]
        }
    }

    private var photoGrid: some View {
        let inner = Self.width - 32
        let rows = Self.rows(for: min(photos.count, 6))
        let starts = rows.indices.map { rows.prefix($0).reduce(0, +) }
        return VStack(spacing: Self.gap) {
            ForEach(rows.indices, id: \.self) { r in
                let n = rows[r]
                let tileWidth = (inner - Self.gap * CGFloat(n - 1)) / CGFloat(n)
                // A lone photo is 4:3 (half height above two more); two per row 0.85 of square; three square.
                let height = n == 1 ? inner * (rows.count == 1 ? 0.75 : 0.5) : (n == 2 ? tileWidth * 0.85 : tileWidth)
                HStack(spacing: Self.gap) {
                    ForEach(0..<n, id: \.self) { i in
                        Image(uiImage: photos[starts[r] + i])
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: tileWidth, height: height)
                            .clipped()
                    }
                }
            }
        }
        .frame(width: inner)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    /// "Proud · Hopeful   #travel #family"
    private var labels: String {
        let emotions = memory.emotions.map(\.displayName).joined(separator: " · ")
        let tags = memory.tags.map(MemoryTag.display).joined(separator: " ")
        return [emotions, tags].filter { !$0.isEmpty }.joined(separator: "   ")
    }
}

/// Preview of the card with a Share button. Opened as a sheet from Memory Detail.
struct MemoryShareView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale

    let memory: Memory

    @State private var photos: [UIImage] = []
    @State private var photosLoaded = false
    @State private var includePhoto = true
    @State private var includeAuthor = true
    /// Memora's reflection is the app's words, not the user's: off unless they turn it on.
    @State private var includeReflection = false
    @State private var avatar: UIImage?
    @State private var isLoadingPhoto = false
    @State private var rendered: UIImage?

    private var hasPhoto: Bool { !memory.photoIds.isEmpty }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    Group {
                        if let rendered {
                            Image(uiImage: rendered)
                                .resizable()
                                .scaledToFit()
                                .clipShape(RoundedRectangle(cornerRadius: 20))
                                .shadow(color: .black.opacity(0.15), radius: 12, y: 4)
                                .accessibilityLabel("Preview of the shared image: \(memory.title)")
                        } else {
                            ProgressView("Preparing image…").frame(height: 300)
                        }
                    }
                    .frame(maxWidth: MemoryShareCard.width)

                    if memory.reflection != nil {
                        Toggle(isOn: $includeReflection) {
                            Label("Include Memora's reflection", systemImage: "sparkles")
                        }
                        .padding(.horizontal, 4)
                    }
                    Toggle(isOn: $includeAuthor) {
                        Label("Show my name and picture", systemImage: "person.crop.circle")
                    }
                    .padding(.horizontal, 4)
                    if hasPhoto {
                        Toggle(isOn: $includePhoto) {
                            Label(memory.photoIds.count > 1 ? "Include photos" : "Include photo", systemImage: "photo")
                        }
                        .disabled(isLoadingPhoto)
                        .padding(.horizontal, 4)
                    }
                    Text("Only this picture is shared. Memora doesn't create a link or keep a copy.")
                        .font(.footnote)
                        .foregroundStyle(Theme.inkSoft)
                        .multilineTextAlignment(.center)
                }
                .padding(20)
            }
            .navigationTitle("Share Memory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if let rendered {
                        let image = Image(uiImage: rendered)
                        ShareLink(item: image, preview: SharePreview(memory.title, image: image)) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }
            .task { await loadPhotoAndRender() }
            .onChange(of: includePhoto) { render() }
            .onChange(of: includeAuthor) { render() }
            .onChange(of: includeReflection) { render() }
        }
    }

    private func loadPhotoAndRender() async {
        if avatar == nil, let uid = session.uid {
            avatar = try? await deps.photos.avatar(uid: uid, photoId: session.profile?.avatarPhotoId)
        }
        if hasPhoto, !photosLoaded, let uid = session.uid {
            isLoadingPhoto = true
            photos = await loadPhotos(uid: uid)
            photosLoaded = true
            isLoadingPhoto = false
        }
        render()
    }

    /// Every photo, in the memory's order. Full size for a sharp card; falls back to the thumbnail,
    /// and skips a photo that can't be loaded.
    private func loadPhotos(uid: String) async -> [UIImage] {
        var images: [UIImage] = []
        for id in memory.photoIds.prefix(StorageLimits.maxPhotosPerMemory) {
            if let full = try? await deps.photos.image(uid: uid, photoId: id, thumbnail: false) {
                images.append(full)
            } else if let thumb = try? await deps.photos.image(uid: uid, photoId: id, thumbnail: true) {
                images.append(thumb)
            }
        }
        return images
    }

    private func render() {
        let name = session.profile?.displayName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let author = MemoryShareCard.Author(name: (name?.isEmpty == false ? name : nil) ?? "Memora user", avatar: avatar, sharedAt: Date())
        let card = MemoryShareCard(memory: memory, photos: includePhoto ? photos : [], author: includeAuthor ? author : nil,
                                   reflection: includeReflection ? memory.reflection : nil)
        let renderer = ImageRenderer(content: card)
        renderer.proposedSize = ProposedViewSize(width: MemoryShareCard.width, height: nil)
        renderer.scale = max(displayScale, 3) // ≈ 1080 px wide
        rendered = renderer.uiImage
    }
}
