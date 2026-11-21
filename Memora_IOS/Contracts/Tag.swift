//
//  Tag.swift
//  Mirror of Memora_backend/functions/src/contracts/tags.ts.
//  A tag is stored WITHOUT "#": lowercase letters/digits joined by single hyphens ("first-job").
//  Shown to people as "#first-job". Lists keep the user's order without duplicates.
//

import Foundation

nonisolated enum MemoryTag {
    static let maxPerMemory = 5
    /// UTF-16 code units, like the backend's string length.
    static let maxChars = 30

    /// "#First Job!" → "first-job"; nil when nothing usable is left.
    static func normalize(_ raw: String) -> String? {
        var scalars: [Unicode.Scalar] = []
        var pendingHyphen = false
        for s in raw.precomposedStringWithCanonicalMapping.lowercased().unicodeScalars {
            if isTagScalar(s) {
                // A combining mark can't start a tag or follow a hyphen.
                if s.properties.generalCategory.isMark && (scalars.isEmpty || pendingHyphen) { continue }
                if pendingHyphen && !scalars.isEmpty { scalars.append("-") }
                pendingHyphen = false
                scalars.append(s)
            } else if s == "-" || s == "_" || s.properties.isWhitespace {
                pendingHyphen = true
            }
            // Anything else ("#", "!", emoji…) is dropped.
        }
        // Cut to maxChars UTF-16 units without splitting a scalar, then drop a trailing hyphen.
        var out = String.UnicodeScalarView()
        var units = 0
        for s in scalars {
            let n = s.utf16.count
            if units + n > maxChars { break }
            out.append(s)
            units += n
        }
        var tag = String(out)
        while tag.hasSuffix("-") { tag.removeLast() }
        return tag.isEmpty ? nil : tag
    }

    static func display(_ tag: String) -> String { "#" + tag }

    /// Lowercase/caseless letters, digits, combining marks — what the backend's TAG_RE allows.
    private static func isTagScalar(_ s: Unicode.Scalar) -> Bool {
        switch s.properties.generalCategory {
        case .lowercaseLetter, .otherLetter, .decimalNumber, .letterNumber, .otherNumber,
             .nonspacingMark, .spacingMark, .enclosingMark:
            return true
        default:
            return false
        }
    }
}

nonisolated private extension Unicode.GeneralCategory {
    var isMark: Bool { self == .nonspacingMark || self == .spacingMark || self == .enclosingMark }
}

nonisolated extension Sequence where Element == String {
    /// Normalized, without empties or duplicates, first-seen order. Use before sending tags.
    var canonicalTags: [String] {
        var out: [String] = []
        for raw in self { if let t = MemoryTag.normalize(raw), !out.contains(t) { out.append(t) } }
        return out
    }
}
