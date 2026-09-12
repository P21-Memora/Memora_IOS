//
//  CalendarDateTests.swift
//  Runs the SAME vectors as functions/src/contracts/dates.test.ts
//  (functions/src/contracts/fixtures/date-cases.json). Wired into a test target in item 9.
//

import Foundation
import Testing
@testable import Memora_IOS

private struct Cases: Decodable {
    struct LocalDate: Decodable { let instant: String; let timeZone: String; let expected: String }
    struct MonthOf: Decodable { let date: String; let expected: String }
    struct AddMonths: Decodable { let month: String; let delta: Int; let expected: String }
    struct AddDays: Decodable { let date: String; let delta: Int; let expected: String }
    let localDateOf: [LocalDate]
    let validCalendarDates: [String]
    let invalidCalendarDates: [String]
    let monthOf: [MonthOf]
    let addMonths: [AddMonths]
    let addDays: [AddDays]

    static let shared: Cases = {
        // MemoraTests/Contracts/ → repo root → functions/...
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("functions/src/contracts/fixtures/date-cases.json")
        return try! JSONDecoder().decode(Cases.self, from: Data(contentsOf: url))
    }()
}

struct CalendarDateTests {
    private let c = Cases.shared

    @Test func localDateOf() {
        let iso = ISO8601DateFormatter()
        for v in c.localDateOf {
            let tz = TimeZone(identifier: v.timeZone) ?? TimeZone(identifier: "UTC")!
            #expect(CalendarDate(containing: iso.date(from: v.instant)!, in: tz).description == v.expected, "\(v)")
        }
    }

    @Test func parsing() {
        for s in c.validCalendarDates { #expect(CalendarDate(s)?.description == s, "\(s)") }
        for s in c.invalidCalendarDates { #expect(CalendarDate(s) == nil, "\(s)") }
    }

    @Test func monthArithmetic() {
        for v in c.monthOf { #expect(CalendarDate(v.date)!.monthKey.description == v.expected) }
        for v in c.addMonths { #expect(MonthKey(v.month)!.adding(months: v.delta).description == v.expected, "\(v)") }
        for v in c.addDays { #expect(CalendarDate(v.date)!.adding(days: v.delta).description == v.expected, "\(v)") }
    }

    @Test func codableRoundTrip() throws {
        let d = CalendarDate("2026-09-30")!
        let data = try JSONEncoder().encode(d)
        #expect(String(data: data, encoding: .utf8) == "\"2026-09-30\"")
        #expect(try JSONDecoder().decode(CalendarDate.self, from: data) == d)
    }
}
