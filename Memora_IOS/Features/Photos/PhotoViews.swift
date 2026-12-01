//
//  PhotoViews.swift
//  Photo display, picking and upload state (items 34–35).
//

import SwiftUI
import PhotosUI
import Observation

// MARK: - Display

/// One stored photo, loaded through the Storage SDK as the signed-in user.
struct StoragePhotoView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    let photoId: String
    var thumbnail = true
    var contentMode: ContentMode = .fill

    @State private var image: UIImage?
    @State private var failed = false

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image).resizable().aspectRatio(contentMode: contentMode)
            } else if failed {
                Image(systemName: "photo.badge.exclamationmark").foregroundStyle(.secondary)
            } else {
                ProgressView()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(.tertiarySystemFill))
        .task(id: "\(photoId)-\(thumbnail)") {
            guard let uid = session.uid else { return }
            do {
                image = try await deps.photos.image(uid: uid, photoId: photoId, thumbnail: thumbnail)
            } catch {
                failed = true
            }
        }
        .accessibilityLabel("Photo")
    }
}

/// Square thumbnails; tap opens the full-screen viewer.
struct PhotoGrid: View {
    let photoIds: [String]
    var size: CGFloat = 96
    @State private var viewerIndex: SheetTarget?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(photoIds, id: \.self) { id in
                    StoragePhotoView(photoId: id)
                        .frame(width: size, height: size)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                        .contentShape(Rectangle())
                        .onTapGesture { viewerIndex = SheetTarget(id: id) }
                        .accessibilityAddTraits(.isButton)
                        .accessibilityHint("Opens the photo")
                }
            }
        }
        .fullScreenCover(item: $viewerIndex) { target in
            PhotoViewer(photoIds: photoIds, startAt: target.id)
        }
    }
}

struct PhotoViewer: View {
    @Environment(\.dismiss) private var dismiss
    let photoIds: [String]
    @State var selection: String

    init(photoIds: [String], startAt: String) {
        self.photoIds = photoIds
        _selection = State(initialValue: startAt)
    }

    var body: some View {
        NavigationStack {
            TabView(selection: $selection) {
                ForEach(photoIds, id: \.self) { id in
                    StoragePhotoView(photoId: id, thumbnail: false, contentMode: .fit)
                        .background(Color.black)
                        .tag(id)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: photoIds.count > 1 ? .automatic : .never))
            .background(Color.black)
            .ignoresSafeArea(edges: .bottom)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .toolbarBackground(.black, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
    }
}

// MARK: - Upload queue

struct PendingPhoto: Identifiable {
    let id = UUID()
    let preview: UIImage
    var photoId: String?
    var failed = false
}

/// Photos picked for a message or memory: uploads start immediately; IDs are sent when ready.
@Observable
final class PhotoAttachments {
    private(set) var items: [PendingPhoto] = []
    let limit: Int

    init(limit: Int) { self.limit = limit }

    var isUploading: Bool { items.contains { $0.photoId == nil && !$0.failed } }
    var hasFailures: Bool { items.contains { $0.failed } }
    var photoIds: [String] { items.compactMap(\.photoId) }
    var remaining: Int { max(0, limit - items.count) }
    var isEmpty: Bool { items.isEmpty }

    func add(_ image: UIImage, repo: any PhotoRepository, uid: String, conversationId: String) async {
        guard items.count < limit else { return }
        let item = PendingPhoto(preview: image)
        items.append(item)
        await upload(item.id, repo: repo, uid: uid, conversationId: conversationId)
    }

    func retry(_ id: UUID, repo: any PhotoRepository, uid: String, conversationId: String) async {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return }
        items[i].failed = false
        await upload(id, repo: repo, uid: uid, conversationId: conversationId)
    }

    func remove(_ id: UUID) { items.removeAll { $0.id == id } }
    func clear() { items.removeAll() }

    private func upload(_ id: UUID, repo: any PhotoRepository, uid: String, conversationId: String) async {
        guard let image = items.first(where: { $0.id == id })?.preview else { return }
        do {
            let photoId = try await repo.upload(image, uid: uid, conversationId: conversationId)
            if let i = items.firstIndex(where: { $0.id == id }) { items[i].photoId = photoId }
        } catch {
            if let i = items.firstIndex(where: { $0.id == id }) { items[i].failed = true }
        }
    }
}

/// Horizontal strip of picked photos with progress, retry and remove.
struct PendingPhotoStrip: View {
    let attachments: PhotoAttachments
    let onRetry: (UUID) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(attachments.items) { item in
                    ZStack(alignment: .topTrailing) {
                        Image(uiImage: item.preview)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 64, height: 64)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay {
                                if item.failed {
                                    Button { onRetry(item.id) } label: {
                                        Image(systemName: "arrow.clockwise.circle.fill").font(.title2)
                                            .foregroundStyle(.white, .red)
                                    }
                                    .accessibilityLabel("Retry upload")
                                } else if item.photoId == nil {
                                    ProgressView().tint(.white)
                                        .frame(width: 64, height: 64)
                                        .background(.black.opacity(0.35), in: RoundedRectangle(cornerRadius: 10))
                                }
                            }
                        Button { attachments.remove(item.id) } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.white, .black.opacity(0.6))
                        }
                        .offset(x: 6, y: -6)
                        .accessibilityLabel("Remove photo")
                    }
                    .padding(.top, 6)
                }
            }
            .padding(.horizontal, 4)
        }
    }
}

// MARK: - Picking

/// Library (PhotosPicker) + camera buttons that hand back UIImages.
struct PhotoPickButtons: View {
    let remaining: Int
    /// `.composer`: a round plum-tint "+" (Afterglow chat composer). Default: the photo icon.
    var style: Style = .icon
    let onImage: (UIImage) -> Void

    enum Style { case icon, composer }
    @State private var selection: [PhotosPickerItem] = []
    @State private var showCamera = false
    @State private var showLibrary = false

    var body: some View {
        Menu {
            // A PhotosPicker placed inside a Menu is torn down when the menu closes, so it never
            // appears. Use a plain button and present the picker from outside the menu instead.
            Button { showLibrary = true } label: { Label("Photo Library", systemImage: "photo.on.rectangle") }
            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button { showCamera = true } label: { Label("Take Photo", systemImage: "camera") }
            }
        } label: {
            switch style {
            case .icon:
                Image(systemName: "photo.badge.plus").font(.title3)
            case .composer:
                Image(systemName: "plus")
                    .font(.body.weight(.bold))
                    .foregroundStyle(Theme.plumInk)
                    .frame(width: 44, height: 44)
                    .background(Theme.plumTint, in: Circle())
            }
        }
        .disabled(remaining == 0)
        .accessibilityLabel("Add photo")
        .photosPicker(isPresented: $showLibrary, selection: $selection,
                      maxSelectionCount: max(1, remaining), matching: .images)
        .onChange(of: selection) { _, items in
            guard !items.isEmpty else { return }
            selection = []
            for item in items.prefix(remaining) {
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        onImage(image)
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in onImage(image) }.ignoresSafeArea()
        }
    }
}

struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}
