//
//  InsightsViewModel.swift
//  Monthly Insights state (items 42–47). The screen renders from the month doc listener;
//  getMonthlyInsights is called on open and whenever the doc says counts/narrative are out of date.
//

import Foundation
import Observation

enum InsightsRoute: Hashable {
    case emotions
    case tag(String)
    case allTags
    case memory(String)
}

@Observable
final class InsightsViewModel {
    static let comparisonMinimum = 3

    var month: MonthKey = .current()
    private(set) var doc: MonthlyInsights?
    private(set) var docLoaded = false
    private(set) var memories: [Identified<Memory>] = []
    private(set) var previousMemories: [Identified<Memory>] = []
    private(set) var isRefreshing = false
    var refreshError: String?

    private var refreshedForRevision: Int?
    private var memoriesRevision: Int?
    private var uid: String?
    private var deps: AppDependencies?

    // MARK: Derived

    var counts: InsightsCounts? { doc?.counts }
    var narrative: InsightsNarrative? { doc?.narrative }
    var savedCount: Int { counts?.savedMemoryCount ?? 0 }
    var isEmptyMonth: Bool { docLoaded && !isRefreshing && savedCount == 0 && (doc == nil || counts != nil) }
    var isSparse: Bool { (1..<Self.comparisonMinimum).contains(savedCount) }
    var canGoForward: Bool { month < MonthKey.current() }

    var status: InsightsStatus? { doc?.generationStatus }

    var isGenerating: Bool {
        if isRefreshing { return true }
        guard doc?.generationStatus == .generating, let lease = doc?.generationLease else { return false }
        return lease.expiresAt > Date()
    }

    /// Emotions with count > 0, most frequent first.
    var emotionCounts: [(Emotion, Int)] {
        guard let c = counts else { return [] }
        return Emotion.allCases.map { ($0, c.count($0)) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
    }

    /// This month's tags, most used first (ties alphabetical).
    var tagCounts: [TagCount] {
        guard let c = counts else { return [] }
        return c.tags.filter { $0.value > 0 }.map { TagCount(tag: $0.key, count: $0.value) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0.tag < $1.tag }
    }

    func memory(_ id: String) -> Memory? {
        memories.first { $0.id == id }?.value ?? previousMemories.first { $0.id == id }?.value
    }

    func memories(tagged tag: String) -> [Identified<Memory>] {
        memories.filter { $0.value.tags.contains(tag) }
    }

    var monthTitle: String {
        let date = CalendarDate(year: month.year, month: month.month, day: 1)?.dateForDisplay() ?? Date()
        return date.formatted(.dateTime.month(.wide).year())
    }

    var monthName: String {
        let date = CalendarDate(year: month.year, month: month.month, day: 1)?.dateForDisplay() ?? Date()
        return date.formatted(.dateTime.month(.wide))
    }

    // MARK: Lifecycle

    /// Runs for the selected month (view .task(id: month)).
    func listen(uid: String, deps: AppDependencies) async {
        self.uid = uid
        self.deps = deps
        let m = month
        doc = nil
        docLoaded = false
        memories = []
        previousMemories = []
        refreshedForRevision = nil
        memoriesRevision = nil
        refreshError = nil

        Task { await refresh() }
        do {
            for try await d in deps.insights.insightsStream(uid: uid, month: m) {
                guard m == month else { return }
                doc = d
                docLoaded = true
                if let d {
                    if memoriesRevision != d.evidenceRevision {
                        memoriesRevision = d.evidenceRevision
                        Task { await loadMemories(for: m) }
                    }
                    if needsRefresh(d) { Task { await refresh() } }
                }
            }
        } catch {
            refreshError = "Couldn't load Insights."
            docLoaded = true
        }
    }

    private func needsRefresh(_ d: MonthlyInsights) -> Bool {
        guard !isRefreshing, refreshedForRevision != d.evidenceRevision else { return false }
        if d.counts == nil || d.counts?.sourceRevision != d.evidenceRevision { return true }
        if d.generationStatus == .outdated { return true }
        if d.generationStatus == .generating, let lease = d.generationLease, lease.expiresAt <= Date() { return true }
        return false
    }

    func refresh() async {
        guard let deps, !isRefreshing else { return }
        let m = month
        isRefreshing = true
        refreshError = nil
        defer { isRefreshing = false }
        do {
            let res = try await deps.insights.refresh(month: m, requestId: newRequestId())
            guard m == month else { return }
            refreshedForRevision = res.evidenceRevision
        } catch let e as MemoraError where e.code == .operationInProgress {
            // Another refresh is running; the listener will show its result.
        } catch {
            guard m == month else { return }
            refreshError = errorText(error, fallback: "Couldn't update Insights.")
        }
    }

    func retry() async {
        refreshedForRevision = nil
        await refresh()
    }

    /// Reload this month's memories (after a favorite or delete elsewhere).
    func refreshMemories() async { await loadMemories(for: month) }

    private func loadMemories(for m: MonthKey) async {
        guard let deps, let uid else { return }
        do {
            let cur = try await deps.memories.savedMemories(uid: uid, month: m)
            guard m == month else { return }
            memories = cur
            if cur.count >= Self.comparisonMinimum {
                let prev = try await deps.memories.savedMemories(uid: uid, month: m.previous)
                guard m == month else { return }
                previousMemories = prev
            }
        } catch {
            #if DEBUG
            print("Insights memories load error:", error)
            #endif
        }
    }

    func select(_ m: MonthKey) { month = m }
}
