//
//  InsightsPeriod.swift
//  The time span Insights shows: a week (from the locale's first weekday), a month, a year,
//  or all time. Months use monthlyInsights; the others use periodInsights (getPeriodInsights).
//

import Foundation

/// The chips at the top of Insights.
nonisolated enum InsightsScope: String, CaseIterable, Identifiable {
    case week, month, year, all
    var id: Self { self }

    var chipTitle: String {
        switch self {
        case .week: "This week"
        case .month: "This month"
        case .year: "This year"
        case .all: "All time"
        }
    }
}

nonisolated enum InsightsPeriod: Hashable, Sendable {
    case week(start: CalendarDate)
    case month(MonthKey)
    case year(Int)
    case all

    // MARK: Building

    static func current(_ scope: InsightsScope, today: CalendarDate = .today(), calendar: Calendar = .current) -> InsightsPeriod {
        switch scope {
        case .week: .week(start: weekStart(containing: today, calendar: calendar))
        case .month: .month(today.monthKey)
        case .year: .year(today.year)
        case .all: .all
        }
    }

    /// First day of the week containing `date`, using the calendar's first weekday (Sunday in the US, Monday in Canada-FR, …).
    static func weekStart(containing date: CalendarDate, calendar: Calendar = .current) -> CalendarDate {
        let weekday = calendar.component(.weekday, from: date.dateForDisplay())
        let offset = (weekday - calendar.firstWeekday + 7) % 7
        return date.adding(days: -offset)
    }

    var scope: InsightsScope {
        switch self {
        case .week: .week
        case .month: .month
        case .year: .year
        case .all: .all
        }
    }

    // MARK: Navigation

    var previous: InsightsPeriod? {
        switch self {
        case .week(let s): .week(start: s.adding(days: -7))
        case .month(let m): .month(m.previous)
        case .year(let y): .year(y - 1)
        case .all: nil
        }
    }

    var next: InsightsPeriod? {
        switch self {
        case .week(let s): .week(start: s.adding(days: 7))
        case .month(let m): .month(m.next)
        case .year(let y): .year(y + 1)
        case .all: nil
        }
    }

    /// First and last day (nil for all time).
    var range: (from: CalendarDate, through: CalendarDate)? {
        switch self {
        case .week(let s):
            return (s, s.adding(days: 6))
        case .month(let m):
            guard let first = CalendarDate(year: m.year, month: m.month, day: 1),
                  let nextFirst = CalendarDate(year: m.next.year, month: m.next.month, day: 1) else { return nil }
            return (first, nextFirst.adding(days: -1))
        case .year(let y):
            guard let first = CalendarDate(year: y, month: 1, day: 1),
                  let last = CalendarDate(year: y, month: 12, day: 31) else { return nil }
            return (first, last)
        case .all:
            return nil
        }
    }

    /// True when the next period has already started (so › is allowed).
    func hasNext(today: CalendarDate = .today()) -> Bool {
        guard let next = next?.range?.from else { return false }
        return next <= today
    }

    // MARK: Backend

    /// nil for months (they use monthlyInsights).
    var kind: InsightsPeriodKind? {
        switch self {
        case .week: .week
        case .month: nil
        case .year: .year
        case .all: .all
        }
    }

    /// `start` sent to getPeriodInsights.
    var requestStart: CalendarDate? {
        switch self {
        case .week(let s): s
        case .year(let y): CalendarDate(year: y, month: 1, day: 1)
        case .month, .all: nil
        }
    }

    /// periodInsights document ID (= backend contracts/periods.ts).
    var docId: String? {
        switch self {
        case .week(let s): "week-\(s.description)"
        case .year(let y): String(format: "year-%04d", y)
        case .month: nil
        case .all: "all"
        }
    }

    // MARK: Text

    /// Header: "Nov 16 – 22, 2026", "November 2026", "2026", "All time".
    var title: String {
        switch self {
        case .week(let s):
            let a = s.dateForDisplay(), b = s.adding(days: 6).dateForDisplay()
            return (a..<b).formatted(.interval.month(.abbreviated).day().year())
        case .month(let m):
            return (CalendarDate(year: m.year, month: m.month, day: 1)?.dateForDisplay() ?? Date())
                .formatted(.dateTime.month(.wide).year())
        case .year(let y):
            return String(y)
        case .all:
            return "All time"
        }
    }

    /// Short name for titles: "Week of Nov 16", "November", "2026", "All time".
    var shortTitle: String {
        switch self {
        case .week(let s): "Week of \(s.dateForDisplay().formatted(.dateTime.month(.abbreviated).day()))"
        case .month(let m): (CalendarDate(year: m.year, month: m.month, day: 1)?.dateForDisplay() ?? Date())
            .formatted(.dateTime.month(.wide))
        case .year(let y): String(y)
        case .all: "All time"
        }
    }

    /// Follows a count: "3 kept memories in November" / "… in total".
    var inPhrase: String {
        switch self {
        case .week: "in the \(shortTitle.lowercasedFirst)"
        case .month, .year: "in \(shortTitle)"
        case .all: "in total"
        }
    }

    /// "week", "month", "year" — for "last week", "this month's summary"…
    var noun: String {
        switch self {
        case .week: "week"
        case .month: "month"
        case .year: "year"
        case .all: "all-time"
        }
    }
}

nonisolated private extension String {
    var lowercasedFirst: String { prefix(1).lowercased() + dropFirst() }
}
