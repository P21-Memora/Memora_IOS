//
//  MemoriesView.swift
//  MemoriesViewModel: saved memories, newest first, paged; search over loaded memories;
//  favorites and date filters. Used by the Memories tab. (The card itself is MemoryCard.swift.)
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
