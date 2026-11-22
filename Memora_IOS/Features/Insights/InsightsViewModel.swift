//
//  InsightsViewModel.swift
//  Insights state (items 42–47) for the chosen period: a week, month, year or all time.
//  Months render from monthlyInsights (revision-based); other periods from periodInsights
//  (fingerprint-based). Each is refreshed through its callable on open, after any archive change,
//  and whenever the doc says it's out of date. Also holds the "today" data for the greeting,
//  dashboard and On this day cards.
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

    private(set) var period: InsightsPeriod = .current(.month)
    private(set) var monthDoc: MonthlyInsights?
    private(set) var periodDoc: PeriodInsights?
    private(set) var docLoaded = false
    private(set) var memories: [Identified<Memory>] = []
    private(set) var previousMemories: [Identified<Memory>] = []
    private(set) var isRefreshing = false
    var refreshError: String?

    /// Memories from today's month and day in earlier years, newest first.
    private(set) var onThisDay: [Identified<Memory>] = []
    private(set) var onThisDayLoaded = false
    /// Memories kept (saved) today.
    private(set) var keptToday = 0

    private var listening: InsightsPeriod?
    private var refreshedForRevision: Int?
    private var uid: String?
    private var deps: AppDependencies?

    // MARK: Period

    var scope: InsightsScope { period.scope }

    /// A chip always jumps to the current week/month/year.
    func select(_ scope: InsightsScope) {
        let p = InsightsPeriod.current(scope)
        if p != period { period = p }
    }


    var periodTitle: String { period.title }
    var periodName: String { period.shortTitle }

    // MARK: Derived (same for month and other periods)

    var status: InsightsStatus? { monthDoc?.generationStatus ?? periodDoc?.generationStatus }
    private var lease: Lease? { monthDoc?.generationLease ?? periodDoc?.generationLease }
    var counts: InsightsCounts? { monthDoc?.counts ?? periodDoc?.counts }
    var narrative: InsightsNarrative? { monthDoc?.narrative ?? periodDoc?.narrative }
    private var hasDoc: Bool { monthDoc != nil || periodDoc != nil }

    var savedCount: Int { counts?.savedMemoryCount ?? memories.count }
    var isEmptyPeriod: Bool { docLoaded && !isRefreshing && savedCount == 0 && (!hasDoc || counts != nil) }
    var isSparse: Bool { (1..<Self.comparisonMinimum).contains(savedCount) }
    var hasComparison: Bool { period.previous != nil }

    /// Words in this period's kept memories.
    var wordCount: Int {
        memories.reduce(0) { total, m in
            total + m.value.body.split(whereSeparator: { $0.isWhitespace || $0.isNewline }).count
        }
    }

    var isGenerating: Bool {
        if isRefreshing { return true }
        guard status == .generating, let lease else { return false }
        return lease.expiresAt > Date()
    }

    /// Emotions with count > 0, most frequent first.
    var emotionCounts: [(Emotion, Int)] {
        guard let c = counts else { return [] }
        return Emotion.allCases.map { ($0, c.count($0)) }.filter { $0.1 > 0 }.sorted { $0.1 > $1.1 }
    }

    /// This period's tags, most used first (ties alphabetical).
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

    // MARK: Lifecycle

    /// Runs for the selected period (view .task(id: period + archiveVersion)).
    func listen(uid: String, deps: AppDependencies) async {
        self.uid = uid
        self.deps = deps
        let p = period
        if listening != p {
            listening = p
            monthDoc = nil
            periodDoc = nil
            docLoaded = false
            memories = []
            previousMemories = []
            refreshedForRevision = nil
        }
        refreshError = nil
        Task { await loadMemories(for: p) }
        Task { await refresh() }
        do {
            switch p {
            case .month(let m):
                for try await d in deps.insights.insightsStream(uid: uid, month: m) {
                    guard p == period else { return }
                    monthDoc = d
                    docLoaded = true
                    if let d, needsRefresh(d) { Task { await refresh() } }
                }
            default:
                guard let id = p.docId else { return }
                for try await d in deps.insights.periodStream(uid: uid, id: id) {
                    guard p == period else { return }
                    periodDoc = d
                    docLoaded = true
                    if let d, needsRefresh(d) { Task { await refresh() } }
                }
            }
        } catch {
            guard p == period else { return }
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

    /// Period docs are refreshed on open and after archive changes; here only a stuck generation.
    private func needsRefresh(_ d: PeriodInsights) -> Bool {
        guard !isRefreshing else { return false }
        if d.generationStatus == .outdated { return true }
        if d.generationStatus == .generating, let lease = d.generationLease, lease.expiresAt <= Date() { return true }
        return false
    }

    func refresh() async {
        guard let deps, !isRefreshing else { return }
        let p = period
        isRefreshing = true
        refreshError = nil
        defer { isRefreshing = false }
        do {
            if case .month(let m) = p {
                let res = try await deps.insights.refresh(month: m, requestId: newRequestId())
                guard p == period else { return }
                refreshedForRevision = res.evidenceRevision
            } else if let kind = p.kind {
                _ = try await deps.insights.refreshPeriod(kind: kind, start: p.requestStart, requestId: newRequestId())
            }
        } catch let e as MemoraError where e.code == .operationInProgress {
            // Another refresh is running; the listener will show its result.
        } catch {
            guard p == period else { return }
            refreshError = errorText(error, fallback: "Couldn't update Insights.")
        }
    }

    func retry() async {
        refreshedForRevision = nil
        await refresh()
    }

    /// Reload this period's memories (after a favorite or delete elsewhere).
    func refreshMemories() async { await loadMemories(for: period) }

    private func loadMemories(for p: InsightsPeriod) async {
        guard let deps, let uid else { return }
        do {
            let r = p.range
            let cur = try await deps.memories.savedMemories(uid: uid, from: r?.from, through: r?.through)
            guard p == period else { return }
            memories = cur
            if cur.count >= Self.comparisonMinimum, let prev = p.previous?.range {
                let list = try await deps.memories.savedMemories(uid: uid, from: prev.from, through: prev.through)
                guard p == period else { return }
                previousMemories = list
            } else {
                previousMemories = []
            }
        } catch {
            #if DEBUG
            print("Insights memories load error:", error)
            #endif
        }
    }

    // MARK: Today (greeting + On this day)

    func loadToday(uid: String, repo: any MemoryRepository) async {
        do {
            let all = try await repo.savedMemories(uid: uid, from: nil, through: nil)
            let today = CalendarDate.today()
            onThisDay = all.filter {
                let d = $0.value.experienceDate
                return d.month == today.month && d.day == today.day && d.year < today.year
            }
            keptToday = all.filter { $0.value.savedAt.map(Calendar.current.isDateInToday) ?? false }.count
        } catch {
            #if DEBUG
            print("On this day load error:", error)
            #endif
        }
        onThisDayLoaded = true
    }
}
