//
//  MemoryEditView.swift
//  Edit a draft or a saved memory (item 24). Sends only changed fields; AI suggestions are kept separately on the server.
//

import SwiftUI
import UIKit
import Observation

@Observable
final class MemoryEditModel {
    let memoryId: String
    let original: Memory
    var title: String
    var bodyText: String
    var date: Date
    var emotions: [Emotion]
    var tags: [String]
    /// Memora's reflection as edited here; empty = remove it.
    var reflection: String
    /// Text in the "Add a tag" field.
    var newTag = ""
    /// The user's tags across kept memories, most used first (for tap-to-reuse).
    private(set) var knownTags: [TagCount] = []
    /// Photos kept on the memory (existing ones, minus removed, plus finished uploads).
    private(set) var photoIds: [String]
    let uploads = PhotoAttachments(limit: StorageLimits.maxPhotosPerMemory)
    private(set) var isSaving = false
    var errorMessage: String?
    private var requestId = newRequestId()

    init(memoryId: String, memory: Memory) {
        self.memoryId = memoryId
        original = memory
        title = memory.title
        bodyText = memory.body
        date = memory.experienceDate.dateForDisplay()
        emotions = memory.emotions
        tags = memory.tags
        reflection = memory.reflection ?? ""
        photoIds = memory.photoIds
    }

    private var trimmedReflection: String { reflection.trimmingCharacters(in: .whitespacesAndNewlines) }
    /// The memory has (or had) a reflection, so the Edit screen shows its section.
    var hasReflection: Bool { original.reflection != nil }

    private var allPhotoIds: [String] { photoIds + uploads.photoIds }
    var photoSlotsLeft: Int { max(0, StorageLimits.maxPhotosPerMemory - photoIds.count - uploads.items.count) }

    func removePhoto(_ id: String) { photoIds.removeAll { $0 == id } }

    func addPhoto(_ image: UIImage, repo: any PhotoRepository, uid: String) async {
        guard photoSlotsLeft > 0 else { return }
        await uploads.add(image, repo: repo, uid: uid, conversationId: original.sourceConversationId)
    }

    private var trimmedTitle: String { title.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedBody: String { bodyText.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var calendarDate: CalendarDate { CalendarDate(containing: date, in: .current) }

    var patch: MemoryPatch {
        var p = MemoryPatch()
        if trimmedTitle != original.title { p.title = trimmedTitle }
        if trimmedBody != original.body { p.body = trimmedBody }
        if calendarDate != original.experienceDate { p.experienceDate = calendarDate }
        if emotions.canonical != original.emotions { p.emotions = emotions.canonical }
        if effectiveTags != original.tags { p.tags = effectiveTags }
        let newReflection: String? = trimmedReflection.isEmpty ? nil : trimmedReflection
        if newReflection != original.reflection { p.reflection = .some(newReflection) }
        if allPhotoIds != original.photoIds { p.photoIds = allPhotoIds }
        return p
    }

    var hasChanges: Bool { patch != MemoryPatch() }

    var validationMessage: String? {
        if trimmedTitle.isEmpty { return "Add a title." }
        if trimmedTitle.count > TextLimits.memoryTitleMaxChars { return "Title is too long." }
        if trimmedBody.isEmpty { return "The memory can't be empty." }
        if trimmedBody.count > TextLimits.memoryBodyMaxChars { return "The memory is too long." }
        if trimmedReflection.count > TextLimits.memoryReflectionMaxChars { return "Memora's reflection is too long." }
        return nil
    }

    var canSave: Bool {
        hasChanges && validationMessage == nil && !isSaving && !uploads.isUploading && !uploads.hasFailures
    }

    func toggle(_ e: Emotion) {
        if let i = emotions.firstIndex(of: e) { emotions.remove(at: i) } else { emotions.append(e) }
    }

    // MARK: Tags

    var canAddTag: Bool { tags.count < MemoryTag.maxPerMemory }

    /// Tags to save: includes a tag still typed in the field (so Save doesn't drop it).
    var effectiveTags: [String] {
        guard canAddTag, let t = MemoryTag.normalize(newTag), !tags.contains(t) else { return tags }
        return tags + [t]
    }

    /// What's typed in "Add a tag", in stored form ("" when empty or nothing usable).
    var tagFilter: String { MemoryTag.normalize(newTag) ?? "" }

    /// All of the user's tags not already on this memory, most used first. While typing, only
    /// tags containing the text, with the ones that start with it first.
    var suggestedTags: [TagCount] {
        let available = knownTags.filter { !tags.contains($0.tag) }
        let q = tagFilter
        guard !q.isEmpty else { return available }
        let matches = available.filter { $0.tag.contains(q) }
        return matches.filter { $0.tag.hasPrefix(q) } + matches.filter { !$0.tag.hasPrefix(q) }
    }

    func addTag(_ raw: String) {
        guard canAddTag, let tag = MemoryTag.normalize(raw) else { return }
        if !tags.contains(tag) { tags.append(tag) }
        newTag = ""
    }

    func removeTag(_ tag: String) { tags.removeAll { $0 == tag } }

    func loadKnownTags(uid: String, repo: any MemoryRepository) async {
        do { knownTags = try await repo.tagUsage(uid: uid) } catch {
            #if DEBUG
            print("Tag suggestions load error:", error)
            #endif
        }
    }

    /// Returns true when saved.
    func save(_ repo: any MemoryRepository) async -> Bool {
        guard canSave else { return false }
        isSaving = true
        errorMessage = nil
        defer { isSaving = false }
        do {
            _ = try await repo.update(UpdateMemoryRequest(
                requestId: requestId, memoryId: memoryId, expectedRevision: original.revision, patch: patch))
            return true
        } catch let error as MemoraError where error.code == .revisionConflict {
            errorMessage = "This memory changed somewhere else. Close and reopen to edit the latest version."
        } catch let error as MemoraError where error.code == .requestIdReused {
            requestId = newRequestId() // the user changed the edit after a failed attempt
            return await save(repo)
        } catch {
            errorMessage = errorText(error)
        }
        return false
    }
}

struct MemoryEditView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var model: MemoryEditModel

    init(memoryId: String, memory: Memory) {
        _model = State(initialValue: MemoryEditModel(memoryId: memoryId, memory: memory))
    }

    private var latestDate: Date {
        CalendarDate.today().adding(days: 1).dateForDisplay()
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Title") {
                    TextField("Title", text: $model.title, axis: .vertical)
                        .font(.headline)
                }
                Section("Memory") {
                    TextEditor(text: $model.bodyText)
                        .frame(minHeight: 180)
                        .accessibilityLabel("Memory text")
                }
                Section {
                    if !model.photoIds.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(model.photoIds, id: \.self) { id in
                                    ZStack(alignment: .topTrailing) {
                                        StoragePhotoView(photoId: id)
                                            .frame(width: 72, height: 72)
                                            .clipShape(RoundedRectangle(cornerRadius: 10))
                                        Button { model.removePhoto(id) } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundStyle(.white, .black.opacity(0.6))
                                        }
                                        .buttonStyle(.plain)
                                        .offset(x: 6, y: -6)
                                        .accessibilityLabel("Remove photo")
                                    }
                                    .padding(.top, 6)
                                }
                            }
                        }
                    }
                    if !model.uploads.isEmpty {
                        PendingPhotoStrip(attachments: model.uploads) { id in
                            Task {
                                if let uid = session.uid {
                                    await model.uploads.retry(id, repo: deps.photos, uid: uid,
                                                              conversationId: model.original.sourceConversationId)
                                }
                            }
                        }
                    }
                    HStack {
                        PhotoPickButtons(remaining: model.photoSlotsLeft) { image in
                            Task { if let uid = session.uid { await model.addPhoto(image, repo: deps.photos, uid: uid) } }
                        }
                        Text(model.photoSlotsLeft > 0 ? "Add photos" : "Photo limit reached")
                            .foregroundStyle(Theme.inkSoft)
                    }
                } header: {
                    Text("Photos")
                }
                Section {
                    DatePicker("Date", selection: $model.date, in: ...latestDate, displayedComponents: .date)
                }
                Section {
                    FlowChips(options: Emotion.allCases, label: { $0.displayName },
                              isSelected: { model.emotions.contains($0) }, toggle: { model.toggle($0) })
                        .padding(.vertical, 4)
                } header: {
                    Text("Emotions")
                } footer: {
                    Text("Pick the feelings that fit — fewer is fine.")
                }
                TagEditorSection(model: model)
                if model.hasReflection {
                    Section {
                        TextField("Memora's reflection", text: $model.reflection, axis: .vertical)
                            .lineLimit(2...6)
                            .italic()
                        if !model.reflection.isEmpty {
                            Button("Remove reflection", role: .destructive) { model.reflection = "" }
                        }
                    } header: {
                        Text("Memora's reflection")
                    } footer: {
                        Text("Written by Memora, not part of your memory's text. Edit it or remove it. It's never used for Insights.")
                    }
                }
                if let message = model.errorMessage ?? (model.hasChanges ? model.validationMessage : nil) {
                    Section {
                        Label(message, systemImage: "exclamationmark.circle").foregroundStyle(.red)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.mist)
            .navigationTitle("Edit Memory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    if model.isSaving {
                        ProgressView()
                    } else {
                        Button("Save") {
                            Task { if await model.save(deps.memories) { session.archiveChanged(); dismiss() } }
                        }
                        .disabled(!model.canSave)
                    }
                }
            }
            .interactiveDismissDisabled(model.hasChanges)
            .task { if let uid = session.uid { await model.loadKnownTags(uid: uid, repo: deps.memories) } }
        }
    }
}
