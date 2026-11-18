//
//  DateQueryTests.swift
//  Search-by-date parsing (Memories tab).
//

import Foundation
import Testing
@testable import Memora_IOS

struct DateQueryTests {
    private let us = Locale(identifier: "en_US")

    @Test func monthAndDayInAnyYear() {
        for text in ["november 1", "November 1", "Nov 1", "nov 1st", "1 November", "1st nov", "Nov. 1"] {
            #expect(DateQuery.parse(text, locale: us) == DateQuery(year: nil, month: 11, day: 1), "\(text)")
        }
        let q = DateQuery(year: nil, month: 11, day: 1)
        #expect(q.matches(CalendarDate("2024-11-01")!))
        #expect(q.matches(CalendarDate("2026-11-01")!))
        #expect(!q.matches(CalendarDate("2026-11-02")!))
    }

    @Test func withYear() {
        #expect(DateQuery.parse("Nov 1, 2025", locale: us) == DateQuery(year: 2025, month: 11, day: 1))
        #expect(DateQuery.parse("2025-11-01", locale: us) == DateQuery(year: 2025, month: 11, day: 1))
        #expect(DateQuery.parse("11/1/2025", locale: us) == DateQuery(year: 2025, month: 11, day: 1))
    }

    @Test func numericFollowsLocale() {
        #expect(DateQuery.parse("11/1", locale: us) == DateQuery(year: nil, month: 11, day: 1))
        #expect(DateQuery.parse("1/11", locale: Locale(identifier: "en_GB")) == DateQuery(year: nil, month: 11, day: 1))
    }

    @Test func monthOrYearAlone() {
        #expect(DateQuery.parse("september", locale: us) == DateQuery(year: nil, month: 9, day: nil))
        #expect(DateQuery.parse("sept", locale: us) == DateQuery(year: nil, month: 9, day: nil))
        #expect(DateQuery.parse("2025", locale: us) == DateQuery(year: 2025, month: nil, day: nil))
        #expect(DateQuery.parse("march 2026", locale: us) == DateQuery(year: 2026, month: 3, day: nil))
    }

    @Test func notADate() {
        for text in ["", "trip", "summer trip", "12", "nov 32", "feb 30", "mayday", "13/40"] {
            #expect(DateQuery.parse(text, locale: us) == nil, "\(text)")
        }
    }
}
