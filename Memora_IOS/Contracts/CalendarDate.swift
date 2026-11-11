//
//  CalendarDate.swift
//  Memora — shared contract MIRROR of Memora_backend/functions/src/contracts/dates.ts
//  Spec: docs/contracts/06-dates.md
//
//  An experience date is a calendar date ("YYYY-MM-DD") with no time or timezone.
//  Never store it as a `Date`: converting a Date to a day depends on the timezone,
//  which is exactly the bug this type prevents.
//

import Foundation

nonisolated struct CalendarDate: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    let year: Int
    let month: Int
    let day: Int

    /// Gregorian, fixed to UTC — used only for date arithmetic, never for "what day is it".
    private static let utcCalendar: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }()

    // MARK: Init

    init?(year: Int, month: Int, day: Int) {
        guard (1...12).contains(month), day >= 1,
              let probe = DateComponents(calendar: Self.utcCalendar, year: year, month: month, day: 1).date,
              let range = Self.utcCalendar.range(of: .day, in: .month, for: probe),
              range.contains(day)
        else { return nil }
        self.year = year; self.month = month; self.day = day
    }

    /// Parses exactly "YYYY-MM-DD".
    init?(_ string: String) {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3, parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let y = Int(parts[0]), let m = Int(parts[1]), let d = Int(parts[2])
        else { return nil }
        self.init(year: y, month: m, day: d)
    }

    /// The calendar date of an instant in a timezone (default: profile/device timezone).
    init(containing instant: Date, in timeZone: TimeZone) {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        let c = cal.dateComponents([.year, .month, .day], from: instant)
        self.year = c.year!; self.month = c.month!; self.day = c.day!
    }

    static func today(in timeZone: TimeZone = .current) -> CalendarDate {
        CalendarDate(containing: Date(), in: timeZone)
    }

    // MARK: Contract values

    /// "YYYY-MM-DD" — the stored form.
    var description: String { String(format: "%04d-%02d-%02d", year, month, day) }

    /// experienceMonth / monthlyInsights doc ID.
    var monthKey: MonthKey { MonthKey(year: year, month: month) }

    func adding(days: Int) -> CalendarDate {
        let start = DateComponents(calendar: Self.utcCalendar, year: year, month: month, day: day).date!
        let moved = Self.utcCalendar.date(byAdding: .day, value: days, to: start)!
        return CalendarDate(containing: moved, in: Self.utcCalendar.timeZone)
    }

    // MARK: UI bridge

    /// A Date at local noon on this day — for DatePicker / formatting only. Noon avoids DST edges.
    func dateForDisplay(in timeZone: TimeZone = .current) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone
        return DateComponents(calendar: cal, year: year, month: month, day: day, hour: 12).date!
    }

    // MARK: Comparable / Codable

    static func < (a: CalendarDate, b: CalendarDate) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }

    init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        guard let v = CalendarDate(s) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "Invalid calendar date: \(s)"))
        }
        self = v
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }
}

/// "YYYY-MM"
nonisolated struct MonthKey: Hashable, Comparable, Codable, Sendable, CustomStringConvertible {
    let year: Int
    let month: Int

    init(year: Int, month: Int) {
        precondition((1...12).contains(month), "month out of range")
        self.year = year; self.month = month
    }

    init?(_ string: String) {
        let parts = string.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 2, parts[0].count == 4, parts[1].count == 2,
              parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              let y = Int(parts[0]), let m = Int(parts[1]), (1...12).contains(m)
        else { return nil }
        self.init(year: y, month: m)
    }

    var description: String { String(format: "%04d-%02d", year, month) }

    func adding(months delta: Int) -> MonthKey {
        let idx = year * 12 + (month - 1) + delta
        let y = Int((Double(idx) / 12).rounded(.down))
        return MonthKey(year: y, month: idx - y * 12 + 1)
    }
    var previous: MonthKey { adding(months: -1) }
    var next: MonthKey { adding(months: 1) }

    static func current(in timeZone: TimeZone = .current) -> MonthKey { CalendarDate.today(in: timeZone).monthKey }

    static func < (a: MonthKey, b: MonthKey) -> Bool { (a.year, a.month) < (b.year, b.month) }

    init(from decoder: Decoder) throws {
        let s = try decoder.singleValueContainer().decode(String.self)
        guard let v = MonthKey(s) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "Invalid month key: \(s)"))
        }
        self = v
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(description)
    }
}
