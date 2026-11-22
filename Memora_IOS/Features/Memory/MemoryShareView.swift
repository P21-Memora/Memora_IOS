//
//  MemoryShareView.swift
//  Memory Detail → "…" → Share as Image. Renders the memory as one picture card on device and
//  hands it to the iOS share sheet (Messages, Instagram, Save Image…). Nothing goes to the backend
//  and no link is created. Change the card's look in MemoryShareCard only.
//

import SwiftUI

/// The picture that gets shared. Always rendered in light mode so it looks the same everywhere.
struct MemoryShareCard: View {
    let memory: Memory
    /// The memory's first photo, already loaded (ImageRenderer can't wait for async views).
    let photo: UIImage?

    static let width: CGFloat = 360
    static let bodyLines = 9

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let photo {
                Image(uiImage: photo)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: Self.width - 32, height: (Self.width - 32) * 0.75)
                    .clipShape(RoundedRectangle(cornerRadius: 18))
                    .padding(.bottom, 18)
            }
            Text(memory.experienceDate.dateForDisplay().formatted(date: .long, time: .omitted))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.secondary)
            Text(memory.title)
                .font(.title2.weight(.semibold))
                .fontDesign(.serif)
                .foregroundStyle(.primary)
                .padding(.top, 4)
            Text(memory.body)
                .font(.body)
                .lineSpacing(3)
                .foregroundStyle(Color.primary.opacity(0.85))
                .lineLimit(Self.bodyLines)
                .padding(.top, 10)
            if !labels.isEmpty {
                Text(labels)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Color.accentColor)
                    .lineLimit(2)
                    .padding(.top, 14)
            }
            HStack(spacing: 6) {
                Image(systemName: "book.closed.fill")
                Text("Memora")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .trailing)
            .padding(.top, 18)
        }
        .padding(16)
        .frame(width: Self.width, alignment: .leading)
        .background(
            LinearGradient(colors: [Color.accentColor.opacity(0.10), Color.white],
                           startPoint: .top, endPoint: .bottom)
        )
        .background(Color.white)
        .environment(\.colorScheme, .light)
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

    @State private var photo: UIImage?
    @State private var includePhoto = true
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

                    if hasPhoto {
                        Toggle(isOn: $includePhoto) {
                            Label("Include photo", systemImage: "photo")
                        }
                        .disabled(isLoadingPhoto)
                        .padding(.horizontal, 4)
                    }
                    Text("Only this picture is shared. Memora doesn't create a link or keep a copy.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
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
        }
    }

    private func loadPhotoAndRender() async {
        if hasPhoto, photo == nil, let uid = session.uid, let id = memory.photoIds.first {
            isLoadingPhoto = true
            // Full size for a sharp card; fall back to the thumbnail, then to no photo.
            photo = try? await deps.photos.image(uid: uid, photoId: id, thumbnail: false)
            if photo == nil { photo = try? await deps.photos.image(uid: uid, photoId: id, thumbnail: true) }
            isLoadingPhoto = false
        }
        render()
    }

    private func render() {
        let card = MemoryShareCard(memory: memory, photo: includePhoto ? photo : nil)
        let renderer = ImageRenderer(content: card)
        renderer.proposedSize = ProposedViewSize(width: MemoryShareCard.width, height: nil)
        renderer.scale = max(displayScale, 3) // ≈ 1080 px wide
        rendered = renderer.uiImage
    }
}
