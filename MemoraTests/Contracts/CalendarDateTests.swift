//
//  CalendarDateTests.swift
//  Runs the SAME vectors as Memora_backend/functions/src/contracts/dates.test.ts.
//  Fixtures/date-cases.json is a COPY of Memora_backend/functions/src/contracts/fixtures/date-cases.json,
//  bundled into the test target so the tests run on a device as well as the simulator.
//  When the backend fixture changes, copy it here too.
//

import Foundation
import Testing
@testable import Memora_IOS

/// Anchor class for finding the test bundle.
private final class BundleToken {}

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
        // Loaded from the test bundle (MemoraTests is a synchronized folder, so the JSON is copied in automatically).
        guard let url = Bundle(for: BundleToken.self).url(forResource: "date-cases", withExtension: "json") else {
            fatalError("date-cases.json is missing from the MemoraTests bundle")
        }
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
