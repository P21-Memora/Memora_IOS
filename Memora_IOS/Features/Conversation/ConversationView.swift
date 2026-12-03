//
//  ConversationView.swift
//  Full-screen chat (item 16). Opened from Memories, Calendar or Insights; closes back to the tabs.
//  Afterglow: sky background, Memora's orb beside its bubbles, plum user bubbles, a glow
//  "Turn this into a memory" pill and a glass composer.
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
                content
                if let banner = model.bannerError {
                    ErrorBanner(text: banner) { model.bannerError = nil }
                } else if let notice = model.notice {
                    NoticeBanner(text: notice) { model.notice = nil }
                }
                if !model.isEmpty && !model.isLoading {
                    if let hint = model.followUpHint {
                        followUpHintView(hint)
                    }
                    memoryPill
                }
                composer
            }
            .background(SkyBackground())
            .navigationTitle(model.conversation?.title ?? "New conversation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark").fontWeight(.bold) }
                        .accessibilityLabel("Close conversation")
                }
                ToolbarItem(placement: .principal) {
                    VStack(spacing: 0) {
                        Text(model.conversation?.title ?? "New conversation")
                            .font(.headline.weight(.heavy))
                            .lineLimit(1)
                        Text(writingAbout)
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.inkSoft)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .overlay {
                if model.isCreatingMemory {
                    VStack(spacing: 12) {
                        MemoraOrb(size: 40, isThinking: true)
                        Text("Creating your memory…").font(.subheadline.weight(.bold))
                    }
                    .padding(24)
                    .glassSurface()
                    .accessibilityElement(children: .combine)
                }
            }
            .sheet(item: $model.preview) { target in
                MemoryPreviewView(uid: model.uid, draftId: target.id, onKept: {
                    model.notice = "Memory saved. You can keep reflecting or close the conversation."
                }, onContinueReflecting: { question in
                    model.followUpHint = question
                })
            }
        }
        .task { await model.listen() }
    }

    /// "Writing about today" or "Writing about Mon, Nov 30" when the chat is for another day.
    private var writingAbout: String {
        guard let date = model.experienceDate, date != CalendarDate.today() else { return "Writing about today" }
        return "Writing about \(date.dateForDisplay().formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))"
    }

    /// The draft's follow-up question as a gentle hint above the composer (dismissable; cleared on send).
    private func followUpHintView(_ question: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            MemoraOrb(size: 20)
            (Text("Memora wonders: ").fontWeight(.heavy).foregroundStyle(Theme.plumInk) + Text(question).foregroundStyle(Theme.ink))
                .font(.subheadline)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { model.followUpHint = nil } label: {
                Image(systemName: "xmark").font(.caption.weight(.bold)).foregroundStyle(Theme.inkSoft)
            }
            .accessibilityLabel("Dismiss question")
        }
        .padding(12)
        .glassSurface(radius: 18)
        .padding(.horizontal, 14)
        .padding(.top, 8)
        .accessibilityElement(children: .contain)
    }

    /// The glow pill above the composer: Turn this into a memory / Review your draft / Update your memory.
    private var memoryPill: some View {
        Button {
            Task { await model.createMemory(deps.memories) }
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(Theme.glow)
                    .frame(width: 12, height: 12)
                    .shadow(color: Theme.glow, radius: 4)
                    .accessibilityHidden(true)
                Text(model.memoryActionTitle)
            }
            .font(.callout.weight(.heavy))
            .foregroundStyle(Theme.glowInk)
            .padding(.horizontal, 18)
            .frame(height: 42)
            .glassSurface(radius: 21)
            .shadow(color: Theme.glow.opacity(0.25), radius: 9, y: 6)
        }
        .buttonStyle(.plain)
        .disabled(!model.canCreateMemory)
        .opacity(model.canCreateMemory ? 1 : 0.5)
        .padding(.top, 8)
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
                MemoraOrb(size: 56)
                Text("What's on your mind?").font(.title2.weight(.heavy))
                Text("Tell Memora about something that happened — big or small.")
                    .foregroundStyle(Theme.inkSoft)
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
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Theme.inkSoft)
            }
            if !model.attachments.isEmpty {
                PendingPhotoStrip(attachments: model.attachments) { id in
                    Task { await model.retryPhoto(id, repo: deps.photos) }
                }
            }
            HStack(alignment: .bottom, spacing: 8) {
                PhotoPickButtons(remaining: model.attachments.remaining, style: .composer) { image in
                    Task { await model.addPhoto(image, repo: deps.photos) }
                }
                .disabled(model.hasUnresolvedFailure)
                TextField(model.isEmpty ? "What happened today?" : "Write a little more…", text: $model.draft, axis: .vertical)
                    .lineLimit(1...6)
                    .focused($composerFocused)
                    .padding(.vertical, 11)
                    .disabled(model.hasUnresolvedFailure)
                    .accessibilityLabel("Message to Memora")
                Button {
                    Task { await model.send() }
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.body.weight(.heavy))
                        .foregroundStyle(Theme.onAccent)
                        .frame(width: 44, height: 44)
                        .background(Theme.accent, in: Circle())
                        .opacity(model.canSend ? 1 : 0.4)
                }
                .buttonStyle(.plain)
                .disabled(!model.canSend)
                .accessibilityLabel("Send")
            }
            .padding(6)
            .glassSurface(radius: 28)
            .shadow(color: Theme.ink.opacity(0.10), radius: 15, y: 10)
        }
        .padding(.horizontal, 14)
        .padding(.top, 10)
        .padding(.bottom, 8)
    }
}

// MARK: - Pieces

private struct MessageBubble: View {
    let item: ChatItem
    let canRetry: Bool
    let onRetry: () -> Void

    private var isUser: Bool { item.role == .user }

    /// Chat-bubble corners: the corner nearest the speaker is tucked in.
    private var bubbleShape: UnevenRoundedRectangle {
        isUser
            ? UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 22, bottomTrailingRadius: 8, topTrailingRadius: 22)
            : UnevenRoundedRectangle(topLeadingRadius: 22, bottomLeadingRadius: 8, bottomTrailingRadius: 22, topTrailingRadius: 22)
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if !isUser { MemoraOrb() }
            bubbleColumn
        }
        .frame(maxWidth: .infinity, alignment: isUser ? .trailing : .leading)
        .padding(isUser ? .leading : .trailing, 48)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(isUser ? "You" : "Memora"): \(item.text)\(item.photoIds.isEmpty ? "" : ", \(item.photoIds.count) photo(s)")\(item.state == .failed ? ". Not delivered" : "")")
        .accessibilityAction(named: "Retry") { if item.state == .failed { onRetry() } }
    }

    private var bubbleColumn: some View {
        VStack(alignment: isUser ? .trailing : .leading, spacing: 4) {
            if !item.photoIds.isEmpty {
                PhotoGrid(photoIds: item.photoIds, size: 120)
                    .frame(height: 120)
                    .opacity(item.state == .pending ? 0.6 : 1)
            }
            if !item.text.isEmpty {
            Text(item.text)
                .padding(.horizontal, 15)
                .padding(.vertical, 11)
                .foregroundStyle(isUser ? Theme.onAccent : Theme.ink)
                .background(isUser ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.card.opacity(0.85)), in: bubbleShape)
                .opacity(item.state == .pending ? 0.6 : 1)
                .textSelection(.enabled)
            }
            switch item.state {
            case .pending:
                Text("Sending…").font(.caption2.weight(.semibold)).foregroundStyle(Theme.inkSoft)
            case .failed:
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.red)
                    Text("Not delivered").font(.caption.weight(.semibold)).foregroundStyle(Theme.inkSoft)
                    Button("Retry", action: onRetry)
                        .font(.caption.bold())
                        .disabled(!canRetry)
                }
            case .sent:
                EmptyView()
            }
        }
    }
}

private struct TypingIndicator: View {
    var body: some View {
        HStack(spacing: 8) {
            MemoraOrb(isThinking: true)
                .phaseAnimator([1.0, 0.55]) { orb, opacity in orb.opacity(opacity) } animation: { _ in .easeInOut(duration: 0.9) }
            Text("Memora is thinking…")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
        }
        .padding(.leading, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Memora is replying")
    }
}

struct NoticeBanner: View {
    let text: String
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.glow)
            Text(text).font(.footnote.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
            Button { onClose() } label: { Image(systemName: "xmark").font(.footnote.weight(.bold)) }
                .accessibilityLabel("Dismiss")
        }
        .padding(12)
        .glassSurface(radius: 18)
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }
}

struct ErrorBanner: View {
    let text: String
    let onClose: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(text).font(.footnote.weight(.semibold)).frame(maxWidth: .infinity, alignment: .leading)
            Button { onClose() } label: { Image(systemName: "xmark").font(.footnote.weight(.bold)) }
                .accessibilityLabel("Dismiss")
        }
        .padding(12)
        .glassSurface(radius: 18)
        .padding(.horizontal, 14)
        .padding(.top, 6)
    }
}
