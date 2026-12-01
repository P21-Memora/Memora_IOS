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
                let hasCover = !memory.photoIds.isEmpty
                ScrollView {
                    VStack(spacing: 12) {
                        // Afterglow: the cover runs under the bar and fades into the page; the card overlaps it.
                        MemoryCoverPhoto(photoIds: memory.photoIds, height: 360, fadesInto: Theme.mist)
                        keptCard(memory)
                            .padding(.top, hasCover ? -110 : 8)
                        Button {
                            openChat = ChatTarget(id: memory.sourceConversationId)
                        } label: {
                            Label("Open conversation", systemImage: "bubble.left")
                                .font(.callout.weight(.heavy))
                                .foregroundStyle(Theme.plumInk)
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .glassSurface(radius: 25)
                        }
                        .buttonStyle(.plain)
                        if let error = model.errorMessage {
                            Label(error, systemImage: "exclamationmark.circle")
                                .font(.footnote.weight(.semibold)).foregroundStyle(.red)
                        }
                    }
                    .padding(.horizontal, hasCover ? 0 : 16)
                    .padding(.bottom, 24)
                }
                .ignoresSafeArea(edges: hasCover ? .top : [])
                .background {
                    if hasCover { Theme.mist.ignoresSafeArea() } else { SkyBackground() }
                }
                .toolbarBackground(.hidden, for: .navigationBar)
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
                            .foregroundStyle(model.isFavorite ? Theme.glow : Theme.ink)
                    }
                    .accessibilityLabel(model.isFavorite ? "Remove from favorites" : "Add to favorites")
                    Menu {
                        Button { editing = true } label: { Label("Edit", systemImage: "pencil") }
                        Button { sharing = true } label: { Label("Share as Image", systemImage: "square.and.arrow.up") }
                        Button(role: .destructive) { confirmDelete = true } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    } label: {
                        Image(systemName: "ellipsis").foregroundStyle(Theme.ink)
                    }
                    .accessibilityLabel("More actions")
                }
            }
        }
        .overlay {
            if model.isDeleting {
                ProgressView("Deleting…")
                    .padding(24)
                    .glassSurface()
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

    /// The kept memory on a near-white card: full date and the glowing "Kept" badge, then the content.
    private func keptCard(_ memory: Memory) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .center) {
                Text(memory.experienceDate.dateForDisplay().formatted(date: .complete, time: .omitted))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                if let saved = memory.savedAt {
                    KeptBadge(text: keptText(saved))
                }
            }
            MemoryContentView(memory: memory, showsDate: false)
        }
        .padding(20)
        .background(Theme.card.opacity(0.9), in: RoundedRectangle(cornerRadius: Theme.heroRadius))
        .overlay(RoundedRectangle(cornerRadius: Theme.heroRadius).strokeBorder(Theme.card, lineWidth: 1))
        .shadow(color: Theme.accent.opacity(0.14), radius: 20, y: 14)
        .padding(.horizontal, 16)
    }

    /// "Kept 9:42 PM" today, otherwise "Kept Nov 21".
    private func keptText(_ date: Date) -> String {
        Calendar.current.isDateInToday(date)
            ? "Kept " + date.formatted(date: .omitted, time: .shortened)
            : "Kept " + date.formatted(.dateTime.month(.abbreviated).day())
    }
}
