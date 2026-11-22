//
//  InsightsPeriodTests.swift
//  Week/month/year ranges and the periodInsights IDs (must match backend contracts/periods.ts).
//

import Foundation
import Testing
@testable import Memora_IOS

struct InsightsPeriodTests {
    private func d(_ s: String) -> CalendarDate { CalendarDate(s)! }

    @Test func weekStartFollowsFirstWeekday() {
        var sunday = Calendar(identifier: .gregorian)
        sunday.firstWeekday = 1
        var monday = Calendar(identifier: .gregorian)
        monday.firstWeekday = 2
        // 2026-11-21 is a Saturday.
        #expect(InsightsPeriod.weekStart(containing: d("2026-11-21"), calendar: sunday) == d("2026-11-15"))
        #expect(InsightsPeriod.weekStart(containing: d("2026-11-21"), calendar: monday) == d("2026-11-16"))
        #expect(InsightsPeriod.weekStart(containing: d("2026-11-16"), calendar: monday) == d("2026-11-16"))
    }

    @Test func rangesAndIds() {
        let w = InsightsPeriod.week(start: d("2026-11-16"))
        #expect(w.range?.through == d("2026-11-22"))
        #expect(w.docId == "week-2026-11-16")
        #expect(w.kind == .week)
        #expect(w.previous == .week(start: d("2026-11-09")))

        let m = InsightsPeriod.month(MonthKey(year: 2026, month: 2))
        #expect(m.range?.from == d("2026-02-01"))
        #expect(m.range?.through == d("2026-02-28"))
        #expect(m.kind == nil && m.docId == nil)

        let y = InsightsPeriod.year(2026)
        #expect(y.requestStart == d("2026-01-01"))
        #expect(y.range?.through == d("2026-12-31"))
        #expect(y.docId == "year-2026")

        #expect(InsightsPeriod.all.range == nil)
        #expect(InsightsPeriod.all.docId == "all")
        #expect(InsightsPeriod.all.previous == nil)
    }

    @Test func cannotGoPastToday() {
        let today = d("2026-11-21")
        #expect(!InsightsPeriod.year(2026).hasNext(today: today))
        #expect(InsightsPeriod.year(2025).hasNext(today: today))
        #expect(!InsightsPeriod.month(MonthKey(year: 2026, month: 11)).hasNext(today: today))
    }
}
