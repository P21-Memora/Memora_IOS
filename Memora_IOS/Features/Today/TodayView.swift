//
//  TodayView.swift
//  Minimal Today (item 48 expands it): start a conversation or continue the latest open one.
//

import SwiftUI
import Observation

struct ChatTarget: Identifiable, Hashable {
    let id: String
}

@Observable
final class TodayViewModel {
    private(set) var latest: Identified<Conversation>?
    private(set) var recent: [Identified<Memory>] = []
    private(set) var recentLoaded = false
    private(set) var isStarting = false
    var errorMessage: String?
    var openChat: ChatTarget?
    /// Reused if creating the conversation has to be retried.
    private var pendingCreateId: String?

    func listen(uid: String, repo: any ConversationRepository) async {
        do {
            for try await c in repo.latestActiveConversationStream(uid: uid) { latest = c }
        } catch {
            // Non-critical: Today still offers "Start".
        }
    }

    func listenRecent(uid: String, repo: any MemoryRepository) async {
        do {
            for try await list in repo.recentSavedStream(uid: uid, limit: 3) {
                recent = list
                recentLoaded = true
            }
        } catch {
            recentLoaded = true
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
}

struct TodayView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    @State private var model = TodayViewModel()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(greeting)
                        .font(.title2.bold())
                    StreakLine(streak: session.effectiveStreak, today: session.reflectedToday,
                               longest: session.profile?.longestStreak ?? 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                Button {
                    Task { await model.start(repo: deps.conversations) }
                } label: {
                    HStack(spacing: 14) {
                        Image(systemName: "bubble.left.and.bubble.right.fill").font(.title2)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Start a conversation").font(.headline)
                            Text("Talk through something from your day.").font(.subheadline).opacity(0.85)
                        }
                        Spacer()
                        if model.isStarting { ProgressView().tint(.white) }
                    }
                    .foregroundStyle(.white)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 18))
                }
                .buttonStyle(.plain)
                .disabled(model.isStarting)

                if let error = model.errorMessage {
                    Label(error, systemImage: "exclamationmark.circle")
                        .font(.footnote)
                        .foregroundStyle(.red)
                }

                if let latest = model.latest, latest.value.messageRevision > 0 {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Continue").font(.headline)
                        Button {
                            model.openChat = ChatTarget(id: latest.id)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(latest.value.title ?? "Untitled conversation")
                                        .font(.body.weight(.medium))
                                        .lineLimit(2)
                                    if let last = latest.value.lastMessageAt {
                                        Text(last, format: .relative(presentation: .named))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .padding(16)
                            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Opens the conversation")
                    }
                }

                if !model.recent.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("Recently kept").font(.headline)
                            Spacer()
                        }
                        ForEach(model.recent) { item in
                            NavigationLink(value: SheetTarget(id: item.id)) {
                                MemoryRow(memory: item.value)
                                    .padding(12)
                                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else if model.recentLoaded && model.latest == nil {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("How Memora works").font(.headline)
                        Label("Talk about something that happened", systemImage: "1.circle")
                        Label("Review the memory Memora drafts", systemImage: "2.circle")
                        Label("Keep it — Insights use kept memories only", systemImage: "3.circle")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
            }
            .padding(20)
        }
        .navigationTitle("Today")
        .navigationDestination(for: SheetTarget.self) { target in
            MemoryDetailView(memoryId: target.id)
        }
        .task(id: "recent-\(session.uid ?? "")") {
            if let uid = session.uid { await model.listenRecent(uid: uid, repo: deps.memories) }
        }
        .task(id: session.uid) {
            if let uid = session.uid { await model.listen(uid: uid, repo: deps.conversations) }
        }
        .fullScreenCover(item: $model.openChat) { target in
            if let uid = session.uid {
                ConversationView(uid: uid, conversationId: target.id, repo: deps.conversations)
                    .environment(deps)
                    .environment(session)
            }
        }
    }

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let part = hour < 12 ? "Good morning" : hour < 18 ? "Good afternoon" : "Good evening"
        if let name = session.profile?.displayName { return "\(part), \(name)" }
        return part
    }
}

/// Item 49: reflection streak (days in a row with a kept memory). Encouraging, never a score.
private struct StreakLine: View {
    let streak: Int
    let today: Bool
    let longest: Int

    var body: some View {
        Group {
            if streak > 0 {
                Label(today
                      ? "\(streak)-day reflection streak"
                      : "\(streak)-day streak — keep a memory today to continue",
                      systemImage: "flame")
            } else if longest > 0 {
                Label("Longest streak: \(longest) days", systemImage: "flame")
            } else {
                Label("Keep a memory to start a streak", systemImage: "sparkles")
            }
        }
        .font(.subheadline)
        .foregroundStyle(.secondary)
    }
}
