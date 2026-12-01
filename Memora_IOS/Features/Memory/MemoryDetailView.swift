//
//  MemoryDetailView.swift
//  Memory Detail (item 31): read, favorite, edit, share as image, delete, and reopen the source conversation.
//

import SwiftUI
import Observation

@Observable
final class MemoryDetailModel {
    let memoryId: String
    private(set) var memory: Memory?
    private(set) var isLoading = true
    private(set) var isDeleting = false
    private(set) var deleted = false
    var errorMessage: String?
    /// Optimistic favorite value while the call is in flight.
    private(set) var pendingFavorite: Bool?
    private var deleteRequestId = newRequestId()

    init(memoryId: String) { self.memoryId = memoryId }

    var isFavorite: Bool { pendingFavorite ?? memory?.isFavorite ?? false }

    func listen(uid: String, repo: any MemoryRepository) async {
        do {
            for try await m in repo.memoryStream(uid: uid, memoryId: memoryId) {
                memory = m
                isLoading = false
            }
        } catch {
            isLoading = false
            errorMessage = "Couldn't load this memory."
        }
    }

    func toggleFavorite(_ repo: any MemoryRepository) async -> Bool {
        guard memory != nil, pendingFavorite == nil else { return false }
        let target = !isFavorite
        pendingFavorite = target
        defer { pendingFavorite = nil }
        do {
            try await repo.setFavorite(memoryId: memoryId, isFavorite: target)
            return true
        } catch {
            errorMessage = errorText(error, fallback: "Couldn't update favorite.")
            return false
        }
    }

    func delete(_ repo: any MemoryRepository) async -> Bool {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await repo.delete(memoryId: memoryId, requestId: deleteRequestId)
            deleted = true
            return true
        } catch {
            errorMessage = errorText(error, fallback: "Couldn't delete this memory.")
            return false
        }
    }
}

struct MemoryDetailView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var model: MemoryDetailModel
    @State private var editing = false
    @State private var confirmDelete = false
    @State private var openChat: ChatTarget?
    @State private var sharing = false

    init(memoryId: String) {
        _model = State(initialValue: MemoryDetailModel(memoryId: memoryId))
    }

    var body: some View {
        Group {
            if model.isLoading {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let memory = model.memory, memory.status == .saved {
                ScrollView {
                    MemoryCoverPhoto(photoIds: memory.photoIds)
                    VStack(alignment: .leading, spacing: 24) {
                        if let error = model.errorMessage {
                            Label(error, systemImage: "exclamationmark.circle")
                                .font(.footnote).foregroundStyle(.red)
                        }
                        MemoryContentView(memory: memory)
                        Button {
                            openChat = ChatTarget(id: memory.sourceConversationId)
                        } label: {
                            Label("Open Conversation", systemImage: "bubble.left.and.bubble.right")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                        if let saved = memory.savedAt {
                            Text("Kept \(saved.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(20)
                }
            } else {
                ContentUnavailableView("Memory not found", systemImage: "book.closed",
                                       description: Text("It may have been deleted."))
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if model.memory?.status == .saved {
                ToolbarItemGroup(placement: .primaryAction) {
                    Button {
                        Task { if await model.toggleFavorite(deps.memories) { session.archiveChanged() } }
                    } label: {
                        Image(systemName: model.isFavorite ? "heart.fill" : "heart")
                            .foregroundStyle(model.isFavorite ? Color.pink : Color.primary)
                    }
                    .accessibilityLabel(model.isFavorite ? "Remove from favorites" : "Add to favorites")
                    Menu {
                        Button { editing = true } label: { Label("Edit", systemImage: "pencil") }
                        Button { sharing = true } label: { Label("Share as Image", systemImage: "square.and.arrow.up") }
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("More actions")
                }
            }
        }
        .overlay {
            if model.isDeleting {
                ProgressView("Deleting…")
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
            }
        }
        .task {
            if let uid = session.uid { await model.listen(uid: uid, repo: deps.memories) }
        }
        .sheet(isPresented: $editing) {
            if let memory = model.memory {
                MemoryEditView(memoryId: model.memoryId, memory: memory)
            }
        }
        .sheet(isPresented: $sharing) {
            if let memory = model.memory {
                MemoryShareView(memory: memory)
            }
        }
        .confirmationDialog("Delete this memory?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Memory", role: .destructive) {
                Task {
                    if await model.delete(deps.memories) {
                        session.archiveChanged()
                        dismiss()
                    }
                }
            }
        } message: {
            Text("This can't be undone. Your conversation stays, and Insights will update.")
        }
        .fullScreenCover(item: $openChat) { target in
            if let uid = session.uid {
                ConversationView(uid: uid, conversationId: target.id, repo: deps.conversations)
                    .environment(deps)
                    .environment(session)
            }
        }
    }
}
