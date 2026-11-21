//
//  InsightsViews.swift
//  Insights Home (42), Emotional Landscape (43), Life Areas bars (44), Life Area Detail (45),
//  month selector (46), sparse/threshold/failed/outdated states (47).
//  Counts are counts of kept memories — never scores.
//

import SwiftUI

struct InsightsView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    @State private var model = InsightsViewModel()
    @State private var pickingMonth = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                MonthHeader(model: model) { pickingMonth = true }
                content
            }
            .padding(20)
        }
        .navigationTitle("Insights")
        .refreshable { await model.retry() }
        .task(id: "\(session.uid ?? "")-\(model.month)") {
            if let uid = session.uid { await model.listen(uid: uid, deps: deps) }
        }
        .sheet(isPresented: $pickingMonth) {
            MonthPickerSheet(selected: model.month) { model.select($0) }
                .presentationDetents([.medium, .large])
        }
        .navigationDestination(for: InsightsRoute.self) { route in
            switch route {
            case .emotions: EmotionalLandscapeView(model: model)
            case .tag(let tag): TagDetailView(model: model, tag: tag)
            case .allTags: AllTagsView(model: model)
            case .memory(let id): MemoryDetailView(memoryId: id)
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        if !model.docLoaded || (model.counts == nil && model.isRefreshing) {
            ProgressView("Loading Insights…").frame(maxWidth: .infinity).padding(.top, 60)
        } else if model.isEmptyMonth {
            ContentUnavailableView {
                Label("No kept memories in \(model.monthName)", systemImage: "chart.bar")
            } description: {
                Text("Insights are based only on memories you keep. Start a conversation on Memories and keep the memory Memora drafts.")
            }
            .padding(.top, 20)
        } else if model.counts == nil, let error = model.refreshError {
            ContentUnavailableView {
                Label("Couldn't load Insights", systemImage: "exclamationmark.triangle")
            } description: {
                Text(error)
            } actions: {
                Button("Try Again") { Task { await model.retry() } }.buttonStyle(.borderedProminent)
            }
        } else {
            SummaryCard(model: model)
            Text("\(model.savedCount) kept \(model.savedCount == 1 ? "memory" : "memories") in \(model.monthName)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if model.isSparse {
                Banner(icon: "leaf", text: "Insights grow as you keep more memories. With only a few, Memora keeps things brief.") { EmptyView() }
            }
            EmotionsCard(model: model)
            TopTagsCard(model: model)
            ComparisonCard(model: model)
        }
    }
}

// MARK: - Header & month selector

private struct MonthHeader: View {
    let model: InsightsViewModel
    let onPick: () -> Void

    var body: some View {
        HStack {
            Button { model.select(model.month.previous) } label: { Image(systemName: "chevron.left") }
                .accessibilityLabel("Previous month")
            Spacer()
            Button(action: onPick) {
                HStack(spacing: 4) {
                    Text(model.monthTitle).font(.title3.bold())
                    Image(systemName: "chevron.down").font(.caption.bold())
                }
                .foregroundStyle(.primary)
            }
            .accessibilityLabel("\(model.monthTitle). Choose month")
            Spacer()
            Button { model.select(model.month.next) } label: { Image(systemName: "chevron.right") }
                .disabled(!model.canGoForward)
                .accessibilityLabel("Next month")
        }
        .font(.title3)
    }
}

/// Item 46: shared month selector.
struct MonthPickerSheet: View {
    @Environment(\.dismiss) private var dismiss
    let selected: MonthKey
    let onSelect: (MonthKey) -> Void

    private var months: [MonthKey] {
        let now = MonthKey.current()
        return (0..<36).map { now.adding(months: -$0) }
    }

    var body: some View {
        NavigationStack {
            List(months, id: \.self) { m in
                Button {
                    onSelect(m)
                    dismiss()
                } label: {
                    HStack {
                        Text(title(m)).foregroundStyle(.primary)
                        Spacer()
                        if m == selected { Image(systemName: "checkmark").foregroundStyle(.tint) }
                    }
                }
                .accessibilityAddTraits(m == selected ? .isSelected : [])
            }
            .navigationTitle("Choose Month")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
        }
    }

    private func title(_ m: MonthKey) -> String {
        (CalendarDate(year: m.year, month: m.month, day: 1)?.dateForDisplay() ?? Date())
            .formatted(.dateTime.month(.wide).year())
    }
}

// MARK: - Cards

private struct Card<Content: View>: View {
    let title: String?
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title { Text(title).font(.headline) }
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
    }
}

private struct SummaryCard: View {
    let model: InsightsViewModel

    var body: some View {
        Card(title: nil) {
            if let n = model.narrative {
                Text(n.summaryTitle).font(.title3.bold())
                Text(n.summaryBody).font(.body)
                Text("Written by Memora from your kept memories.")
                    .font(.caption).foregroundStyle(.secondary)
            } else if model.isGenerating {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Writing your monthly summary…").foregroundStyle(.secondary)
                }
            } else if model.status == .failed || model.refreshError != nil {
                Label("Memora couldn't write this month's summary.", systemImage: "exclamationmark.triangle")
                    .foregroundStyle(.secondary)
                if let error = model.refreshError { Text(error).font(.caption).foregroundStyle(.secondary) }
                Button("Try Again") { Task { await model.retry() } }
                    .buttonStyle(.bordered)
                Text("Your counts below are still up to date.").font(.caption).foregroundStyle(.secondary)
            } else {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Updating with your latest memories…").foregroundStyle(.secondary)
                }
            }
        }
    }
}

private struct EmotionsCard: View {
    let model: InsightsViewModel

    var body: some View {
        NavigationLink(value: InsightsRoute.emotions) {
            Card(title: "Emotional Landscape") {
                let top = Array(model.emotionCounts.prefix(4))
                if top.isEmpty {
                    Text("No emotions tagged on this month's memories.").foregroundStyle(.secondary)
                } else {
                    let maxCount = top.first?.1 ?? 1
                    ForEach(top, id: \.0) { pair in
                        CountBar(label: pair.0.displayName, count: pair.1, maxCount: maxCount)
                    }
                }
                if let s = model.narrative?.emotionalSummary {
                    Text(s.text).font(.subheadline).foregroundStyle(.secondary).lineLimit(3)
                }
                HStack { Spacer(); Text("See all").font(.footnote.bold()).foregroundStyle(.tint) }
            }
        }
        .buttonStyle(.plain)
    }
}

private struct TopTagsCard: View {
    static let shown = 6
    let model: InsightsViewModel

    var body: some View {
        Card(title: "Top Tags") {
            let tags = model.tagCounts
            if tags.isEmpty {
                Text("No tags on this month's memories.").foregroundStyle(.secondary)
            } else {
                TagCountList(tags: Array(tags.prefix(Self.shown)))
                if tags.count > Self.shown {
                    NavigationLink(value: InsightsRoute.allTags) {
                        HStack { Spacer(); Text("See all \(tags.count) tags").font(.footnote.bold()).foregroundStyle(.tint) }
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
                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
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
        .navigationTitle("Tags · \(model.monthName)")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct ComparisonCard: View {
    let model: InsightsViewModel

    var body: some View {
        Card(title: "Compared with last month") {
            if let c = model.narrative?.comparison {
                Text(c.text)
                EvidenceList(model: model, ids: c.evidenceMemoryIds)
            } else if model.savedCount < InsightsViewModel.comparisonMinimum {
                Text("A comparison appears when both months have at least \(InsightsViewModel.comparisonMinimum) kept memories.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else if model.narrative != nil {
                Text("Last month needs at least \(InsightsViewModel.comparisonMinimum) kept memories for a comparison.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                Text("Waiting for this month's summary.").font(.subheadline).foregroundStyle(.secondary)
            }
        }
    }
}

// MARK: - Pieces

/// Item 44: relative bar. The bar length is relative to the month's largest count.
struct CountBar: View {
    let label: String
    let count: Int
    let maxCount: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.subheadline.weight(.medium))
                Spacer()
                Text("\(count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color(.tertiarySystemFill))
                    Capsule().fill(Color.accentColor)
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
                Text("Based on").font(.caption.weight(.semibold)).foregroundStyle(.secondary).textCase(.uppercase)
                ForEach(ids, id: \.self) { id in
                    NavigationLink(value: InsightsRoute.memory(id)) {
                        HStack(spacing: 8) {
                            Image(systemName: "text.quote").font(.caption).foregroundStyle(.tint)
                            if let m = model.memory(id) {
                                Text(m.title).font(.subheadline).lineLimit(1)
                                Spacer()
                                Text(m.experienceDate.dateForDisplay().formatted(.dateTime.month(.abbreviated).day()))
                                    .font(.caption).foregroundStyle(.secondary)
                            } else {
                                Text("A kept memory").font(.subheadline)
                                Spacer()
                            }
                            Image(systemName: "chevron.right").font(.caption2).foregroundStyle(.tertiary)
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
                Text(model.monthTitle).font(.subheadline).foregroundStyle(.secondary)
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
                        Text("No emotions tagged this month.").foregroundStyle(.secondary)
                    }
                }
                Text("Each number is how many kept memories include that emotion. They describe your archive — they aren't scores.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(20)
        }
        .navigationTitle("Emotional Landscape")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Item 45: one tag's memories this month (same card as every list).
struct TagDetailView: View {
    @Environment(AppSession.self) private var session
    let model: InsightsViewModel
    let tag: String

    var body: some View {
        let list = model.memories(tagged: tag)
        let count = model.counts?.count(tag: tag) ?? list.count
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("\(count) kept \(count == 1 ? "memory" : "memories") · \(model.monthTitle)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if list.isEmpty {
                    Text(count == 0 ? "No memories with this tag this month." : "Loading memories…")
                        .foregroundStyle(.secondary)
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
        .navigationBarTitleDisplayMode(.inline)
        // A card's Favorite/Delete bumps archiveVersion; reload so the list stays current.
        .onChange(of: session.archiveVersion) { Task { await model.refreshMemories() } }
    }
}
