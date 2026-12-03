//
//  MemoryPreviewView.swift
//  Memory Preview (items 23, 25, 26): review the AI draft, then Keep, Edit, Regenerate or Continue Reflecting.
//  A draft never becomes a saved memory without the user tapping Keep.
//

import SwiftUI
import Observation

@Observable
final class MemoryPreviewModel {
    private let uid: String
    private(set) var draftId: String
    private(set) var memory: Memory?
    private(set) var conversation: Conversation?
    private(set) var isLoading = true
    private(set) var isWorking = false
    private(set) var workingLabel = ""
    var errorMessage: String?
    var confirmReplace = false
    var confirmOverwriteEdits = false
    private(set) var didKeep = false

    init(uid: String, draftId: String) {
        self.uid = uid
        self.draftId = draftId
    }

    /// Restarted whenever draftId changes (Regenerate creates a new draft).
    func listen(_ deps: AppDependencies) async {
        isLoading = memory == nil
        let id = draftId
        do {
            for try await m in deps.memories.memoryStream(uid: uid, memoryId: id) {
                guard id == draftId else { return }
                memory = m
                isLoading = false
            }
        } catch {
            isLoading = false
            errorMessage = "Couldn't load the draft."
        }
    }

    func listenConversation(_ deps: AppDependencies, _ cid: String) async {
        do {
            for try await c in deps.conversations.conversationStream(uid: uid, conversationId: cid) {
                conversation = c
            }
        } catch {}
    }

    /// The chat continued after this draft was written.
    var isStale: Bool {
        guard let m = memory, let c = conversation else { return false }
        return c.messageRevision > m.sourceMessageRevision
    }

    var replacesSavedMemory: Bool { memory?.replacesMemoryId != nil }

    func keep(_ repo: any MemoryRepository, confirmed: Bool = false) async {
        guard let m = memory, m.status == .draft, !isWorking else { return }
        if replacesSavedMemory && !confirmed {
            confirmReplace = true
            return
        }
        await work("Saving…") {
            _ = try await repo.save(SaveMemoryRequest(
                requestId: newRequestId(), draftId: self.draftId, expectedRevision: m.revision,
                confirmReplace: confirmed))
            self.didKeep = true
        }
    }

    func regenerate(_ repo: any MemoryRepository, overwriteEdits: Bool = false) async {
        guard let m = memory, m.status == .draft, !isWorking else { return }
        await work("Rewriting your memory…") {
            do {
                let res = try await repo.generateDraft(GenerateMemoryDraftRequest(
                    requestId: newRequestId(), conversationId: m.sourceConversationId,
                    experienceDate: m.experienceDate, replaceDraftId: self.draftId,
                    expectedDraftRevision: m.revision, overwriteEdits: overwriteEdits ? true : nil))
                self.memory = nil
                self.draftId = res.draftId
            } catch let e as MemoraError where e.code == .draftHasEdits {
                self.confirmOverwriteEdits = true
            }
        }
    }

    private func work(_ label: String, _ body: @escaping () async throws -> Void) async {
        isWorking = true
        workingLabel = label
        errorMessage = nil
        defer { isWorking = false }
        do {
            try await body()
        } catch {
            errorMessage = errorText(error)
        }
    }
}

struct MemoryPreviewView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var model: MemoryPreviewModel
    @State private var editing = false
    let onKept: () -> Void
    /// Continue reflecting, with the draft's follow-up question (nil when there is none) to show as a hint.
    let onContinueReflecting: (String?) -> Void

    init(uid: String, draftId: String, onKept: @escaping () -> Void,
         onContinueReflecting: @escaping (String?) -> Void = { _ in }) {
        _model = State(initialValue: MemoryPreviewModel(uid: uid, draftId: draftId))
        self.onKept = onKept
        self.onContinueReflecting = onContinueReflecting
    }

    /// The draft's follow-up question, while it's still a draft.
    private var followUpQuestion: String? {
        guard let m = model.memory, m.status == .draft,
              let q = m.aiSuggestion?.followUpQuestion, !q.isEmpty else { return nil }
        return q
    }

    var body: some View {
        NavigationStack {
            Group {
                if model.isLoading {
                    ProgressView("Loading draft…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let memory = model.memory, memory.status == .draft || model.didKeep {
                    content(memory)
                } else {
                    ContentUnavailableView("Draft not available", systemImage: "doc.questionmark",
                                           description: Text(model.errorMessage ?? "This draft was replaced or already kept."))
                }
            }
            .navigationTitle("Memory Preview")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if let memory = model.memory, memory.status == .draft {
                    ToolbarItem(placement: .primaryAction) {
                        Menu {
                            Button { editing = true } label: { Label("Edit", systemImage: "pencil") }
                            Button { Task { await model.regenerate(deps.memories) } } label: {
                                Label("Regenerate", systemImage: "arrow.clockwise")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                        .accessibilityLabel("More actions")
                        .disabled(model.isWorking)
                    }
                }
            }
            .overlay {
                if model.isWorking {
                    VStack(spacing: 12) {
                        MemoraOrb(size: 40, isThinking: true)
                        Text(model.workingLabel).font(.subheadline.weight(.bold))
                    }
                    .padding(24)
                    .glassSurface()
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .task(id: model.draftId) { await model.listen(deps) }
        .task(id: model.memory?.sourceConversationId) {
            if let cid = model.memory?.sourceConversationId { await model.listenConversation(deps, cid) }
        }
        .sheet(isPresented: $editing) {
            if let memory = model.memory {
                MemoryEditView(memoryId: model.draftId, memory: memory)
            }
        }
        .confirmationDialog("Replace your saved memory?", isPresented: $model.confirmReplace, titleVisibility: .visible) {
            Button("Replace Saved Memory") { Task { await model.keep(deps.memories, confirmed: true) } }
        } message: {
            Text("This conversation already has a saved memory. Keeping this draft will update it.")
        }
        .confirmationDialog("Discard your edits?", isPresented: $model.confirmOverwriteEdits, titleVisibility: .visible) {
            Button("Regenerate Anyway", role: .destructive) {
                Task { await model.regenerate(deps.memories, overwriteEdits: true) }
            }
        } message: {
            Text("You've edited this draft. Regenerating will replace your changes.")
        }
        .onChange(of: model.didKeep) { _, kept in
            if kept {
                session.archiveChanged()
                onKept()
                dismiss()
            }
        }
    }

    private func content(_ memory: Memory) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Drafted by Memora from your conversation. Edit anything that isn't quite right.")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.inkSoft)
                    if model.isStale {
                        Banner(
                            icon: "arrow.triangle.2.circlepath",
                            text: "Your conversation continued after this draft was written."
                        ) {
                            Button("Regenerate") { Task { await model.regenerate(deps.memories) } }
                                .font(.footnote.bold())
                        }
                    }
                    if model.replacesSavedMemory {
                        Banner(icon: "info.circle", text: "Keeping this will update the memory you already saved from this conversation.") {
                            EmptyView()
                        }
                    }
                    draftCard(memory)
                }
                .padding(20)
            }
            footer
        }
        .background(SkyBackground())
    }

    /// The draft itself: see-through with a dashed edge until it's kept (Afterglow `draftCard`).
    private func draftCard(_ memory: Memory) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                HStack(spacing: 6) {
                    Circle().strokeBorder(Theme.accent, lineWidth: 1.5).frame(width: 9, height: 9)
                    Text(model.didKeep ? "Kept" : "Still forming · not kept yet")
                }
                .font(.caption.weight(.heavy))
                .foregroundStyle(Theme.plumInk)
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .background(Theme.card.opacity(0.7), in: Capsule())
                Spacer()
                Text(memory.experienceDate.dateForDisplay().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
            }
            MemoryCoverPhoto(photoIds: memory.photoIds, height: 180, cornerRadius: 22)
            MemoryContentView(memory: memory, showsDate: false)
        }
        .padding(18)
        .draftCard()
    }

    private var footer: some View {
        VStack(spacing: 6) {
            if let question = followUpQuestion {
                // Memora's question about what the story is still missing; answering it is optional.
                HStack(alignment: .top, spacing: 8) {
                    MemoraOrb(size: 20)
                    (Text("Memora wonders: ").fontWeight(.heavy).foregroundStyle(Theme.plumInk) + Text(question).foregroundStyle(Theme.ink))
                        .font(.subheadline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(12)
                .background(Theme.plumTint.opacity(0.7), in: RoundedRectangle(cornerRadius: 16))
                .padding(.bottom, 4)
                .accessibilityElement(children: .combine)
            }
            if let error = model.errorMessage {
                Label(error, systemImage: "exclamationmark.circle")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            Button {
                Task { await model.keep(deps.memories) }
            } label: {
                HStack(spacing: 10) {
                    Circle()
                        .fill(Theme.glow)
                        .frame(width: 12, height: 12)
                        .shadow(color: Theme.glow, radius: 5)
                        .accessibilityHidden(true)
                    Text("Keep memory")
                }
            }
            .buttonStyle(.memoraPrimary)
            .disabled(model.isWorking)
            HStack {
                Button("Edit") { editing = true }
                    .frame(maxWidth: .infinity, minHeight: 44)
                Button("Continue reflecting") {
                    onContinueReflecting(followUpQuestion)
                    dismiss()
                }
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .font(.body.weight(.bold))
            .foregroundStyle(Theme.plumInk)
            .disabled(model.isWorking)
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
    }
}

struct Banner<Action: View>: View {
    let icon: String
    let text: String
    @ViewBuilder let action: () -> Action

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).foregroundStyle(Theme.plumInk)
            VStack(alignment: .leading, spacing: 6) {
                Text(text).font(.footnote.weight(.semibold)).foregroundStyle(Theme.ink)
                action()
                    .foregroundStyle(Theme.plumInk)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Theme.plumTint, in: RoundedRectangle(cornerRadius: 16))
    }
}
