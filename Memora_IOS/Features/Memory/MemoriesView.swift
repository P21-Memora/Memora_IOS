//
//  MemoriesView.swift
//  Memories tab (items 28–30): saved memories, newest first, paged; search over loaded memories;
//  favorites and date filters.
//

import SwiftUI
import Observation

enum DateRangePreset: String, CaseIterable, Identifiable {
    case allTime, thisMonth, lastMonth, last30Days, thisYear
    var id: Self { self }

    var title: String {
        switch self {
        case .allTime: "All time"
        case .thisMonth: "This month"
        case .lastMonth: "Last month"
        case .last30Days: "Last 30 days"
        case .thisYear: "This year"
        }
    }

    func range(today: CalendarDate = .today()) -> (from: CalendarDate?, through: CalendarDate?) {
        switch self {
        case .allTime: return (nil, nil)
        case .thisMonth: return (CalendarDate(year: today.year, month: today.month, day: 1), nil)
        case .lastMonth:
            let m = today.monthKey.previous
            let first = CalendarDate(year: m.year, month: m.month, day: 1)!
            let last = CalendarDate(year: today.year, month: today.month, day: 1)!.adding(days: -1)
            return (first, last)
        case .last30Days: return (today.adding(days: -29), nil)
        case .thisYear: return (CalendarDate(year: today.year, month: 1, day: 1), nil)
        }
    }
}

@Observable
final class MemoriesViewModel {
    static let pageSize = 20

    private(set) var items: [Identified<Memory>] = []
    private(set) var isLoading = false
    private(set) var isLoadingMore = false
    private(set) var loadError: String?
    private(set) var hasLoaded = false
    private var next: MemoryPageCursor?
    private var loadToken = 0

    var favoritesOnly = false
    var datePreset: DateRangePreset = .allTime
    var searchText = ""

    var hasMore: Bool { next != nil }
    var isFiltered: Bool { favoritesOnly || datePreset != .allTime }

    private var filter: MemoryArchiveFilter {
        let r = datePreset.range()
        return MemoryArchiveFilter(favoritesOnly: favoritesOnly, from: r.from, through: r.through)
    }

    /// Item 29: title and body search over what's loaded.
    var visibleItems: [Identified<Memory>] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return items }
        return items.filter {
            $0.value.title.localizedCaseInsensitiveContains(q) || $0.value.body.localizedCaseInsensitiveContains(q)
        }
    }

    func reload(uid: String, repo: any MemoryRepository) async {
        loadToken += 1
        let token = loadToken
        isLoading = true
        loadError = nil
        defer { if token == loadToken { isLoading = false } }
        do {
            let page = try await repo.savedMemories(uid: uid, filter: filter, limit: Self.pageSize, after: nil)
            guard token == loadToken else { return }
            items = page.items
            next = page.next
            hasLoaded = true
        } catch {
            guard token == loadToken else { return }
            loadError = "Couldn't load your memories."
            #if DEBUG
            print("Memories load error:", error)
            #endif
        }
    }

    func loadMore(uid: String, repo: any MemoryRepository) async {
        guard let cursor = next, !isLoadingMore, !isLoading else { return }
        let token = loadToken
        isLoadingMore = true
        defer { isLoadingMore = false }
        do {
            let page = try await repo.savedMemories(uid: uid, filter: filter, limit: Self.pageSize, after: cursor)
            guard token == loadToken else { return }
            let known = Set(items.map(\.id))
            items += page.items.filter { !known.contains($0.id) }
            next = page.next
        } catch {
            loadError = "Couldn't load more memories."
        }
    }

    func remove(id: String) { items.removeAll { $0.id == id } }
}

struct MemoriesView: View {
    @Environment(AppDependencies.self) private var deps
    @Environment(AppSession.self) private var session
    @State private var model = MemoriesViewModel()

    var body: some View {
        content
            .navigationTitle("Memories")
            .searchable(text: $model.searchText, prompt: "Search titles and text")
            .toolbar { ToolbarItem(placement: .primaryAction) { filterMenu } }
            .refreshable { await reload() }
            .task { if !model.hasLoaded { await reload() } }
            .onChange(of: session.archiveVersion) { Task { await reload() } }
            .onChange(of: model.favoritesOnly) { Task { await reload() } }
            .onChange(of: model.datePreset) { Task { await reload() } }
            .navigationDestination(for: SheetTarget.self) { target in
                MemoryDetailView(memoryId: target.id)
            }
    }

    private func reload() async {
        guard let uid = session.uid else { return }
        await model.reload(uid: uid, repo: deps.memories)
    }

    @ViewBuilder
    private var content: some View {
        if !model.hasLoaded && model.isLoading {
            ProgressView("Loading memories…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let error = model.loadError, model.items.isEmpty {
            ContentUnavailableView {
                Label("Couldn't load", systemImage: "wifi.exclamationmark")
            } description: {
                Text(error)
            } actions: {
                Button("Try Again") { Task { await reload() } }.buttonStyle(.borderedProminent)
            }
        } else if model.items.isEmpty {
            if model.isFiltered {
                ContentUnavailableView {
                    Label("No matching memories", systemImage: "line.3.horizontal.decrease.circle")
                } description: {
                    Text("Try a different filter.")
                } actions: {
                    Button("Clear Filters") { model.favoritesOnly = false; model.datePreset = .allTime }
                }
            } else {
                ContentUnavailableView("No memories yet", systemImage: "book.closed",
                                       description: Text("Start a conversation on Today, then keep the memory Memora drafts."))
            }
        } else {
            list
        }
    }

    private var list: some View {
        List {
            if model.isFiltered {
                Section {
                    HStack {
                        Image(systemName: "line.3.horizontal.decrease.circle.fill").foregroundStyle(.tint)
                        Text(filterSummary).font(.footnote)
                        Spacer()
                        Button("Clear") { model.favoritesOnly = false; model.datePreset = .allTime }.font(.footnote)
                    }
                }
            }
            let visible = model.visibleItems
            if visible.isEmpty {
                ContentUnavailableView.search(text: model.searchText)
                    .listRowSeparator(.hidden)
            }
            ForEach(visible) { item in
                NavigationLink(value: SheetTarget(id: item.id)) {
                    MemoryRow(memory: item.value)
                }
                .onAppear {
                    if item.id == model.items.last?.id {
                        Task { if let uid = session.uid { await model.loadMore(uid: uid, repo: deps.memories) } }
                    }
                }
            }
            if model.hasMore {
                HStack {
                    Spacer()
                    if model.isLoadingMore {
                        ProgressView()
                    } else {
                        Button(model.searchText.isEmpty ? "Load more" : "Search older memories") {
                            Task { if let uid = session.uid { await model.loadMore(uid: uid, repo: deps.memories) } }
                        }
                    }
                    Spacer()
                }
                .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
    }

    private var filterSummary: String {
        var parts: [String] = []
        if model.favoritesOnly { parts.append("Favorites") }
        if model.datePreset != .allTime { parts.append(model.datePreset.title) }
        return parts.joined(separator: " · ")
    }

    private var filterMenu: some View {
        Menu {
            Toggle(isOn: $model.favoritesOnly) { Label("Favorites only", systemImage: "heart") }
            Picker("Date", selection: $model.datePreset) {
                ForEach(DateRangePreset.allCases) { Text($0.title).tag($0) }
            }
        } label: {
            Image(systemName: model.isFiltered
                  ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
        }
        .accessibilityLabel("Filter memories")
    }
}

struct MemoryRow: View {
    let memory: Memory

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(memory.experienceDate.dateForDisplay().formatted(date: .abbreviated, time: .omitted))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Spacer()
                if memory.isFavorite {
                    Image(systemName: "heart.fill").font(.caption).foregroundStyle(.pink)
                        .accessibilityLabel("Favorite")
                }
            }
            Text(memory.title).font(.headline).lineLimit(2)
            Text(memory.body).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            if !memory.emotions.isEmpty {
                Text(memory.emotions.map(\.displayName).joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(.tint)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}
