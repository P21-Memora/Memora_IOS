//
//  ConversationLauncher.swift
//  The floating button at the bottom of the Memories tab: "Start a conversation", or
//  "Continue" when a conversation is still open (no saved memory yet), with a "+" for a new one.
//

import SwiftUI
import Observation

struct ChatTarget: Identifiable, Hashable {
    let id: String
}

@Observable
final class ConversationLauncher {
    /// The most recent open conversation that has at least one message.
    private(set) var latest: Identified<Conversation>?
    private(set) var isStarting = false
    var errorMessage: String?
    var openChat: ChatTarget?
    /// Reused if creating the conversation has to be retried.
    private var pendingCreateId: String?

    var continuable: Identified<Conversation>? {
        guard let latest, latest.value.messageRevision > 0 else { return nil }
        return latest
    }

    func listen(uid: String, repo: any ConversationRepository) async {
        do {
            for try await c in repo.latestActiveConversationStream(uid: uid) { latest = c }
        } catch {
            // Non-critical: the button falls back to "Start a conversation".
        }
    }

    func start(repo: any ConversationRepository) async {
        guard !isStarting else { return }
        isStarting = true
        errorMessage = nil
        defer { isStarting = false }
        let requestId = pendingCreateId ?? newRequestId()
        pendingCreateId = requestId
        do {
            let res = try await repo.createConversation(requestId: requestId)
            pendingCreateId = nil
            openChat = ChatTarget(id: res.conversationId)
        } catch {
            errorMessage = errorText(error, fallback: "Couldn't start a conversation. Try again.")
        }
    }

    func continueLatest() {
        if let c = continuable { openChat = ChatTarget(id: c.id) }
    }
}

/// Floating capsule shown above the tab bar.
struct ConversationLauncherBar: View {
    @Environment(AppDependencies.self) private var deps
    let launcher: ConversationLauncher

    var body: some View {
        VStack(spacing: 6) {
            if let error = launcher.errorMessage {
                Text(error)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.regularMaterial, in: Capsule())
            }
            HStack(spacing: 10) {
                if let c = launcher.continuable {
                    Button { launcher.continueLatest() } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "bubble.left.and.text.bubble.right.fill")
                            VStack(alignment: .leading, spacing: 0) {
                                Text("Continue").font(.headline.weight(.heavy))
                                if let title = c.value.title {
                                    Text(title).font(.caption).lineLimit(1).opacity(0.85)
                                }
                            }
                        }
                        .frame(maxWidth: 280, alignment: .leading)
                        .padding(.horizontal, 20)
                        .frame(height: 56)
                        .foregroundStyle(Theme.onAccent)
                        .background(Theme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Continue conversation\(c.value.title.map { ": \($0)" } ?? "")")

                    Button { Task { await launcher.start(repo: deps.conversations) } } label: {
                        ZStack {
                            if launcher.isStarting { ProgressView() } else { Image(systemName: "plus").font(.title3.weight(.semibold)) }
                        }
                        .foregroundStyle(Theme.plumInk)
                        .frame(width: 56, height: 56)
                        .glassSurface(radius: 28)
                    }
                    .buttonStyle(.plain)
                    .disabled(launcher.isStarting)
                    .accessibilityLabel("Start a new conversation")
                } else {
                    Button { Task { await launcher.start(repo: deps.conversations) } } label: {
                        HStack(spacing: 10) {
                            if launcher.isStarting {
                                ProgressView().tint(Theme.onAccent)
                            } else {
                                Image(systemName: "bubble.left.and.bubble.right.fill")
                            }
                            Text("Start a conversation").font(.headline.weight(.heavy))
                        }
                        .padding(.horizontal, 24)
                        .frame(height: 56)
                        .foregroundStyle(Theme.onAccent)
                        .background(Theme.accent, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(launcher.isStarting)
                }
            }
            .shadow(color: Theme.accent.opacity(0.3), radius: 13, y: 8)
        }
        .padding(.bottom, 8)
    }
}
