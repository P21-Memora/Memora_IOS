//
//  ConversationView.swift
//  Full-screen chat (item 16). Opened from Today; closes back to the tabs.
//

import SwiftUI

struct ConversationView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppDependencies.self) private var deps
    @State private var model: ConversationViewModel
    @FocusState private var composerFocused: Bool

    init(uid: String, conversationId: String, repo: any ConversationRepository, experienceDate: CalendarDate? = nil) {
        _model = State(initialValue: ConversationViewModel(uid: uid, conversationId: conversationId, repo: repo, experienceDate: experienceDate))
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if let date = model.experienceDate {
                    Label("Writing about \(date.dateForDisplay().formatted(.dateTime.weekday(.wide).month(.wide).day()))", systemImage: "calendar")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background(Color(.secondarySystemBackground))
                }
                content
                if let banner = model.bannerError {
                    ErrorBanner(text: banner) { model.bannerError = nil }
                } else if let notice = model.notice {
                    NoticeBanner(text: notice) { model.notice = nil }
                }
                composer
            }
            .navigationTitle(model.conversation?.title ?? "New conversation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel("Close conversation")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await model.createMemory(deps.memories) }
                    } label: {
                        Label(model.memoryActionTitle, systemImage: "sparkles")
                            .labelStyle(.titleAndIcon)
                    }
                    .disabled(!model.canCreateMemory)
                }
            }
            .overlay {
                if model.isCreatingMemory {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("Creating your memory…").font(.subheadline)
                    }
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .accessibilityElement(children: .combine)
                }
            }
            .sheet(item: $model.preview) { target in
                MemoryPreviewView(uid: model.uid, draftId: target.id) {
                    model.notice = "Memory saved. You can keep reflecting or close the conversation."
                }
            }
        }
        .task { await model.listen() }
    }

    // MARK: Messages

    @ViewBuilder
    private var content: some View {
        if model.isLoading {
            ProgressView("Loading conversation…")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = model.loadError, model.items.isEmpty {
            ContentUnavailableView("Couldn't load", systemImage: "wifi.exclamationmark", description: Text(error))
                .frame(maxHeight: .infinity)
        } else if model.isEmpty {
            VStack(spacing: 12) {
                Image(systemName: "bubble.left.and.text.bubble.right")
                    .font(.system(size: 40))
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                Text("What's on your mind?").font(.title2.bold())
                Text("Tell Memora about something that happened — big or small.")
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .onTapGesture { composerFocused = true }
        } else {
            messageList
        }
    }

    private var messageList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(model.items) { item in
                        MessageBubble(item: item, canRetry: !model.isReplying) {
                            Task { await model.retry(item) }
                        }
                        .id(item.id)
                    }
                    if model.isReplying {
                        TypingIndicator().id("typing")
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom)
            .onChange(of: model.items.count) { scrollToEnd(proxy) }
            .onChange(of: model.isReplying) { scrollToEnd(proxy) }
        }
    }

    private func scrollToEnd(_ proxy: ScrollViewProxy) {
        withAnimation {
            if model.isReplying { proxy.scrollTo("typing", anchor: .bottom) }
            else if let last = model.items.last { proxy.scrollTo(last.id, anchor: .bottom) }
        }
    }

    // MARK: Composer

    private var composer: some View {
        VStack(spacing: 6) {
            if model.hasUnresolvedFailure {
                Text("Retry your last message to keep going.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            if !model.attachments.isEmpty {
                PendingPhotoStrip(attachments: model.attachments) { id in
                    Task { await model.retryPhoto(id, repo: deps.photos) }
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                PhotoPickButtons(remaining: model.attachments.remaining) { image in
                    Task { await model.addPhoto(image, repo: deps.photos) }
                }
                .padding(.bottom, 8)
                .disabled(model.hasUnresolvedFailure)
                TextField("Message", text: $model.draft, axis: .vertical)
                    .lineLimit(1...6)
                    .focused($composerFocused)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20))
                    .disabled(model.hasUnresolvedFailure)
                    .accessibilityLabel("Message to Memora")
                Button {
                    Task { await model.send() }
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 34))
                }
                .disabled(!model.canSend)
                .accessibilityLabel("Send")
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }
}

// MARK: - Pieces

private struct MessageBubble: View {
    let item: ChatItem
    let canRetry: Bool
    let onRetry: () -> Void

    private var isUser: Bool { item.role == .user }

    var body: some View {
        VStack(alignment: isUser ? .trailing : .leading, spacing: 4) {
            if !item.photoIds.isEmpty {
                PhotoGrid(photoIds: item.photoIds, size: 120)
                    .frame(height: 120)
                    .opacity(item.state == .pending ? 0.6 : 1)
            }
            if !item.text.isEmpty {
            Text(item.text)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .foregroundStyle(isUser ? Color.white : Color.primary)
                .background(isUser ? Color.accentColor : Color(.secondarySystemBackground),
                            in: RoundedRectangle(cornerRadius: 18))
                .opacity(item.state == .pending ? 0.6 : 1)
                .textSelection(.enabled)
            }
            switch item.state {
            case .pending:
                Text("Sending…").font(.caption2).foregroundStyle(.secondary)
            case .failed:
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
                    Text("Not delivered").font(.caption).foregroundStyle(.secondary)
                    Button("Retry", action: onRetry)
                        .font(.caption.bold())
                        .disabled(!canRetry)
                }
            case .sent:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
        .padding(isUser ? .leading : .trailing, 48)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(isUser ? "You" : "Memora"): \(item.text)\(item.photoIds.isEmpty ? "" : ", \(item.photoIds.count) photo(s)")\(item.state == .failed ? ". Not delivered" : "")")
        .accessibilityAction(named: "Retry") { if item.state == .failed { onRetry() } }
    }
}

private struct TypingIndicator: View {
    var body: some View {
        Image(systemName: "ellipsis")
            .font(.title3.bold())
            .foregroundStyle(.secondary)
            .symbolEffect(.variableColor.iterative, options: .repeating)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18))
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel("Memora is replying")
    }
}

struct NoticeBanner: View {
    let text: String
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
            Text(text).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
            Button { onClose() } label: { Image(systemName: "xmark").font(.footnote) }
                .accessibilityLabel("Dismiss")
        }
        .padding(12)
        .background(Color(.secondarySystemBackground))
    }
}

struct ErrorBanner: View {
    let text: String
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(text).font(.footnote).frame(maxWidth: .infinity, alignment: .leading)
            Button { onClose() } label: { Image(systemName: "xmark").font(.footnote) }
                .accessibilityLabel("Dismiss")
        }
        .padding(12)
        .background(Color(.secondarySystemBackground))
    }
}
