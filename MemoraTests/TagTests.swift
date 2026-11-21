//
//  TagTests.swift
//  Tag normalization must match the backend (contracts/tags.test.ts).
//

import Foundation
import Testing
@testable import Memora_IOS

struct TagTests {
    @Test func normalizeMatchesBackend() {
        #expect(MemoryTag.normalize("#Travel") == "travel")
        #expect(MemoryTag.normalize("  First Job! ") == "first-job")
        #expect(MemoryTag.normalize("road_trip--2025") == "road-trip-2025")
        #expect(MemoryTag.normalize("Café") == "café")
        #expect(MemoryTag.normalize("旅行") == "旅行")
        #expect(MemoryTag.normalize("हिंदी") == "हिंदी")
        #expect(MemoryTag.normalize("#") == nil)
        #expect(MemoryTag.normalize("!!") == nil)
        #expect(MemoryTag.normalize(String(repeating: "a", count: 40))?.count == MemoryTag.maxChars)
        #expect(MemoryTag.normalize("abcdefghij-abcdefghij-abcdefgh-xyz") == "abcdefghij-abcdefghij-abcdefgh")
        #expect(MemoryTag.display("first-job") == "#first-job")
    }

    @Test func canonicalKeepsOrderWithoutDuplicates() {
        #expect(["Travel", "#travel", "", "family"].canonicalTags == ["travel", "family"])
    }

    @Test func usageCountsEachMemoryOnce() {
        let usage = TagCount.usage([["a", "b", "a"], ["b"], [], ["c"]])
        #expect(usage.map(\.tag) == ["b", "a", "c"])
        #expect(usage.map(\.count) == [2, 1, 1])
    }
}
