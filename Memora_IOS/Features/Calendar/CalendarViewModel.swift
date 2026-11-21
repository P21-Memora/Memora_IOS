//
//  CalendarViewModel.swift
//  Calendar tab: a month grid of kept memories by experience date, the selected day's memories,
//  month stats, filters, and "Write for this day" (a chat whose memory is dated that day).
//

import Foundation
import Observation

struct CalendarFilter: Equatable {
    var favoritesOnly = false
    var emotion: Emotion?
    var tag: String?

    var isActive: Bool { favoritesOnly || emotion != nil || tag != nil }

    func matches(_ m: Memory) -> Bool {
        if favoritesOnly && !m.isFavorite { return false }
        if let emotion, !m.emotions.contains(emotion) { return false }
        if let tag, !m.tags.contains(tag) { return false }
        return true
    }

    var summary: String {
        var parts: [String] = []
        if favoritesOnly { parts.append("Favorites") }
        if let emotion { parts.append(emotion.displayName) }
        if let tag { parts.append(MemoryTag.display(tag)) }
        return parts.joined(separator: " · ")
    }
}

/// A chat opened from the Calendar. `date` is nil for today (the backend defaults to the chat's start date).
struct CalendarChatTarget: Identifiable, Hashable {
    let id: String
    let date: CalendarDate?
}

struct CalendarDayCell: Identifiable, Hashable {
    let date: CalendarDate
    let isInMonth: Bool
    var id: CalendarDate { date }
}

@Observable
final class CalendarViewModel {
    private(set) var month: MonthKey = .current()
    private(set) var selected: CalendarDate = .today()
    private(set) var memories: [Identified<Memory>] = []
    private(set) var loadedMonth: MonthKey?
    private(set) var isLoading = false
    private(set) var loadError: String?
    var filter = CalendarFilter()

    private(set) var isStarting = false
    var startError: String?
    var openChat: CalendarChatTarget?
    /// Reused if creating the conversation has to be retried.
    private var pendingCreateId: String?

    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.firstWeekday = Calendar.current.firstWeekday
        return c
    }

    var today: CalendarDate { .today() }

    // MARK: Month navigation

    func showPreviousMonth() { show(month.previous) }
    func showNextMonth() { show(month.next) }
    func showToday() { show(today.monthKey); selected = today }

    private func show(_ m: MonthKey) {
        guard m != month else { return }
        month = m
        selected = m == today.monthKey ? today : firstDay(of: m)
        loadError = nil
    }

    func select(_ date: CalendarDate) {
        if date.monthKey != month { show(date.monthKey) }
        selected = date
    }

    var monthTitle: String {
        firstDay(of: month).dateForDisplay().formatted(.dateTime.month(.abbreviated).year())
    }

    // MARK: Grid

    private func firstDay(of m: MonthKey) -> CalendarDate {
        CalendarDate(year: m.year, month: m.month, day: 1)!
    }

    private func daysInMonth(_ m: MonthKey) -> Int {
        firstDay(of: m.next).adding(days: -1).day
    }

    /// Single-letter weekday headers, starting on the user's first weekday.
    var weekdaySymbols: [String] {
        let symbols = calendar.veryShortStandaloneWeekdaySymbols
        let start = calendar.firstWeekday - 1
        return Array(symbols[start...] + symbols[..<start])
    }

    /// Whole weeks covering the month, including the neighbouring months' days.
    var cells: [CalendarDayCell] {
        let first = firstDay(of: month)
        let weekday = calendar.component(.weekday, from: first.dateForDisplay())
        let leading = (weekday - calendar.firstWeekday + 7) % 7
        let count = leading + daysInMonth(month)
        let total = Int((Double(count) / 7).rounded(.up)) * 7
        let start = first.adding(days: -leading)
        return (0..<total).map { i in
            let d = start.adding(days: i)
            return CalendarDayCell(date: d, isInMonth: d.monthKey == month)
        }
    }

    // MARK: Memories

    /// Tags on this month's memories (most used first) for the filter; keeps a chosen tag listed.
    var monthTags: [String] {
        var tags = TagCount.usage(memories.map(\.value.tags)).map(\.tag)
        if let t = filter.tag, !tags.contains(t) { tags.append(t) }
        return tags
    }

    private var filtered: [Identified<Memory>] {
        memories.filter { filter.matches($0.value) }
    }

    /// Number of (filtered) kept memories per experience date this month.
    var countsByDay: [CalendarDate: Int] {
        Dictionary(grouping: filtered, by: { $0.value.experienceDate }).mapValues(\.count)
    }

    var selectedMemories: [Identified<Memory>] {
        filtered
            .filter { $0.value.experienceDate == selected }
            .sorted { ($0.value.savedAt ?? $0.value.createdAt) > ($1.value.savedAt ?? $1.value.createdAt) }
    }

    var isSelectedToday: Bool { selected == today }
    /// Memories can't be dated in the future.
    var canWriteForSelected: Bool { selected <= today }

    // MARK: Stats (counts only — never scores)

    var memoryCount: Int { filtered.count }
    var daysWithMemories: Int { countsByDay.count }
    var wordCount: Int {
        filtered.reduce(0) { total, m in
            var words = 0
            m.value.body.enumerateSubstrings(in: m.value.body.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in
                words += 1
            }
            return total + words
        }
    }

    /// Days of this month so far: all of a past month, today's day number now, nil for a future month.
    var daysSoFar: Int? {
        if month == today.monthKey { return today.day }
        if month < today.monthKey { return daysInMonth(month) }
        return nil
    }

    // MARK: Loading

    func load(uid: String, repo: any MemoryRepository) async {
        let m = month
        isLoading = true
        loadError = nil
        defer { if m == month { isLoading = false } }
        do {
            let list = try await repo.savedMemories(uid: uid, month: m)
            guard m == month else { return }
            memories = list
            loadedMonth = m
        } catch {
            guard m == month else { return }
            if loadedMonth != m { memories = [] }
            loadError = "Couldn't load this month's memories."
            #if DEBUG
            print("Calendar load error:", error)
            #endif
        }
    }

    /// True while the grid still shows the previous month's data.
    var isShowingStaleMonth: Bool { loadedMonth != month }

    // MARK: Write for this day

    func startWriting(repo: any ConversationRepository) async {
        guard canWriteForSelected, !isStarting else { return }
        isStarting = true
        startError = nil
        defer { isStarting = false }
        let date = selected
        let requestId = pendingCreateId ?? newRequestId()
        pendingCreateId = requestId
        do {
            let res = try await repo.createConversation(requestId: requestId)
            pendingCreateId = nil
            openChat = CalendarChatTarget(id: res.conversationId, date: date == today ? nil : date)
        } catch {
            startError = errorText(error, fallback: "Couldn't start a conversation. Try again.")
        }
    }
}
