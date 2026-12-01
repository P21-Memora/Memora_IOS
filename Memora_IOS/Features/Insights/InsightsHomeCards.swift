//
//  InsightsHomeCards.swift
//  Top of Insights (Afterglow board): period segments, greeting, writing prompt, dashboard tiles,
//  and On this day (shown at the bottom of the screen). Uses Theme from Core/Theme.swift.
//

import SwiftUI

// MARK: - Period segments

/// Week / Month / Year / All time in one frosted bar; the chosen one is a plum pill.
struct ScopeChips: View {
    let model: InsightsViewModel

    var body: some View {
        HStack(spacing: 4) {
            ForEach(InsightsScope.allCases) { scope in
                let selected = model.scope == scope
                Button { model.select(scope) } label: {
                    Text(scope.chipTitle)
                        .font(.subheadline.weight(selected ? .heavy : .bold))
                        .foregroundStyle(selected ? Theme.onAccent : Theme.inkSoft)
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background {
                            if selected { Capsule().fill(Theme.accent) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
        .padding(4)
        .glassSurface(radius: 24)
    }
}

// MARK: - Greeting

/// "Good evening, Lucas" and whether anything was kept today (the glow marks a kept day).
struct GreetingHeader: View {
    @Environment(AppSession.self) private var session
    let model: InsightsViewModel

    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let base = switch hour {
        case 5..<12: "Good morning"
        case 12..<18: "Good afternoon"
        default: "Good evening"
        }
        let name = session.profile?.displayName?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        return name.isEmpty ? base : "\(base), \(name)"
    }

    private var keptToday: Bool { model.keptToday > 0 || session.reflectedToday }

    private var todayLine: String {
        let n = model.keptToday
        if n > 1 { return "You kept \(n) memories today" }
        if keptToday { return "You kept a memory today" }
        return "Nothing written today yet"
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(greeting)
                .font(.title2.weight(.heavy))
                .multilineTextAlignment(.center)
            HStack(spacing: 7) {
                if keptToday {
                    Circle().fill(Theme.glow).frame(width: 9, height: 9).shadow(color: Theme.glow, radius: 4)
                        .accessibilityHidden(true)
                }
                Text(todayLine)
            }
            .font(.subheadline.weight(.bold))
            .foregroundStyle(keptToday ? Theme.glowInk : Theme.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Prompt

/// A built-in writing prompt with "Another prompt" and Write (or Continue, when a chat is open).
struct PromptCard: View {
    @Environment(AppDependencies.self) private var deps
    let launcher: ConversationLauncher

    @State private var prompt = WritingPrompts.random()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("“\(prompt)”")
                .font(.title3.weight(.bold))
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            HStack {
                Button("Another prompt") {
                    withAnimation { prompt = WritingPrompts.random(excluding: prompt) }
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(Theme.plumInk)
                .frame(minHeight: 44)
                Spacer()
                Button {
                    if launcher.continuable != nil {
                        launcher.continueLatest()
                    } else {
                        Task { await launcher.start(repo: deps.conversations) }
                    }
                } label: {
                    HStack(spacing: 8) {
                        if launcher.isStarting { ProgressView().tint(Theme.onAccent) }
                        Text(launcher.continuable != nil ? "Continue" : "Write")
                    }
                    .font(.callout.weight(.heavy))
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 22)
                    .frame(height: 44)
                    .background(Theme.accent, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(launcher.isStarting)
                .accessibilityLabel(launcher.continuable != nil ? "Continue your conversation" : "Start a conversation")
            }
            if let error = launcher.errorMessage {
                Text(error).font(.footnote.weight(.semibold)).foregroundStyle(.red)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(radius: 26)
        .shadow(color: Theme.accent.opacity(0.10), radius: 15, y: 10)
    }
}

// MARK: - Dashboard

/// Three tiles for the chosen period: memories, current streak, words.
struct DashboardTiles: View {
    @Environment(AppSession.self) private var session
    let model: InsightsViewModel

    var body: some View {
        let streak = session.effectiveStreak
        HStack(spacing: 8) {
            tile(value: "\(model.savedCount)", label: model.savedCount == 1 ? "memory" : "memories", color: Theme.accent)
            tile(value: "\(streak)", label: "day streak", color: Theme.glowInk)
            tile(value: model.wordCount.formatted(.number.notation(.compactName)), label: "words", color: Theme.accent)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Dashboard, \(model.scope == .all ? "all time" : model.periodTitle)")
    }

    private func tile(value: String, label: String, color: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.title.weight(.heavy).monospacedDigit())
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .padding(.horizontal, 6)
        .memoraCard(radius: 22)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - On this day

struct OnThisDayCard: View {
    let model: InsightsViewModel

    var body: some View {
        if !model.onThisDayLoaded {
            EmptyView()
        } else if model.onThisDay.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("On this day").font(.subheadline.weight(.heavy)).foregroundStyle(Theme.accent)
                Text("No memories from this day in past years yet. What you keep today shows up here next year.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .memoraCard(radius: 26)
        } else {
            VStack(spacing: 10) {
                ForEach(model.onThisDay.prefix(5)) { item in
                    NavigationLink(value: InsightsRoute.memory(item.id)) {
                        row(item)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func row(_ item: Identified<Memory>) -> some View {
        HStack(spacing: 14) {
            Group {
                if let photo = item.value.photoIds.first {
                    StoragePhotoView(photoId: photo)
                } else {
                    Image(systemName: "book.closed.fill")
                        .font(.title3)
                        .foregroundStyle(Theme.plumInk)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.plumTint)
                }
            }
            .frame(width: 64, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text("On this day · \(String(item.value.experienceDate.year))")
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(Theme.accent)
                Text(item.value.title)
                    .font(.headline.weight(.heavy))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.inkSoft)
        }
        .padding(14)
        .memoraCard(radius: 26)
        .accessibilityElement(children: .combine)
    }
}
