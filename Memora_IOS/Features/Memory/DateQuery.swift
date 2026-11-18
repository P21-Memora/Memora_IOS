//
//  DateQuery.swift
//  Turns a search like "november 1", "Nov 1st", "1 Nov 2025", "11/1", "2025-11-01", "november"
//  or "2025" into a date match on memories' experienceDate. Month + day without a year matches
//  that day in every year. Returns nil when the text isn't purely a date (normal text search then).
//

import Foundation

nonisolated struct DateQuery: Equatable, Sendable {
    var year: Int?
    var month: Int?
    var day: Int?

    func matches(_ date: CalendarDate) -> Bool {
        if let year, date.year != year { return false }
        if let month, date.month != month { return false }
        if let day, date.day != day { return false }
        return true
    }

    /// Human description for the results hint, e.g. "November 1 in any year".
    func description(locale: Locale = .current) -> String {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = locale
        let monthName = month.map { cal.monthSymbols[$0 - 1] }
        switch (monthName, day, year) {
        case let (m?, d?, y?): return "\(m) \(d), \(y)"
        case let (m?, d?, nil): return "\(m) \(d) in any year"
        case let (m?, nil, y?): return "\(m) \(y)"
        case let (m?, nil, nil): return "\(m) in any year"
        case let (nil, _, y?): return "\(y)"
        default: return ""
        }
    }

    static func parse(_ text: String, locale: Locale = .current) -> DateQuery? {
        let cleaned = text.lowercased()
            .replacingOccurrences(of: ",", with: " ")
            .replacingOccurrences(of: ".", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleaned.isEmpty else { return nil }
        let tokens = cleaned.split(whereSeparator: \.isWhitespace).map(String.init)

        if tokens.count == 1, let numeric = parseNumeric(tokens[0], locale: locale) { return numeric }

        var q = DateQuery()
        for token in tokens {
            if q.month == nil, let m = monthNumber(token, locale: locale) {
                q.month = m
            } else if let n = Int(stripOrdinal(token)) {
                if token.count == 4, (1900...2200).contains(n), q.year == nil {
                    q.year = n
                } else if (1...31).contains(n), q.day == nil {
                    q.day = n
                } else {
                    return nil
                }
            } else {
                return nil // a word that isn't a month: not a date search
            }
        }
        // A bare day number ("12") is too ambiguous; need a month or a year.
        guard q.month != nil || (q.year != nil && q.day == nil) else { return nil }
        if let m = q.month, let d = q.day, d > maxDay(month: m) { return nil }
        return q
    }

    // MARK: Helpers

    private static func stripOrdinal(_ s: String) -> String {
        for suffix in ["st", "nd", "rd", "th"] where s.hasSuffix(suffix) && s.count > suffix.count {
            let head = String(s.dropLast(suffix.count))
            if Int(head) != nil { return head }
        }
        return s
    }

    /// Full names, short names, or any prefix of 3+ letters ("sept"), in English and the user's locale.
    private static func monthNumber(_ token: String, locale: Locale) -> Int? {
        guard token.count >= 3, token.allSatisfy(\.isLetter) else { return nil }
        for loc in [locale, Locale(identifier: "en_US_POSIX")] {
            var cal = Calendar(identifier: .gregorian)
            cal.locale = loc
            for (i, name) in cal.monthSymbols.enumerated() {
                let full = name.lowercased()
                let short = cal.shortMonthSymbols[i].lowercased().replacingOccurrences(of: ".", with: "")
                if token == full || token == short || full.hasPrefix(token) { return i + 1 }
            }
        }
        return nil
    }

    /// "2025-11-01", "11/1", "11-01", "11/1/2025" (month/day order follows the locale).
    private static func parseNumeric(_ token: String, locale: Locale) -> DateQuery? {
        let separators: Set<Character> = ["/", "-"]
        guard token.contains(where: { separators.contains($0) }) else { return nil }
        let parts = token.split(whereSeparator: { separators.contains($0) }).map(String.init)
        guard parts.allSatisfy({ !$0.isEmpty && $0.allSatisfy(\.isNumber) }) else { return nil }
        let nums = parts.compactMap(Int.init)

        if parts.count == 3, parts[0].count == 4 { // ISO y-m-d
            return validated(year: nums[0], month: nums[1], day: nums[2])
        }
        guard parts.count == 2 || parts.count == 3 else { return nil }
        let (month, day) = dayFirst(locale) ? (nums[1], nums[0]) : (nums[0], nums[1])
        let year = parts.count == 3 ? (nums[2] < 100 ? 2000 + nums[2] : nums[2]) : nil
        return validated(year: year, month: month, day: day)
    }

    private static func validated(year: Int?, month: Int, day: Int) -> DateQuery? {
        guard (1...12).contains(month), (1...maxDay(month: month)).contains(day) else { return nil }
        return DateQuery(year: year, month: month, day: day)
    }

    private static func maxDay(month: Int) -> Int {
        [31, 29, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31][month - 1]
    }

    /// True for locales that write the day before the month (e.g. en_GB "1/11").
    private static func dayFirst(_ locale: Locale) -> Bool {
        let format = DateFormatter.dateFormat(fromTemplate: "Md", options: 0, locale: locale) ?? "M/d"
        guard let d = format.firstIndex(of: "d"), let m = format.firstIndex(of: "M") else { return false }
        return d < m
    }
}
