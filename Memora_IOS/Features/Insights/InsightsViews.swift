//
//  InsightsViews.swift
//  Insights Home (42), Afterglow board order: period segments, greeting, prompt, dashboard tiles
//  (InsightsHomeCards.swift), then the period's summary, Emotional Landscape orbs (43), Top Tags (44),
//  comparison, On this day; tag detail (45),
//  sparse/threshold/failed/outdated states (47). The chips pick the current week/month/year or all time.
//  Counts are counts of kept memories — never scores.
//

import SwiftUI

struct InsightsView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    @State private var model = InsightsViewModel()
    @State private var launcher = ConversationLauncher()

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ScopeChips(model: model)
                GreetingHeader(model: model)
                PromptCard(launcher: launcher)
                DashboardTiles(model: model)
                content
                OnThisDayCard(model: model)
            }
            .padding(.horizontal, Theme.screenMargin)
            .padding(.bottom, 24)
        }
        .background(SkyBackground())
        .navigationTitle("Insights")
        .refreshable { await model.retry() }
        .task(id: "\(session.uid ?? "")-\(model.period)-\(session.archiveVersion)") {
            if let uid = session.uid { await model.listen(uid: uid, deps: deps) }
        }
        .task(id: "\(session.uid ?? "")-\(session.archiveVersion)") {
            if let uid = session.uid { await model.loadToday(uid: uid, repo: deps.memories) }
        }
        .task(id: session.uid) {
            if let uid = session.uid { await launcher.listen(uid: uid, repo: deps.conversations) }
        }
        .navigationDestination(for: InsightsRoute.self) { route in
            switch route {
            case .emotions: EmotionalLandscapeView(model: model)
            case .tag(let tag): TagDetailView(model: model, tag: tag)
            case .allTags: AllTagsView(model: model)
            case .memory(let id): MemoryDetailView(memoryId: id)
            }
        }
        .fullScreenCover(item: $launcher.openChat) { target in
            if let uid = session.uid {
                ConversationView(uid: uid, conversationId: target.id, repo: deps.conversations)
                    .environment(deps)
                    .environment(session)
            }
        }
    }

    /// The period's own sections: summary, emotions, tags, comparison.
    @ViewBuilder
    private var content: some View {
        if !model.docLoaded || (model.counts == nil && model.isRefreshing) {
            ProgressView("Loading Insights…").frame(maxWidth: .infinity).padding(.top, 40)
        } else if model.isEmptyPeriod {
            ContentUnavailableView {
                Label(model.scope == .all ? "No kept memories yet" : "No kept memories \(model.period.inPhrase)",
                      systemImage: "chart.bar")
            } description: {
                Text("Insights are based only on memories you keep. Start a conversation and keep the memory Memora drafts.")
            }
        } else if model.counts == nil, let error = model.refreshError {
            ContentUnavailableView {
                Label("Couldn't load Insights", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Try Again") { Task { await model.retry() } }.buttonStyle(.memoraSoft)
            }
        } else {
            SummaryCard(model: model)
            Text("\(model.savedCount) kept \(model.savedCount == 1 ? "memory" : "memories") \(model.period.inPhrase)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
                .padding(.horizontal, 4)
            if model.isSparse {
                Banner(icon: "leaf", text: "Insights grow as you keep more memories. With only a few, Memora keeps things brief.") { EmptyView() }
            }
            EmotionsCard(model: model)
            TopTagsCard(model: model)
            if model.hasComparison { ComparisonCard(model: model) }
        }
    }
}

// MARK: - Cards

/// The rounded section used across Insights.
struct InsightsCard<Content: View>: View {
    let title: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title { Text(title).font(.headline.weight(.heavy)) }
            content()
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .memoraCard(radius: 26)
    }
}

private struct SummaryCard: View {
    let model: InsightsViewModel

    var body: some View {
        InsightsCard(title: model.scope == .all ? "Over time" : "Your \(model.period.noun)") {
            if let n = model.narrative {
                Text(n.summaryTitle).font(.title3.weight(.heavy))
                Text(n.summaryBody).font(.body).lineSpacing(3)
                Text("Written by Memora from your kept memories.")
                    .font(.caption).foregroundStyle(Theme.inkSoft)
            } else if model.isGenerating {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Writing your \(model.period.noun) summary…").foregroundStyle(Theme.inkSoft)
                }
            } else if model.status == .failed || model.refreshError != nil {
                Label("Memora couldn't write this summary.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Theme.inkSoft)
                if let error = model.refreshError { Text(error).font(.caption).foregroundStyle(Theme.inkSoft) }
                Button("Try Again") { Task { await model.retry() } }
                    .buttonStyle(.memoraSoft)
                Text("Your counts below are still up to date.").font(.caption).foregroundStyle(Theme.inkSoft)
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Updating with your latest memories…").foregroundStyle(Theme.inkSoft)
                }
            }
        }
    }
}

private struct EmotionsCard: View {
    let model: InsightsViewModel

    var body: some View {
        NavigationLink(value: InsightsRoute.emotions) {
            InsightsCard(title: nil) {
                HStack(alignment: .firstTextBaseline) {
                    Text("Emotional landscape").font(.headline.weight(.heavy))
                    Spacer()
                    Text("See all").font(.subheadline.weight(.bold)).foregroundStyle(Theme.plumInk)
                }
                let top = Array(model.emotionCounts.prefix(4))
                if top.isEmpty {
                    Text("No emotions on these memories.").foregroundStyle(Theme.inkSoft)
                } else {
                    EmotionOrbs(counts: top)
                    Text("Each circle's size is how many kept memories include that emotion. They describe your archive, not a score.")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.inkSoft)
                }
                if let s = model.narrative?.emotionalSummary {
                    Text(s.text).font(.subheadline).foregroundStyle(Theme.ink).lineLimit(3)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

private struct TopTagsCard: View {
    static let shown = 6
    let model: InsightsViewModel

    var body: some View {
        InsightsCard(title: "Top Tags") {
            let tags = model.tagCounts
            if tags.isEmpty {
                Text("No tags on these memories.").foregroundStyle(Theme.inkSoft)
            } else {
                TagCountList(tags: Array(tags.prefix(Self.shown)))
                if tags.count > Self.shown {
                    NavigationLink(value: InsightsRoute.allTags) {
                        HStack { Spacer(); Text("See all \(tags.count) tags").font(.footnote.bold()).foregroundStyle(Theme.plumInk) }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

/// Tag rows with relative bars; each opens that tag's memories.
private struct TagCountList: View {
    let tags: [TagCount]

    var body: some View {
        let maxCount = tags.map(\.count).max() ?? 1
        ForEach(tags) { t in
            NavigationLink(value: InsightsRoute.tag(t.tag)) {
                HStack {
                    CountBar(label: MemoryTag.display(t.tag), count: t.count, maxCount: maxCount)
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.inkSoft)
                }
            }
            .buttonStyle(.plain)
        }
    }
}

/// Every tag of the month.
struct AllTagsView: View {
    let model: InsightsViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                TagCountList(tags: model.tagCounts)
            }
            .padding(16)
        }
        .navigationTitle("Tags · \(model.periodName)")
        .background(SkyBackground())
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ComparisonCard: View {
    let model: InsightsViewModel

    var body: some View {
        InsightsCard(title: "Compared with last \(model.period.noun)") {
            if let c = model.narrative?.comparison {
                Text(c.text)
                EvidenceList(model: model, ids: c.evidenceMemoryIds)
            } else if model.savedCount < InsightsViewModel.comparisonMinimum {
                Text("A comparison appears when both \(model.period.noun)s have at least \(InsightsViewModel.comparisonMinimum) kept memories.")
                    .font(.subheadline).foregroundStyle(Theme.inkSoft)
            } else if model.narrative != nil {
                Text("Last \(model.period.noun) needs at least \(InsightsViewModel.comparisonMinimum) kept memories for a comparison.")
                    .font(.subheadline).foregroundStyle(Theme.inkSoft)
            } else {
                Text("Waiting for the summary.").font(.subheadline).foregroundStyle(Theme.inkSoft)
            }
        }
    }
}

// MARK: - Pieces

/// Up to four emotion orbs, sized by how many kept memories include each (area, not a score).
struct EmotionOrbs: View {
    let counts: [(Emotion, Int)]

    var body: some View {
        let maxCount = max(counts.map(\.1).max() ?? 1, 1)
        HStack(alignment: .bottom, spacing: 8) {
            ForEach(counts, id: \.0) { pair in
                let emotion = pair.0, count = pair.1
                // Diameter from area: 34 pt for the least to 74 pt for the most.
                let d = 34 + 40 * (Double(count) / Double(maxCount)).squareRoot()
                VStack(spacing: 6) {
                    Circle()
                        .fill(RadialGradient(colors: [Theme.card.opacity(0.8), emotion.orbColor],
                                             center: UnitPoint(x: 0.38, y: 0.32), startRadius: 0, endRadius: d * 0.6))
                        .frame(width: d, height: d)
                        .accessibilityHidden(true)
                    Text("\(emotion.displayName) \(count)")
                        .font(.footnote.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(emotion.displayName): \(count) \(count == 1 ? "memory" : "memories")")
            }
        }
        .frame(minHeight: 110, alignment: .bottom)
    }
}

/// Item 44: relative bar. The bar length is relative to the month's largest count.
struct CountBar: View {
    let label: String
    let count: Int
    let maxCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.subheadline.weight(.bold))
                Spacer()
                Text("\(count)").font(.subheadline.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.inkSoft)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.plumTint)
                    Capsule().fill(Theme.accent)
                        .frame(width: max(6, geo.size.width * CGFloat(count) / CGFloat(max(maxCount, 1))))
                }
            }
            .frame(height: 8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(count) \(count == 1 ? "memory" : "memories")")
    }
}

/// "Based on" links to the memories an interpretation cites.
struct EvidenceList: View {
    let model: InsightsViewModel
    let ids: [String]

    var body: some View {
        if !ids.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                Text("Based on").font(.caption.weight(.semibold)).foregroundStyle(Theme.inkSoft).textCase(.uppercase)
                ForEach(ids, id: \.self) { id in
                    NavigationLink(value: InsightsRoute.memory(id)) {
                        HStack(spacing: 8) {
                            Image(systemName: "text.quote").font(.caption).foregroundStyle(Theme.plumInk)
                            if let m = model.memory(id) {
                                Text(m.title).font(.subheadline).lineLimit(1)
                                Spacer()
                                Text(m.experienceDate.dateForDisplay().formatted(.dateTime.month(.abbreviated).day()))
                                    .font(.caption).foregroundStyle(Theme.inkSoft)
                            } else {
                                Text("A kept memory").font(.subheadline)
                                Spacer()
                            }
                            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(Theme.inkSoft)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Detail screens

/// Item 43.
struct EmotionalLandscapeView: View {
    let model: InsightsViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text(model.periodTitle).font(.subheadline).foregroundStyle(Theme.inkSoft)
                if let s = model.narrative?.emotionalSummary {
                    VStack(alignment: .leading, spacing: 12) {
                        Text(s.text).font(.body)
                        EvidenceList(model: model, ids: s.evidenceMemoryIds)
                    }
                } else if model.isGenerating {
                    ProgressView("Writing summary…")
                }
                VStack(alignment: .leading, spacing: 12) {
                    let all = model.emotionCounts
                    let maxCount = all.first?.1 ?? 1
                    ForEach(all, id: \.0) { pair in
                        CountBar(label: pair.0.displayName, count: pair.1, maxCount: maxCount)
                    }
                    if all.isEmpty {
                        Text("No emotions on these memories.").foregroundStyle(Theme.inkSoft)
                    }
                }
                Text("Each number is how many kept memories include that emotion. They describe your archive — they aren't scores.")
                    .font(.footnote)
                    .foregroundStyle(Theme.inkSoft)
            }
            .padding(20)
        }
        .navigationTitle("Emotional Landscape")
        .background(SkyBackground())
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Item 45: one tag's memories in the chosen period (same card as every list).
struct TagDetailView: View {
    @Environment(AppSession.self) private var session
    let model: InsightsViewModel
    let tag: String

    var body: some View {
        let list = model.memories(tagged: tag)
        let count = model.counts?.count(tag: tag) ?? list.count
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("\(count) kept \(count == 1 ? "memory" : "memories") · \(model.periodTitle)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
                if list.isEmpty {
                    Text(count == 0 ? "No memories with this tag in this period." : "Loading memories…")
                        .foregroundStyle(Theme.inkSoft)
                }
                ForEach(list) { item in
                    NavigationLink(value: InsightsRoute.memory(item.id)) {
                        MemoryCard(item: item)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(16)
        }
        .navigationTitle(MemoryTag.display(tag))
        .background(SkyBackground())
        .navigationBarTitleDisplayMode(.inline)
        // A card's Favorite/Delete bumps archiveVersion; reload so the list stays current.
        .onChange(of: session.archiveVersion) { Task { await model.refreshMemories() } }
    }
}
