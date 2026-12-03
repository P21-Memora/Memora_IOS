//
//  ConversationViewModel.swift
//  Chat state (items 16, 20): server messages from the listener + local pending/failed sends.
//  A send that fails AFTER the server saved the message shows as `failed` from Firestore;
//  one that fails BEFORE (offline, lock) stays local. Both retry with the SAME request.
//

import Foundation
import UIKit
import Observation

/// One row in the chat list.
struct ChatItem: Identifiable, Equatable {
    let id: String
    let role: MessageRole
    let text: String
    var photoIds: [String] = []
    let state: DeliveryState
    /// Present for failed user messages: what Retry resends.
    let retryRequest: SendMessageRequest?
}

@Observable
final class ConversationViewModel {
    let conversationId: String
    let uid: String
    private let repo: any ConversationRepository

    private(set) var conversation: Conversation?
    private(set) var serverMessages: [Identified<Message>] = []
    private(set) var isLoading = true
    private(set) var loadError: String?
    /// Sends started on this device, keyed by the user message ID (= requestId_user).
    private var local: [String: LocalSend] = [:]
    private var inFlight = 0
    var draft = ""
    let attachments = PhotoAttachments(limit: StorageLimits.maxPhotosPerMessage)
    var bannerError: String?
    var notice: String?
    /// The draft's follow-up question, shown above the composer after Continue reflecting.
    /// Device-only: saving it as a message would raise messageRevision and make the draft stale.
    var followUpHint: String?

    // Memory workflow (section C)
    private(set) var isCreatingMemory = false
    var preview: SheetTarget?
    /// Reused when Create Memory is retried, so a lost response never creates two drafts.
    private var pendingDraftRequestId: String?

    private struct LocalSend {
        let request: SendMessageRequest
        var failed: Bool
        let order: Int
    }
    private var localOrder = 0

    /// Set when the chat was started from the Calendar for a past day: the memory is dated that day.
    let experienceDate: CalendarDate?

    init(uid: String, conversationId: String, repo: any ConversationRepository, experienceDate: CalendarDate? = nil) {
        self.experienceDate = experienceDate
        self.uid = uid
        self.conversationId = conversationId
        self.repo = repo
    }

    // MARK: Listening

    func listen() async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask { await self.listenConversation() }
            group.addTask { await self.listenMessages() }
        }
    }

    private func listenConversation() async {
        do {
            for try await c in repo.conversationStream(uid: uid, conversationId: conversationId) {
                conversation = c
            }
        } catch {
            loadError = "Couldn't load this conversation."
        }
    }

    private func listenMessages() async {
        do {
            for try await list in repo.messagesStream(uid: uid, conversationId: conversationId) {
                serverMessages = list
                isLoading = false
                // Server now owns these; drop local copies (its state wins).
                for m in list where local[m.id] != nil { local[m.id] = nil }
            }
        } catch {
            isLoading = false
            loadError = "Couldn't load messages. Check your connection."
        }
    }

    // MARK: Derived state

    var items: [ChatItem] {
        var rows = serverMessages.map { m in
            ChatItem(
                id: m.id, role: m.value.role, text: m.value.text, photoIds: m.value.photoIds, state: m.value.deliveryState,
                retryRequest: m.value.role == .user && m.value.deliveryState == .failed
                    ? SendMessageRequest(requestId: m.value.requestId, conversationId: conversationId,
                                         text: m.value.text, photoIds: m.value.photoIds)
                    : nil
            )
        }
        let pending = local.sorted { $0.value.order < $1.value.order }.map { entry -> ChatItem in
            let l = entry.value
            return ChatItem(id: entry.key, role: .user, text: l.request.text, photoIds: l.request.photoIds,
                            state: l.failed ? .failed : .pending,
                     retryRequest: l.failed ? l.request : nil)
        }
        // A retried server message is "sending" while this device's call is in flight.
        rows = rows.map { row in
            if row.state == .failed, let r = row.retryRequest, retrying.contains(r.requestId) {
                return ChatItem(id: row.id, role: row.role, text: row.text, photoIds: row.photoIds, state: .pending, retryRequest: nil)
            }
            return row
        }
        return rows + pending
    }

    private var retrying: Set<String> = []

    /// Memora is generating a reply (this device is waiting, or another device holds the lock).
    var isReplying: Bool {
        if inFlight > 0 { return true }
        if let lease = conversation?.replyLease, lease.expiresAt > Date() { return true }
        return false
    }

    /// The conversation stays linear: a failed message must be retried before sending more.
    var hasUnresolvedFailure: Bool {
        guard let lastUser = items.last(where: { $0.role == .user }) else { return false }
        return lastUser.state == .failed
    }

    var canSend: Bool {
        let hasText = !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        let hasPhotos = !attachments.photoIds.isEmpty
        return (hasText || hasPhotos)
            && draft.count <= TextLimits.messageMaxChars
            && !attachments.isUploading && !attachments.hasFailures
            && !isReplying && !hasUnresolvedFailure
    }

    var isEmpty: Bool { !isLoading && items.isEmpty }

    // MARK: Photos

    func addPhoto(_ image: UIImage, repo: any PhotoRepository) async {
        await attachments.add(image, repo: repo, uid: uid, conversationId: conversationId)
    }

    func retryPhoto(_ id: UUID, repo: any PhotoRepository) async {
        await attachments.retry(id, repo: repo, uid: uid, conversationId: conversationId)
    }

    // MARK: Memory

    var memoryActionTitle: String {
        if conversation?.currentDraftId != nil { return "Review your draft" }
        if conversation?.linkedMemoryId != nil { return "Update your memory" }
        return "Turn this into a memory"
    }

    var canCreateMemory: Bool {
        guard !isReplying, !isCreatingMemory else { return false }
        if conversation?.currentDraftId != nil { return true }
        return serverMessages.contains { $0.value.role == .user && $0.value.deliveryState == .sent }
    }

    func createMemory(_ repo: any MemoryRepository) async {
        if let draftId = conversation?.currentDraftId {
            preview = SheetTarget(id: draftId)
            return
        }
        guard canCreateMemory else { return }
        isCreatingMemory = true
        bannerError = nil
        notice = nil
        defer { isCreatingMemory = false }
        let requestId = pendingDraftRequestId ?? newRequestId()
        pendingDraftRequestId = requestId
        do {
            let res = try await repo.generateDraft(GenerateMemoryDraftRequest(requestId: requestId, conversationId: conversationId, experienceDate: experienceDate))
            pendingDraftRequestId = nil
            preview = SheetTarget(id: res.draftId)
        } catch let error as MemoraError where error.code == .notEnoughContent {
            bannerError = "Tell Memora a bit more about what happened first — then create your memory."
        } catch let error as MemoraError where error.code == .requestIdReused {
            pendingDraftRequestId = nil
            bannerError = error.displayText
        } catch {
            bannerError = errorText(error, fallback: "Couldn't create the memory. Try again.")
        }
    }

    // MARK: Actions

    func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSend else { return }
        followUpHint = nil
        let request = SendMessageRequest(requestId: newRequestId(), conversationId: conversationId,
                                         text: text, photoIds: attachments.photoIds)
        let key = request.requestId + "_user"
        localOrder += 1
        local[key] = LocalSend(request: request, failed: false, order: localOrder)
        draft = ""
        attachments.clear()
        await perform(request, localKey: key)
    }

    func retry(_ item: ChatItem) async {
        guard let request = item.retryRequest, !isReplying else { return }
        if local[item.id] != nil {
            local[item.id]?.failed = false
        } else {
            retrying.insert(request.requestId)
        }
        await perform(request, localKey: item.id)
        retrying.remove(request.requestId)
    }

    private func perform(_ request: SendMessageRequest, localKey: String) async {
        inFlight += 1
        bannerError = nil
        defer { inFlight -= 1 }
        var attempt = 0
        while true {
            do {
                _ = try await repo.sendMessage(request)
                local[localKey] = nil // in case the listener hasn't caught up yet, it will add the server copy
                return
            } catch let error as MemoraError where error.code == .operationInProgress && attempt < 4 {
                attempt += 1
                try? await Task.sleep(for: .seconds(2))
            } catch {
                let memoraError = error as? MemoraError ?? .unknown()
                local[localKey]?.failed = true
                bannerError = Self.message(for: memoraError)
                return
            }
        }
    }

    private static func message(for error: MemoraError) -> String {
        switch error.code {
        case .aiUnavailable: "Memora couldn't reply just now. Your message is saved — tap Retry."
        case .rateLimited where error.details.reason == "conversationFull":
            "This conversation is full. Create a memory or start a new conversation."
        default: error.displayText
        }
    }
}
